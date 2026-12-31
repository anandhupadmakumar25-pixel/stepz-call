import datetime
from decimal import Decimal
from django.utils import timezone
from django.db import transaction
from django.db.models import Sum, Count, Q
from rest_framework import views, status, generics
from rest_framework.response import Response
from apps.accounts.region_utils import resolve_request_country
from apps.billing.fx_utils import get_fx_rates, build_fx_metric
from apps.billing.models import Quotation, Invoice, ReceiptVoucher, Product, DocumentTemplate
from apps.billing.serializers import (
    QuotationSerializer,
    InvoiceSerializer,
    ReceiptVoucherSerializer,
    RecordPaymentSerializer,
    ProductSerializer,
    DocumentTemplateSerializer,
)


def _attach_template_snapshot(data, company, doc_type):
    """
    Resolves the selected DocumentTemplate (or company default for doc_type)
    and snapshots its layout_json onto the document payload.
    """
    if not company:
        return
    tpl_id = data.get('template')
    tpl = None
    if tpl_id:
        tpl = DocumentTemplate.objects.filter(id=tpl_id, company=company, is_active=True).first()
    if not tpl and not data.get('template_snapshot'):
        tpl = DocumentTemplate.objects.filter(company=company, doc_type=doc_type, is_default=True, is_active=True).first()
    if tpl:
        data['template'] = str(tpl.id)
        if not data.get('template_snapshot'):
            data['template_snapshot'] = tpl.layout_json or {}
from apps.billing.utils.number_to_words import amount_to_words_en, amount_to_words_ar
from apps.core.permissions import IsEmployee, IsCompanyAdmin, require_permission, require_any_permission


def _redact_cost_fields(payload, user):
    """
    Server-side security guard: strips internal CST cost and gross margin
    fields from Quotation/Invoice JSON if user lacks 'quotations.view_cost_cst'.
    """
    if user and user.has_permission('quotations.view_cost_cst'):
        return payload

    def _clean_doc(doc):
        if not isinstance(doc, dict):
            return doc
        doc.pop('total_cost', None)
        doc.pop('gross_margin', None)
        if isinstance(doc.get('items'), list):
            cleaned_items = []
            for item in doc['items']:
                if isinstance(item, dict):
                    item = dict(item)
                    item.pop('cst', None)
                    item.pop('cost_price', None)
                    item.pop('cost_sum', None)
                cleaned_items.append(item)
            doc['items'] = cleaned_items
        return doc

    if isinstance(payload, list):
        return [_clean_doc(dict(d)) for d in payload]
    if isinstance(payload, dict):
        return _clean_doc(dict(payload))
    return payload


def _extract_cost_and_margin(items, grand_total):
    if not isinstance(items, list):
        return None, None
    cst_sum = 0.0
    for it in items:
        if isinstance(it, dict):
            raw_cst = it.get('cst') if it.get('cst') is not None else it.get('cost_price')
            raw_qty = it.get('qty') if it.get('qty') is not None else it.get('quantity')
            cst = float(raw_cst if raw_cst is not None else 0.0)
            qty = float(raw_qty if raw_qty is not None else 1.0)
            cst_sum += cst * qty
    gt = float(grand_total or 0.0)
    return round(cst_sum, 2), round(gt - cst_sum, 2)


def generate_quotation_number(company):
    year = datetime.date.today().year
    prefix = f"QT-{year}-"
    latest = Quotation.objects.filter(company=company, quotation_number__startswith=prefix).order_by('-quotation_number').first()
    if latest:
        try:
            num = int(latest.quotation_number.split('-')[-1]) + 1
        except Exception:
            num = Quotation.objects.filter(company=company).count() + 1
    else:
        num = 1
    candidate = f"{prefix}{num:04d}"
    while Quotation.objects.filter(company=company, quotation_number=candidate).exists():
        num += 1
        candidate = f"{prefix}{num:04d}"
    return candidate

def generate_invoice_number(company):
    year = datetime.date.today().year
    prefix = f"INV-{year}-"
    latest = Invoice.objects.filter(company=company, invoice_number__startswith=prefix).order_by('-invoice_number').first()
    if latest:
        try:
            num = int(latest.invoice_number.split('-')[-1]) + 1
        except Exception:
            num = Invoice.objects.filter(company=company).count() + 1
    else:
        num = 1
    candidate = f"{prefix}{num:04d}"
    while Invoice.objects.filter(company=company, invoice_number=candidate).exists():
        num += 1
        candidate = f"{prefix}{num:04d}"
    return candidate

def generate_receipt_voucher_number(company):
    year = datetime.date.today().year
    prefix = f"RV-{year}-"
    latest = ReceiptVoucher.objects.filter(company=company, voucher_number__startswith=prefix).order_by('-voucher_number').first()
    if latest:
        try:
            num = int(latest.voucher_number.split('-')[-1]) + 1
        except Exception:
            num = ReceiptVoucher.objects.filter(company=company).count() + 1
    else:
        num = 1
    candidate = f"{prefix}{num:04d}"
    while ReceiptVoucher.objects.filter(company=company, voucher_number=candidate).exists():
        num += 1
        candidate = f"{prefix}{num:04d}"
    return candidate


class ProductListCreateView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_any_permission('quotations.view', 'quotations.create', 'invoices.view', 'invoices.create')()]
        return [require_any_permission('quotations.create', 'invoices.create')()]

    def get(self, request):
        company = request.user.company
        if not company:
            return Response([])
        qs = Product.objects.filter(company=company, is_active=True)
        search = request.query_params.get('search')
        if search:
            qs = qs.filter(name__icontains=search.strip())
        return Response(ProductSerializer(qs.order_by('name'), many=True).data)

    def post(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "No company associated."}, status=status.HTTP_400_BAD_REQUEST)

        name = request.data.get('name', '').strip()
        if not name:
            return Response({"error": "Product name is required."}, status=status.HTTP_400_BAD_REQUEST)

        unit_price = request.data.get('unit_price', 0.00)
        tax_percent = request.data.get('tax_percent', 18.00)
        unit = request.data.get('unit', 'unit')
        description = request.data.get('description', '')

        product, _ = Product.objects.update_or_create(
            company=company,
            name=name,
            defaults={
                'unit_price': unit_price,
                'tax_percent': tax_percent,
                'unit': unit,
                'description': description,
                'is_active': True,
            }
        )
        return Response(ProductSerializer(product).data, status=status.HTTP_201_CREATED)


class ProductDetailView(views.APIView):
    permission_classes = [require_any_permission('quotations.edit', 'invoices.edit')]

    def delete(self, request, pk):
        company = request.user.company
        p = Product.objects.filter(id=pk, company=company).first()
        if not p:
            return Response({"error": "Product not found."}, status=status.HTTP_404_NOT_FOUND)
        p.is_active = False
        p.save(update_fields=['is_active'])
        return Response({"message": "Product removed from catalog."})


def _sync_field_shop_crm_status(
    company,
    user,
    *,
    field_shop_id='',
    phone='',
    shop_name='',
    contact_person='',
    address='',
    email='',
    branch=None,
    target='lead',
    doc_obj=None,
):
    """
    Standard CRM auto-sync for Visited Clients (FieldShop):
      - Quotation created (target='lead'): promotes VISITED -> LEAD (keeps CUSTOMER if already a Customer).
      - Bill created / Quotation converted to Bill (target='customer'): promotes VISITED/LEAD -> CUSTOMER.
    """
    import re
    from apps.accounts.models import FieldShop
    from apps.leads.models import Lead, Customer

    if not company:
        return

    clean_phone = (phone or '').strip()
    clean_name = (shop_name or '').strip()
    digits = re.sub(r'\D+', '', clean_phone)
    phone_tail = digits[-10:] if len(digits) >= 10 else (digits if len(digits) >= 7 else '')
    norm_phone = f"+{digits}" if digits else clean_phone

    shop = None
    if field_shop_id:
        shop = FieldShop.objects.filter(company=company, id=field_shop_id).first()
    if not shop and phone_tail:
        for cand in FieldShop.objects.filter(company=company).exclude(client_phone=''):
            c_digits = re.sub(r'\D+', '', cand.client_phone or '')
            c_tail = c_digits[-10:] if len(c_digits) >= 10 else c_digits
            if c_tail and c_tail == phone_tail:
                shop = cand
                break
    if not shop and clean_name:
        shop = FieldShop.objects.filter(company=company, shop_name__iexact=clean_name).first()

    if not shop:
        return

    effective_name = (clean_name or shop.shop_name or '').strip()[:255]
    effective_contact = (contact_person or shop.contact_person or effective_name).strip()[:128]
    effective_phone = (clean_phone or shop.client_phone or '').strip()[:32]
    effective_address = (address or shop.address or '').strip()
    eff_digits = re.sub(r'\D+', '', effective_phone)
    eff_norm = f"+{eff_digits}" if eff_digits else effective_phone

    if target == 'lead':
        if not shop.converted_lead_id and not shop.converted_customer_id and effective_phone:
            lead = Lead.objects.filter(company=company, normalized_phone=eff_norm).first()
            if not lead:
                lead = Lead.objects.create(
                    company=company,
                    branch=branch or getattr(user, 'branch', None),
                    first_name=effective_contact or effective_name[:128],
                    business_name=effective_name,
                    raw_phone=effective_phone,
                    normalized_phone=eff_norm,
                    email=(email or '').strip(),
                    source='FIELD_VISIT',
                    status='UNASSIGNED',
                    assigned_to=None,
                    custom_fields={'address': effective_address} if effective_address else {},
                )
            shop.converted_lead = lead
            shop.save(update_fields=['converted_lead'])
            if doc_obj is not None and getattr(doc_obj, 'lead_id', None) is None:
                doc_obj.lead = lead
                doc_obj.save(update_fields=['lead'])
        return

    # target == 'customer'
    if not shop.converted_customer_id:
        cust = getattr(doc_obj, 'customer', None) if doc_obj is not None else None
        if not cust and eff_norm:
            cust = Customer.objects.filter(company=company, normalized_phone=eff_norm).first()
        if not cust and effective_phone:
            cust = Customer.objects.create(
                company=company,
                source_lead=shop.converted_lead if (shop.converted_lead_id and not hasattr(shop.converted_lead, 'customer_profile')) else None,
                branch=branch or getattr(user, 'branch', None),
                account_manager=user,
                name=effective_name or effective_contact,
                business_name=effective_name,
                phone=effective_phone,
                normalized_phone=eff_norm,
                email=(email or '').strip(),
                address=effective_address,
                notes='Auto-converted from Field Visit Bill',
            )
        if cust:
            shop.converted_customer = cust
            shop.save(update_fields=['converted_customer'])
            if shop.converted_lead_id and shop.converted_lead.status != 'COMPLETED':
                shop.converted_lead.status = 'COMPLETED'
                shop.converted_lead.save(update_fields=['status'])
            if doc_obj is not None and getattr(doc_obj, 'customer_id', None) is None:
                doc_obj.customer = cust
                doc_obj.save(update_fields=['customer'])


class QuotationListCreateView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_permission('quotations.view')()]
        return [require_permission('quotations.create')()]

    def get(self, request):
        user = request.user
        company = user.company
        if not company and not user.is_super_admin:
            return Response([])

        show_deleted = str(request.query_params.get('deleted', '')).lower() in ('true', '1', 'yes')
        if show_deleted:
            if not (user.is_super_admin or user.is_company_admin or user.has_permission('quotations.delete')):
                return Response({"error": "Permission denied: requires 'quotations.delete' permission."}, status=status.HTTP_403_FORBIDDEN)
            qs = Quotation.objects.filter(is_deleted=True) if user.is_super_admin else Quotation.objects.filter(company=company, is_deleted=True)
        elif user.is_super_admin:
            qs = Quotation.objects.filter(is_deleted=False)
        elif user.role == 'EMPLOYEE':
            # Strictly individual workspace: employee only sees quotations created by them or for their assigned leads
            qs = Quotation.objects.filter(company=company, is_deleted=False).filter(
                Q(created_by=user) | Q(lead__assigned_to=user)
            )
        else:
            qs = Quotation.objects.filter(company=company, is_deleted=False)

        lead_id = request.query_params.get('lead_id') or request.query_params.get('lead')
        if lead_id:
            qs = qs.filter(lead_id=lead_id)
        created_by_id = request.query_params.get('created_by')
        if created_by_id and user.role != 'EMPLOYEE':
            qs = qs.filter(created_by_id=created_by_id)
        stat = request.query_params.get('status')
        if stat and stat != 'ALL':
            qs = qs.filter(status=stat)
        date_from = request.query_params.get('date_from')
        date_to = request.query_params.get('date_to')
        if date_from:
            qs = qs.filter(date__gte=date_from)
        if date_to:
            qs = qs.filter(date__lte=date_to)
        order_field = '-deleted_at' if show_deleted else '-created_at'
        return Response(_redact_cost_fields(QuotationSerializer(qs.order_by(order_field), many=True).data, request.user))

    def post(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "No company associated."}, status=status.HTTP_400_BAD_REQUEST)

        data = request.data.copy()
        if not data.get('quotation_number'):
            data['quotation_number'] = generate_quotation_number(company)
        if not data.get('currency'):
            data['currency'] = getattr(company, 'currency', 'INR') or 'INR'
        _attach_template_snapshot(data, company, 'QUOTATION')

        items = data.get('items', [])
        total_cost, gross_margin = _extract_cost_and_margin(items, data.get('grand_total'))
        if total_cost is not None and total_cost > 0:
            data['total_cost'] = total_cost
            data['gross_margin'] = gross_margin

        serializer = QuotationSerializer(data=data)
        if serializer.is_valid():
            quotation = serializer.save(
                company=company,
                created_by=request.user
            )
            if quotation.lead and not quotation.customer_id:
                cust = getattr(quotation.lead, 'customer_profile', None)
                if cust:
                    quotation.customer = cust
                    quotation.save(update_fields=['customer'])

            try:
                _sync_field_shop_crm_status(
                    company,
                    request.user,
                    field_shop_id=str(request.data.get('field_shop_id') or '').strip(),
                    phone=quotation.customer_phone,
                    shop_name=quotation.customer_name,
                    contact_person=quotation.contact_person,
                    address=quotation.customer_address,
                    email=quotation.customer_email,
                    branch=quotation.branch,
                    target='lead',
                    doc_obj=quotation,
                )
            except Exception:
                pass

            prof = getattr(request.user, 'employee_profile', None)
            if request.user.role != 'COMPANY_ADMIN' and prof and getattr(prof, 'require_quotation_approval', False):
                quotation.status = 'PENDING_APPROVAL'
                quotation.save(update_fields=['status'])
                _notify_quotation_approval(quotation, request.user)

            # Auto-save line items to the company's product catalog for automatic search & load next time!
            items = data.get('items', [])
            if isinstance(items, list):
                for it in items:
                    if isinstance(it, dict):
                        if it.get('row_type') == 'SECTION_TITLE':
                            continue
                        p_name = (it.get('description') or it.get('name') or '').strip()
                        p_desc = (it.get('item_description') or '').strip()
                        p_code = (it.get('item_code') or it.get('code') or '').strip()
                        rate = it.get('unit_price') or it.get('rate')
                        tax = it.get('tax_percent') or 18.0
                        if p_name and rate is not None:
                            try:
                                defaults = {
                                    'unit_price': rate,
                                    'tax_percent': tax,
                                    'is_active': True,
                                }
                                if p_desc:
                                    defaults['description'] = p_desc
                                if p_code:
                                    defaults['item_code'] = p_code
                                Product.objects.update_or_create(
                                    company=company,
                                    name=p_name,
                                    defaults=defaults,
                                )
                            except Exception:
                                pass

            return Response(QuotationSerializer(quotation).data, status=status.HTTP_201_CREATED)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)


class QuotationDetailView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_permission('quotations.view')()]
        if self.request.method == 'DELETE':
            return [require_permission('quotations.delete')()]
        return [require_any_permission('quotations.edit', 'quotations.create')()]

    def get(self, request, pk):
        user = request.user
        company = user.company
        quote = Quotation.objects.filter(id=pk).first()
        if not quote:
            return Response({"error": "Quotation not found."}, status=status.HTTP_404_NOT_FOUND)

        if not user.is_super_admin and (not company or quote.company_id != company.id):
            return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

        if user.role == 'EMPLOYEE' and quote.created_by_id != user.id and (not quote.lead or quote.lead.assigned_to_id != user.id):
            return Response({"error": "Unauthorized. You can only view quotations created by you or for your leads."}, status=status.HTTP_403_FORBIDDEN)

        return Response(_redact_cost_fields(QuotationSerializer(quote).data, request.user))

    def patch(self, request, pk):
        user = request.user
        company = user.company
        quote = Quotation.objects.filter(id=pk).first()
        if not quote:
            return Response({"error": "Quotation not found."}, status=status.HTTP_404_NOT_FOUND)
        if quote.is_deleted:
            return Response({"error": "Cannot edit a deleted quotation. Restore it first."}, status=status.HTTP_400_BAD_REQUEST)

        if not user.is_super_admin and (not company or quote.company_id != company.id):
            return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

        if user.role == 'EMPLOYEE' and quote.created_by_id != user.id and (not quote.lead or quote.lead.assigned_to_id != user.id):
            return Response({"error": "Unauthorized. You can only edit quotations created by you."}, status=status.HTTP_403_FORBIDDEN)

        data = request.data.copy()
        new_status = str(data.get('status') or '').strip().upper()
        if new_status and new_status != quote.status:
            active_inv = Invoice.objects.filter(quotation=quote).exclude(payment_status='CANCELLED').first()
            if active_inv and new_status != 'CONVERTED':
                return Response(
                    {
                        "error": (
                            f"Cannot change status: this quotation is linked to active bill "
                            f"{active_inv.invoice_number}. Cancel that bill first to revert this quotation."
                        )
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )
        if data.get('template') and not data.get('template_snapshot'):
            _attach_template_snapshot(data, quote.company, 'QUOTATION')
        if 'items' in data or 'grand_total' in data:
            new_items = data.get('items', quote.items)
            new_gt = data.get('grand_total', quote.grand_total)
            t_cost, g_margin = _extract_cost_and_margin(new_items, new_gt)
            if t_cost is not None:
                data['total_cost'] = t_cost
                data['gross_margin'] = g_margin
        serializer = QuotationSerializer(quote, data=data, partial=True)
        if serializer.is_valid():
            updated_quote = serializer.save()
            prof = getattr(request.user, 'employee_profile', None)
            if (
                ('items' in data or 'grand_total' in data)
                and request.user.role != 'COMPANY_ADMIN'
                and prof
                and prof.require_quotation_approval
                and updated_quote.status != 'CONVERTED'
            ):
                updated_quote.status = 'PENDING_APPROVAL'
                updated_quote.rejection_reason = ''
                updated_quote.approved_by = None
                updated_quote.approved_at = None
                updated_quote.save(update_fields=['status', 'rejection_reason', 'approved_by', 'approved_at'])
                _notify_quotation_approval(updated_quote, request.user)
            if updated_quote.status == 'CONVERTED' and updated_quote.lead:
                from apps.leads.customer_service import convert_lead_to_customer
                cust = convert_lead_to_customer(updated_quote.lead, converted_by=request.user)
                if cust and not updated_quote.customer_id:
                    updated_quote.customer = cust
                    updated_quote.save(update_fields=['customer'])
            return Response(QuotationSerializer(updated_quote).data)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

    def delete(self, request, pk):
        user = request.user
        company = user.company
        quote = Quotation.objects.filter(id=pk).first()
        if not quote:
            return Response({"error": "Quotation not found."}, status=status.HTTP_404_NOT_FOUND)

        if not user.is_super_admin and (not company or quote.company_id != company.id):
            return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

        if quote.is_deleted:
            return Response({"error": "Quotation is already deleted."}, status=status.HTTP_400_BAD_REQUEST)

        if quote.status == 'CONVERTED':
            has_active_invoice = quote.invoices.filter(is_deleted=False).exclude(
                payment_status__in=['CANCELLED', 'REFUNDED']
            ).exists()
            if has_active_invoice:
                return Response(
                    {"error": "Converted quotations cannot be deleted while linked to an active bill. Cancel or refund the bill first."},
                    status=status.HTTP_400_BAD_REQUEST,
                )

        reason = ''
        if isinstance(request.data, dict):
            reason = str(request.data.get('reason') or request.data.get('delete_reason') or '').strip()
        if not reason:
            reason = str(request.query_params.get('reason') or '').strip()

        quote.is_deleted = True
        quote.deleted_by = user
        quote.deleted_at = timezone.now()
        quote.delete_reason = reason
        quote.save(update_fields=['is_deleted', 'deleted_by', 'deleted_at', 'delete_reason'])
        return Response({
            "message": "Quotation moved to deleted history.",
            "quotation": _redact_cost_fields(QuotationSerializer(quote).data, request.user),
        })


class QuotationRestoreView(views.APIView):
    permission_classes = [require_permission('quotations.delete')]

    def post(self, request, pk):
        user = request.user
        company = user.company
        quote = Quotation.objects.filter(id=pk).first()
        if not quote:
            return Response({"error": "Quotation not found."}, status=status.HTTP_404_NOT_FOUND)

        if not user.is_super_admin and (not company or quote.company_id != company.id):
            return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

        if not quote.is_deleted:
            return Response({"error": "Quotation is not deleted."}, status=status.HTTP_400_BAD_REQUEST)

        quote.is_deleted = False
        quote.deleted_by = None
        quote.deleted_at = None
        quote.delete_reason = ''
        quote.save(update_fields=['is_deleted', 'deleted_by', 'deleted_at', 'delete_reason'])
        return Response(_redact_cost_fields(QuotationSerializer(quote).data, request.user))


class QuotationConvertToInvoiceView(views.APIView):
    permission_classes = [require_permission('quotations.convert_to_invoice')]

    def post(self, request, pk):
        user = request.user
        company = user.company

        with transaction.atomic():
            quote = Quotation.objects.select_for_update().filter(id=pk).first()
            if not quote:
                return Response({"error": "Quotation not found."}, status=status.HTTP_404_NOT_FOUND)

            if not user.is_super_admin and (not company or quote.company_id != company.id):
                return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

            if user.role == 'EMPLOYEE' and quote.created_by_id != user.id and (not quote.lead or quote.lead.assigned_to_id != user.id):
                return Response({"error": "Unauthorized. You can only convert your own quotations."}, status=status.HTTP_403_FORBIDDEN)

            if quote.status in ('PENDING_APPROVAL', 'REJECTED', 'EXPIRED'):
                return Response(
                    {"error": f"Cannot convert a quotation with status '{quote.status}'."},
                    status=status.HTTP_403_FORBIDDEN,
                )

            existing_invoice = Invoice.objects.filter(quotation=quote).exclude(payment_status='CANCELLED').first()
            if quote.status == 'CONVERTED' or existing_invoice:
                inv_ref = f" ({existing_invoice.invoice_number})" if existing_invoice else ""
                return Response(
                    {
                        "error": (
                            f"Quotation has already been converted to active bill{inv_ref}. "
                            "Cancel that bill first if you want to revert and convert again."
                        ),
                        "invoice_id": str(existing_invoice.id) if existing_invoice else None,
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )

            target_company = quote.company or company
            items = request.data.get('items', quote.items)
            custom_columns = request.data.get('custom_columns', quote.custom_columns or [])
            subtotal = request.data.get('subtotal', quote.subtotal)
            tax_amount = request.data.get('tax_amount', quote.tax_amount)
            discount_amount = request.data.get('discount_amount', quote.discount_amount)
            grand_total = request.data.get('grand_total', quote.grand_total)
            due_date = request.data.get('due_date') or (datetime.date.today() + datetime.timedelta(days=15))
            notes = request.data.get('notes', quote.notes)

            t_cost, g_margin = _extract_cost_and_margin(items, grand_total)
            inv_total_cost = t_cost if t_cost is not None else quote.total_cost
            inv_gross_margin = g_margin if g_margin is not None else quote.gross_margin

            invoice_num = generate_invoice_number(target_company)
            tpl_id = request.data.get('template')
            default_inv_tpl = None
            if tpl_id:
                default_inv_tpl = DocumentTemplate.objects.filter(
                    id=tpl_id, company=target_company, is_active=True
                ).first()
            if not default_inv_tpl and quote.branch:
                default_inv_tpl = DocumentTemplate.objects.filter(
                    company=target_company, branch=quote.branch, doc_type='INVOICE', is_default=True, is_active=True
                ).first()
            if not default_inv_tpl:
                default_inv_tpl = DocumentTemplate.objects.filter(
                    company=target_company, doc_type='INVOICE', is_default=True, is_active=True
                ).first()

            include_terms_raw = request.data.get('include_terms', False)
            include_terms = str(include_terms_raw).lower() in ('true', '1', 'yes') if isinstance(include_terms_raw, str) else bool(include_terms_raw)
            req_terms = str(request.data.get('terms_and_conditions') or '').strip()
            if include_terms:
                final_terms = req_terms or (quote.terms_and_conditions or '').strip()
            else:
                final_terms = ''

            inv_snapshot = {}
            if default_inv_tpl and isinstance(default_inv_tpl.layout_json, dict):
                import copy
                inv_snapshot = copy.deepcopy(default_inv_tpl.layout_json)
            elif isinstance(quote.template_snapshot, dict) and quote.template_snapshot:
                import copy
                inv_snapshot = copy.deepcopy(quote.template_snapshot)
                inv_snapshot['title_override'] = 'TAX INVOICE'
                if isinstance(inv_snapshot.get('canvas_elements'), list):
                    for el in inv_snapshot['canvas_elements']:
                        if isinstance(el, dict) and el.get('type') == 'text':
                            txt = str(el.get('text') or '')
                            if txt.strip().upper() in ('QUOTATION', 'SALES QUOTATION', 'ESTIMATE'):
                                el['text'] = 'TAX INVOICE'
                            el['text'] = str(el.get('text') or '').replace('Quote No.', 'Invoice No.').replace('Quote Date', 'Invoice Date')

            if isinstance(inv_snapshot, dict) and inv_snapshot:
                if not isinstance(inv_snapshot.get('defaults'), dict):
                    inv_snapshot['defaults'] = {}
                inv_snapshot['defaults']['terms_and_conditions'] = final_terms
                if isinstance(inv_snapshot.get('blocks'), list):
                    for blk in inv_snapshot['blocks']:
                        if isinstance(blk, dict) and blk.get('id') == 'terms':
                            blk['visible'] = bool(include_terms and final_terms)

            invoice = Invoice.objects.create(
                company=target_company,
                quotation=quote,
                lead=quote.lead,
                customer=quote.customer,
                branch=quote.branch,
                invoice_number=invoice_num,
                customer_name=quote.customer_name,
                customer_phone=quote.customer_phone,
                customer_email=quote.customer_email,
                customer_address=quote.customer_address,
                client_code=quote.client_code,
                sales_rep_name=quote.salesRepName if hasattr(quote, 'salesRepName') else quote.sales_rep_name,
                incoterms=quote.incoterms,
                location=quote.location,
                contact_person=quote.contact_person,
                cr_number=quote.cr_number,
                currency=quote.currency,
                created_by=request.user,
                due_date=due_date,
                items=items,
                custom_columns=custom_columns,
                subtotal=subtotal,
                tax_amount=tax_amount,
                discount_amount=discount_amount,
                grand_total=grand_total,
                total_cost=inv_total_cost,
                gross_margin=inv_gross_margin,
                hide_cost_in_pdf=quote.hide_cost_in_pdf,
                payment_status='PENDING',
                notes=notes,
                terms_and_conditions=final_terms,
                template=default_inv_tpl,
                template_snapshot=inv_snapshot,
            )
            quote.status = 'CONVERTED'
            quote.save(update_fields=['status'])
            if quote.lead:
                from apps.leads.customer_service import convert_lead_to_customer
                cust = convert_lead_to_customer(quote.lead, converted_by=request.user)
                if cust:
                    if not quote.customer_id:
                        quote.customer = cust
                        quote.save(update_fields=['customer'])
                    if not invoice.customer_id:
                        invoice.customer = cust
                        invoice.save(update_fields=['customer'])

            # Auto-promote linked / phone-matched Visited Client to CUSTOMER on Bill conversion
            _sync_field_shop_crm_status(
                quote.company,
                request.user,
                phone=invoice.customer_phone,
                shop_name=invoice.customer_name,
                contact_person=invoice.contact_person,
                address=invoice.customer_address,
                email=invoice.customer_email,
                branch=invoice.branch,
                target='customer',
                doc_obj=invoice,
            )

        return Response(InvoiceSerializer(invoice).data, status=status.HTTP_201_CREATED)


def _notify_quotation_approval(quotation, requester):
    from django.contrib.auth import get_user_model
    from apps.notifications.models import Notification
    User = get_user_model()
    recipients = set(
        User.objects.filter(company=quotation.company, role='COMPANY_ADMIN', is_active=True)
    )
    prof = getattr(requester, 'employee_profile', None)
    if prof and prof.quotation_approver and prof.quotation_approver.is_active:
        recipients.add(prof.quotation_approver)
    for recipient in recipients:
        if recipient.id == requester.id:
            continue
        Notification.objects.create(
            company=quotation.company,
            user=recipient,
            title='Quotation Approval Needed',
            message=f'{requester.full_name} submitted {quotation.quotation_number} ({quotation.customer_name}) for approval.',
            notification_type='QUOTATION_APPROVAL',
            entity_type='quotation',
            entity_id=str(quotation.id),
        )


class QuotationApproveRejectView(views.APIView):
    permission_classes = [IsEmployee]

    def post(self, request, pk):
        from django.utils import timezone
        from apps.notifications.models import Notification

        user = request.user
        company = user.company
        quote = Quotation.objects.filter(id=pk).select_related('created_by').first()
        if not quote:
            return Response({"error": "Quotation not found."}, status=status.HTTP_404_NOT_FOUND)
        if not user.is_super_admin and (not company or quote.company_id != company.id):
            return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

        creator_prof = getattr(quote.created_by, 'employee_profile', None) if quote.created_by else None
        is_assigned_approver = bool(creator_prof and creator_prof.quotation_approver_id == user.id)
        if not (user.is_company_admin or user.has_permission('quotations.approve') or is_assigned_approver):
            return Response({"error": "Permission denied: you are not authorized to approve this quotation."}, status=status.HTTP_403_FORBIDDEN)

        action = str(request.data.get('action') or '').strip().upper()
        if action not in ('APPROVE', 'REJECT'):
            return Response({"error": "Use action='APPROVE' or 'REJECT'."}, status=status.HTTP_400_BAD_REQUEST)

        if action == 'APPROVE':
            quote.status = 'APPROVED'
            quote.approved_by = user
            quote.approved_at = timezone.now()
            quote.rejection_reason = ''
            quote.save(update_fields=['status', 'approved_by', 'approved_at', 'rejection_reason', 'updated_at'])
            msg = f'Your quotation {quote.quotation_number} was approved by {user.full_name}.'
        else:
            reason = str(request.data.get('rejection_reason') or '').strip()
            quote.status = 'REJECTED'
            quote.approved_by = user
            quote.approved_at = timezone.now()
            quote.rejection_reason = reason
            quote.save(update_fields=['status', 'approved_by', 'approved_at', 'rejection_reason', 'updated_at'])
            msg = f'Your quotation {quote.quotation_number} was rejected by {user.full_name}.' + (f' Reason: {reason}' if reason else '')

        if quote.created_by and quote.created_by_id != user.id:
            Notification.objects.create(
                company=quote.company,
                user=quote.created_by,
                title=f'Quotation {quote.status.title()}',
                message=msg,
                notification_type='QUOTATION_STATUS',
                entity_type='quotation',
                entity_id=str(quote.id),
            )

        return Response(_redact_cost_fields(QuotationSerializer(quote).data, user))


class InvoiceListCreateView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_permission('invoices.view')()]
        return [require_permission('invoices.create')()]

    def get(self, request):
        user = request.user
        company = user.company
        if not company and not user.is_super_admin:
            return Response([])

        show_deleted = str(request.query_params.get('deleted', '')).lower() in ('true', '1', 'yes')
        if show_deleted:
            if not (user.is_super_admin or user.is_company_admin):
                return Response({"error": "Only Company Admin can view deleted bills."}, status=status.HTTP_403_FORBIDDEN)
            qs = Invoice.objects.filter(is_deleted=True) if user.is_super_admin else Invoice.objects.filter(company=company, is_deleted=True)
        elif user.is_super_admin:
            qs = Invoice.objects.filter(is_deleted=False)
        elif user.role == 'EMPLOYEE':
            # Strictly individual workspace: employee only sees invoices created by them or for their assigned leads
            qs = Invoice.objects.filter(company=company, is_deleted=False).filter(
                Q(created_by=user) | Q(lead__assigned_to=user)
            )
        else:
            qs = Invoice.objects.filter(company=company, is_deleted=False)

        lead_id = request.query_params.get('lead_id') or request.query_params.get('lead')
        if lead_id:
            qs = qs.filter(lead_id=lead_id)
        created_by_id = request.query_params.get('created_by')
        if created_by_id and user.role != 'EMPLOYEE':
            qs = qs.filter(created_by_id=created_by_id)
        if not show_deleted:
            stat = request.query_params.get('status')
            if stat == 'REFUNDED':
                qs = qs.filter(payment_status__in=['REFUNDED', 'PARTIALLY_REFUNDED'])
            elif stat and stat != 'ALL':
                qs = qs.filter(payment_status=stat)
            else:
                qs = qs.exclude(payment_status='CANCELLED')
        date_from = request.query_params.get('date_from')
        date_to = request.query_params.get('date_to')
        if date_from:
            qs = qs.filter(date__gte=date_from)
        if date_to:
            qs = qs.filter(date__lte=date_to)
        order_field = '-deleted_at' if show_deleted else '-created_at'
        return Response(_redact_cost_fields(InvoiceSerializer(qs.order_by(order_field), many=True).data, request.user))

    def post(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "No company associated."}, status=status.HTTP_400_BAD_REQUEST)

        data = request.data.copy()
        if 'terms_and_conditions' not in data:
            data['terms_and_conditions'] = ''
        if not data.get('invoice_number'):
            data['invoice_number'] = generate_invoice_number(company)
        curr = data.get('currency') or getattr(company, 'currency', 'INR') or 'INR'
        data['currency'] = curr
        _attach_template_snapshot(data, company, 'RECEIPT')

        gt = float(data.get('grand_total') or 0.0)
        if not data.get('amount_in_words_en') and gt:
            data['amount_in_words_en'] = amount_to_words_en(gt, curr)
        if not data.get('amount_in_words_ar') and gt:
            data['amount_in_words_ar'] = amount_to_words_ar(gt, curr)

        items = data.get('items', [])
        total_cost, gross_margin = _extract_cost_and_margin(items, gt)
        if total_cost is not None and total_cost > 0:
            data['total_cost'] = total_cost
            data['gross_margin'] = gross_margin

        serializer = InvoiceSerializer(data=data)
        if serializer.is_valid():
            inv = serializer.save(
                company=company,
                created_by=request.user
            )
            if inv.lead:
                from apps.leads.customer_service import convert_lead_to_customer
                cust = convert_lead_to_customer(inv.lead, converted_by=request.user)
                if cust and not inv.customer_id:
                    inv.customer = cust
                    inv.save(update_fields=['customer'])

            try:
                _sync_field_shop_crm_status(
                    company,
                    request.user,
                    field_shop_id=str(request.data.get('field_shop_id') or '').strip(),
                    phone=inv.customer_phone,
                    shop_name=inv.customer_name,
                    contact_person=inv.contact_person,
                    address=inv.customer_address,
                    email=inv.customer_email,
                    branch=inv.branch,
                    target='customer',
                    doc_obj=inv,
                )
            except Exception:
                pass

            # Auto-save line items to the company's product catalog
            items = data.get('items', [])
            if isinstance(items, list):
                for it in items:
                    if isinstance(it, dict):
                        if it.get('row_type') == 'SECTION_TITLE':
                            continue
                        p_name = (it.get('description') or it.get('name') or '').strip()
                        p_desc = (it.get('item_description') or '').strip()
                        p_code = (it.get('item_code') or it.get('code') or '').strip()
                        rate = it.get('unit_price') or it.get('rate')
                        tax = it.get('tax_percent') or 18.0
                        if p_name and rate is not None:
                            try:
                                defaults = {
                                    'unit_price': rate,
                                    'tax_percent': tax,
                                    'is_active': True,
                                }
                                if p_desc:
                                    defaults['description'] = p_desc
                                if p_code:
                                    defaults['item_code'] = p_code
                                Product.objects.update_or_create(
                                    company=company,
                                    name=p_name,
                                    defaults=defaults,
                                )
                            except Exception:
                                pass

            return Response(InvoiceSerializer(inv).data, status=status.HTTP_201_CREATED)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)


class InvoiceDetailView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_permission('invoices.view')()]
        if self.request.method == 'DELETE':
            return [require_permission('invoices.delete')()]
        return [require_permission('invoices.edit')()]

    def get(self, request, pk):
        user = request.user
        company = user.company
        inv = Invoice.objects.filter(id=pk).first()
        if not inv:
            return Response({"error": "Invoice not found."}, status=status.HTTP_404_NOT_FOUND)

        if not user.is_super_admin and (not company or inv.company_id != company.id):
            return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

        if user.role == 'EMPLOYEE' and inv.created_by_id != user.id and (not inv.lead or inv.lead.assigned_to_id != user.id):
            return Response({"error": "Unauthorized. You can only view invoices created by you or for your leads."}, status=status.HTTP_403_FORBIDDEN)

        return Response(_redact_cost_fields(InvoiceSerializer(inv).data, request.user))

    def patch(self, request, pk):
        user = request.user
        company = user.company
        inv = Invoice.objects.filter(id=pk).first()
        if not inv:
            return Response({"error": "Invoice not found."}, status=status.HTTP_404_NOT_FOUND)

        if not user.is_super_admin and (not company or inv.company_id != company.id):
            return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

        if user.role == 'EMPLOYEE' and inv.created_by_id != user.id and (not inv.lead or inv.lead.assigned_to_id != user.id):
            return Response({"error": "Unauthorized. You can only edit invoices created by you."}, status=status.HTTP_403_FORBIDDEN)

        data = request.data.copy()
        if data.get('template') and not data.get('template_snapshot'):
            _attach_template_snapshot(data, inv.company, 'INVOICE')
        if 'items' in data or 'grand_total' in data:
            new_items = data.get('items', inv.items)
            new_gt = data.get('grand_total', inv.grand_total)
            t_cost, g_margin = _extract_cost_and_margin(new_items, new_gt)
            if t_cost is not None:
                data['total_cost'] = t_cost
                data['gross_margin'] = g_margin
        if 'grand_total' in data or 'currency' in data:
            new_gt_val = float(data.get('grand_total') or inv.grand_total or 0.0)
            new_curr = data.get('currency') or inv.currency or 'INR'
            if new_gt_val > 0:
                if not data.get('amount_in_words_en'):
                    data['amount_in_words_en'] = amount_to_words_en(new_gt_val, new_curr)
                if not data.get('amount_in_words_ar'):
                    data['amount_in_words_ar'] = amount_to_words_ar(new_gt_val, new_curr)
        serializer = InvoiceSerializer(inv, data=data, partial=True)
        if serializer.is_valid():
            serializer.save()
            return Response(serializer.data)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

    def put(self, request, pk):
        return self.patch(request, pk)

    def delete(self, request, pk):
        user = request.user
        company = user.company
        with transaction.atomic():
            inv = Invoice.objects.select_for_update().select_related('quotation').filter(id=pk).first()
            if not inv:
                return Response({"error": "Invoice not found."}, status=status.HTTP_404_NOT_FOUND)

            if not user.is_super_admin and (not company or inv.company_id != company.id):
                return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

            if not (user.is_company_admin or user.is_super_admin):
                return Response({"error": "Only company admin can delete bills."}, status=status.HTTP_403_FORBIDDEN)

            if inv.is_deleted:
                return Response({"error": "Bill is already deleted."}, status=status.HTTP_400_BAD_REQUEST)

            if inv.payment_status not in ('REFUNDED', 'CANCELLED'):
                return Response(
                    {"error": "Only refunded or cancelled bills can be moved to Deleted History. Cancel or refund the bill first."},
                    status=status.HTTP_400_BAD_REQUEST,
                )

            reason = ''
            delete_quotation = False
            if isinstance(request.data, dict):
                reason = str(request.data.get('reason') or request.data.get('delete_reason') or '').strip()
                delete_quotation = bool(request.data.get('delete_quotation', False))
            if not reason:
                reason = str(request.query_params.get('reason') or '').strip()
            if not delete_quotation:
                delete_quotation = str(request.query_params.get('delete_quotation', '')).lower() in ('true', '1', 'yes')

            now = timezone.now()
            inv.is_deleted = True
            inv.deleted_by = user
            inv.deleted_at = now
            inv.delete_reason = reason
            inv.save(update_fields=['is_deleted', 'deleted_by', 'deleted_at', 'delete_reason'])

            quote_action = 'none'
            if delete_quotation and inv.quotation and not inv.quotation.is_deleted:
                quote = inv.quotation
                quote.status = 'CANCELLED'
                quote.is_deleted = True
                quote.deleted_by = user
                quote.deleted_at = now
                quote.delete_reason = reason or f"Linked bill {inv.invoice_number} deleted"
                quote.save(update_fields=['status', 'is_deleted', 'deleted_by', 'deleted_at', 'delete_reason'])
                quote_action = 'deleted'

        return Response({
            "message": "Bill moved to Deleted History.",
            "quotation_action": quote_action,
            "id": str(inv.id),
        })


class InvoiceCancelView(views.APIView):
    permission_classes = [require_permission('invoices.cancel')]

    def post(self, request, pk):
        user = request.user
        company = user.company

        with transaction.atomic():
            inv = Invoice.objects.select_for_update().select_related('quotation').filter(id=pk).first()
            if not inv:
                return Response({"error": "Invoice not found."}, status=status.HTTP_404_NOT_FOUND)

            if not user.is_super_admin and (not company or inv.company_id != company.id):
                return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

            if inv.payment_status == 'CANCELLED':
                return Response({"error": "Invoice is already cancelled."}, status=status.HTTP_400_BAD_REQUEST)

            if float(inv.amount_paid or 0) > 0:
                return Response(
                    {"error": "Cannot cancel a bill that already has recorded payments. Please issue a Refund instead."},
                    status=status.HTTP_400_BAD_REQUEST,
                )

            reason = str(request.data.get('reason') or request.data.get('cancel_reason') or '').strip()
            delete_quotation = bool(request.data.get('delete_quotation', False))
            now = timezone.now()

            inv.payment_status = 'CANCELLED'
            inv.cancelled_by = user
            inv.cancelled_at = now
            inv.cancel_reason = reason
            inv.save(update_fields=['payment_status', 'cancelled_by', 'cancelled_at', 'cancel_reason'])

            quote_action = 'none'
            if inv.quotation:
                quote = inv.quotation
                if delete_quotation:
                    quote.status = 'CANCELLED'
                    quote.is_deleted = True
                    quote.deleted_by = user
                    quote.deleted_at = now
                    quote.delete_reason = reason or f"Linked invoice {inv.invoice_number} cancelled"
                    quote.save(update_fields=['status', 'is_deleted', 'deleted_by', 'deleted_at', 'delete_reason'])
                    quote_action = 'deleted'
                else:
                    quote.status = 'SENT'
                    quote.save(update_fields=['status'])
                    quote_action = 'reverted'

        return Response({
            "message": "Bill cancelled successfully.",
            "quotation_action": quote_action,
            "invoice": _redact_cost_fields(InvoiceSerializer(inv).data, request.user),
        })


class InvoiceRefundView(views.APIView):
    permission_classes = [require_permission('invoices.refund')]

    def post(self, request, pk):
        user = request.user
        company = user.company

        with transaction.atomic():
            inv = Invoice.objects.select_for_update().select_related('quotation').filter(id=pk).first()
            if not inv:
                return Response({"error": "Invoice not found."}, status=status.HTTP_404_NOT_FOUND)

            if not user.is_super_admin and (not company or inv.company_id != company.id):
                return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

            if inv.payment_status == 'CANCELLED':
                return Response({"error": "Cannot refund a cancelled invoice."}, status=status.HTTP_400_BAD_REQUEST)

            paid_dec = Decimal(str(inv.amount_paid or 0))
            already_refunded = Decimal(str(inv.refunded_amount or 0))
            max_refundable = max(Decimal('0.00'), paid_dec - already_refunded)
            if max_refundable <= 0:
                return Response({"error": "No refundable paid amount remaining on this bill."}, status=status.HTTP_400_BAD_REQUEST)

            try:
                refund_amt = Decimal(str(request.data.get('amount') or 0))
            except Exception:
                return Response({"error": "Invalid refund amount."}, status=status.HTTP_400_BAD_REQUEST)

            if refund_amt <= 0:
                return Response({"error": "Refund amount must be greater than 0."}, status=status.HTTP_400_BAD_REQUEST)
            if refund_amt > max_refundable + Decimal('0.01'):
                return Response(
                    {"error": f"Refund amount ({refund_amt:.2f}) exceeds refundable paid amount ({max_refundable:.2f})."},
                    status=status.HTTP_400_BAD_REQUEST,
                )

            refund_mode = str(request.data.get('refund_mode') or request.data.get('payment_mode') or 'Cash').strip()[:50]
            refund_ref = str(request.data.get('refund_reference') or '').strip()[:100]
            refund_reason = str(request.data.get('refund_reason') or request.data.get('reason') or '').strip()
            if not refund_reason:
                return Response({"error": "Please enter a refund reason."}, status=status.HTTP_400_BAD_REQUEST)

            new_refunded = min(paid_dec, already_refunded + refund_amt)
            now = timezone.now()
            inv.refunded_amount = new_refunded
            inv.refund_mode = refund_mode
            if refund_ref:
                inv.refund_reference = refund_ref
            inv.refund_reason = f"{inv.refund_reason}\n{refund_reason}".strip() if inv.refund_reason else refund_reason
            inv.refunded_at = now
            inv.refunded_by = user
            inv.payment_status = 'REFUNDED' if (new_refunded + Decimal('0.01') >= paid_dec) else 'PARTIALLY_REFUNDED'
            inv.save(update_fields=[
                'refunded_amount', 'refund_mode', 'refund_reference',
                'refund_reason', 'refunded_at', 'refunded_by', 'payment_status',
            ])

            delete_quotation = bool(request.data.get('delete_quotation', False))
            quote_action = 'none'
            if inv.payment_status == 'REFUNDED' and delete_quotation and inv.quotation and not inv.quotation.is_deleted:
                quote = inv.quotation
                quote.status = 'CANCELLED'
                quote.is_deleted = True
                quote.deleted_by = user
                quote.deleted_at = now
                quote.delete_reason = refund_reason or f"Linked invoice {inv.invoice_number} refunded"
                quote.save(update_fields=['status', 'is_deleted', 'deleted_by', 'deleted_at', 'delete_reason'])
                quote_action = 'deleted'

        return Response({
            "message": "Refund recorded successfully.",
            "quotation_action": quote_action,
            "invoice": _redact_cost_fields(InvoiceSerializer(inv).data, request.user),
        })


class InvoiceRecordPaymentView(views.APIView):
    permission_classes = [require_permission('invoices.record_payment')]

    def post(self, request, pk):
        user = request.user
        serializer = RecordPaymentSerializer(data=request.data)
        if not serializer.is_valid():
            return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

        with transaction.atomic():
            inv = Invoice.objects.select_for_update().select_related('quotation').filter(id=pk).first()
            if not inv:
                return Response({"error": "Invoice not found."}, status=status.HTTP_404_NOT_FOUND)

            company = inv.company or user.company
            if not company:
                from apps.companies.models import Company
                company = Company.objects.first()

            if not user.is_super_admin and inv.company_id and user.company_id and inv.company_id != user.company_id:
                return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

            if user.role == 'EMPLOYEE' and inv.created_by_id != user.id and (not inv.lead or inv.lead.assigned_to_id != user.id):
                return Response({"error": "Unauthorized. You can only record payments for your invoices."}, status=status.HTTP_403_FORBIDDEN)

            if inv.payment_status in ('CANCELLED', 'REFUNDED'):
                return Response(
                    {"error": f"Cannot record payment on a {inv.payment_status.lower()} invoice."},
                    status=status.HTTP_400_BAD_REQUEST,
                )

            amount = Decimal(str(serializer.validated_data['amount']))
            mode = serializer.validated_data['payment_mode']
            payment_date = serializer.validated_data.get('payment_date') or datetime.date.today()
            ref = (serializer.validated_data.get('payment_reference') or '').strip()
            p_notes = (serializer.validated_data.get('notes') or '').strip()

            prev_paid = Decimal(str(inv.amount_paid or 0))
            grand_total_dec = Decimal(str(inv.grand_total or 0))
            remaining_balance = max(Decimal('0.00'), grand_total_dec - prev_paid)
            if amount <= 0:
                return Response({"error": "Payment amount must be greater than 0."}, status=status.HTTP_400_BAD_REQUEST)
            if amount > remaining_balance + Decimal('0.01'):
                return Response(
                    {"error": f"Payment amount ({amount:.2f}) exceeds remaining balance ({remaining_balance:.2f})."},
                    status=status.HTTP_400_BAD_REQUEST,
                )

            new_paid = prev_paid + amount
            inv.amount_paid = new_paid
            inv.payment_mode = mode
            if ref:
                inv.payment_reference = ref
            if p_notes:
                inv.payment_notes = f"{inv.payment_notes or ''}\n[{payment_date}]: {p_notes}".strip()

            if new_paid + Decimal('0.01') >= grand_total_dec:
                inv.payment_status = 'PAID'
            elif new_paid > 0:
                inv.payment_status = 'PARTIAL'

            inv.save()
            rem_balance_dec = max(Decimal('0.00'), grand_total_dec - new_paid)

        receipt_data = None
        if serializer.validated_data.get('generate_receipt', True):
            v_num = generate_receipt_voucher_number(company)
            pm = mode.upper().replace(' ', '_')
            if 'CASH' in pm:
                p_choice = 'CASH'
            elif 'CHEQUE' in pm or 'CHECK' in pm:
                p_choice = 'CHEQUE'
            elif 'BANK' in pm or 'TRANSFER' in pm or 'UPI' in pm:
                p_choice = 'BANK_TRANSFER'
            elif 'CARD' in pm:
                p_choice = 'CARD'
            else:
                p_choice = 'ONLINE'

            being_text = f"Payment for Invoice #{inv.invoice_number} - {inv.customer_name}"
            if p_notes:
                being_text += f" ({p_notes})"

            tpl_id = serializer.validated_data.get('template')
            rv_tpl = None
            if tpl_id:
                rv_tpl = DocumentTemplate.objects.filter(id=tpl_id, company=company, is_active=True).first()
            if not rv_tpl:
                rv_tpl = DocumentTemplate.objects.filter(
                    company=company, doc_type='RECEIPT', is_default=True, is_active=True
                ).first()
            rv_snap = serializer.validated_data.get('template_snapshot') or (rv_tpl.layout_json if rv_tpl else {})
            try:
                words_en = amount_to_words_en(amount, inv.currency)
            except Exception:
                words_en = ''
            try:
                words_ar = amount_to_words_ar(amount, inv.currency)
            except Exception:
                words_ar = ''
            rv = ReceiptVoucher.objects.create(
                company=company,
                created_by=user,
                invoice=inv,
                branch=inv.branch,
                template=rv_tpl,
                template_snapshot=rv_snap,
                quotation=inv.quotation,
                voucher_number=v_num,
                date=payment_date,
                customer_name=inv.customer_name or '',
                customer_phone=inv.customer_phone or '',
                customer_email=inv.customer_email or '',
                amount=amount,
                currency=inv.currency or 'INR',
                total_invoice_amount=inv.grand_total or Decimal('0.00'),
                previously_paid=prev_paid,
                balance_due=rem_balance_dec,
                amount_in_words_en=words_en,
                amount_in_words_ar=words_ar,
                payment_method=p_choice,
                cheque_number=serializer.validated_data.get('cheque_number') or '',
                bank_name=serializer.validated_data.get('bank_name') or '',
                cheque_date=serializer.validated_data.get('cheque_date', None),
                payment_reference=ref,
                being=being_text,
                receiver_name=(serializer.validated_data.get('receiver_name') or '') or getattr(user, 'full_name', '') or getattr(user, 'username', '') or getattr(user, 'email', ''),
                accountant_name=serializer.validated_data.get('accountant_name') or '',
                has_watermark_stamp=bool(serializer.validated_data.get('has_watermark_stamp', True)),
                include_pod_slip=bool(serializer.validated_data.get('include_pod_slip', False)),
                pod_driver_name=serializer.validated_data.get('pod_driver_name') or '',
                pod_receiver_name=serializer.validated_data.get('pod_receiver_name') or '',
                pod_receiver_phone=serializer.validated_data.get('pod_receiver_phone') or '',
                pod_commodity=serializer.validated_data.get('pod_commodity') or '',
                notes=p_notes,
            )
            receipt_data = ReceiptVoucherSerializer(rv).data

        resp_data = InvoiceSerializer(inv).data
        if receipt_data:
            resp_data['receipt_voucher'] = receipt_data
        return Response(resp_data, status=status.HTTP_200_OK)


class ReceiptVoucherListCreateView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_permission('receipts.view_print')()]
        return [require_permission('receipts.create')()]

    def get(self, request):
        user = request.user
        company = user.company
        if not company and not user.is_super_admin:
            return Response([])

        if user.is_super_admin:
            qs = ReceiptVoucher.objects.all()
        elif user.role == 'EMPLOYEE':
            qs = ReceiptVoucher.objects.filter(company=company).filter(
                Q(created_by=user) | Q(invoice__created_by=user)
            )
        else:
            qs = ReceiptVoucher.objects.filter(company=company)

        invoice_id = request.query_params.get('invoice_id') or request.query_params.get('invoice')
        if invoice_id:
            qs = qs.filter(invoice_id=invoice_id)
        quotation_id = request.query_params.get('quotation_id') or request.query_params.get('quotation')
        if quotation_id:
            qs = qs.filter(quotation_id=quotation_id)
        search = request.query_params.get('search')
        if search:
            qs = qs.filter(
                Q(voucher_number__icontains=search.strip()) |
                Q(customer_name__icontains=search.strip()) |
                Q(being__icontains=search.strip())
            )
        date_from = request.query_params.get('date_from')
        date_to = request.query_params.get('date_to')
        if date_from:
            qs = qs.filter(date__gte=date_from)
        if date_to:
            qs = qs.filter(date__lte=date_to)
        return Response(ReceiptVoucherSerializer(qs.order_by('-created_at'), many=True).data)

    def post(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "No company associated."}, status=status.HTTP_400_BAD_REQUEST)

        data = request.data.copy()
        if not data.get('voucher_number'):
            data['voucher_number'] = generate_receipt_voucher_number(company)

        curr = data.get('currency') or getattr(company, 'currency', 'INR') or 'INR'
        data['currency'] = curr
        _attach_template_snapshot(data, company, 'RECEIPT')
        amt = data.get('amount', 0.00)
        if not data.get('amount_in_words_en') and amt:
            data['amount_in_words_en'] = amount_to_words_en(amt, curr)
        if not data.get('amount_in_words_ar') and amt:
            data['amount_in_words_ar'] = amount_to_words_ar(amt, curr)

        serializer = ReceiptVoucherSerializer(data=data)
        if serializer.is_valid():
            rv = serializer.save(
                company=company,
                created_by=request.user
            )
            return Response(ReceiptVoucherSerializer(rv).data, status=status.HTTP_201_CREATED)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)


class ReceiptVoucherDetailView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_permission('receipts.view_print')()]
        if self.request.method == 'DELETE':
            return [require_permission('invoices.delete')()]
        return [require_permission('receipts.create')()]

    def get(self, request, pk):
        user = request.user
        company = user.company
        rv = ReceiptVoucher.objects.filter(id=pk).first()
        if not rv:
            return Response({"error": "Receipt voucher not found."}, status=status.HTTP_404_NOT_FOUND)

        if not user.is_super_admin and rv.company_id != company.id:
            return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

        return Response(ReceiptVoucherSerializer(rv).data)

    def patch(self, request, pk):
        user = request.user
        company = user.company
        rv = ReceiptVoucher.objects.filter(id=pk).first()
        if not rv:
            return Response({"error": "Receipt voucher not found."}, status=status.HTTP_404_NOT_FOUND)

        if not user.is_super_admin and rv.company_id != company.id:
            return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

        serializer = ReceiptVoucherSerializer(rv, data=request.data, partial=True)
        if serializer.is_valid():
            serializer.save()
            return Response(serializer.data)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

    def delete(self, request, pk):
        user = request.user
        company = user.company
        rv = ReceiptVoucher.objects.filter(id=pk).first()
        if not rv:
            return Response({"error": "Receipt voucher not found."}, status=status.HTTP_404_NOT_FOUND)

        if not user.is_super_admin and rv.company_id != company.id:
            return Response({"error": "Unauthorized access."}, status=status.HTTP_403_FORBIDDEN)

        if not user.is_company_admin:
            return Response({"error": "Only company admin can delete receipt vouchers."}, status=status.HTTP_403_FORBIDDEN)

        rv.delete()
        return Response({"message": "Receipt voucher deleted successfully."})


class BillingOverviewKPIView(views.APIView):
    permission_classes = [require_any_permission('quotations.view', 'invoices.view', 'receipts.view_print')]

    def get(self, request):
        user = request.user
        company = user.company
        if not company and not user.is_super_admin:
            return Response({
                "quotation_count": 0,
                "total_quotation_value": 0.0,
                "invoice_count": 0,
                "total_billed": 0.0,
                "total_collected": 0.0,
                "pending_receivables": 0.0,
                "paid_invoice_count": 0,
                "pending_invoice_count": 0,
            })

        if user.is_super_admin:
            q_qs = Quotation.objects.filter(is_deleted=False)
            inv_qs = Invoice.objects.filter(is_deleted=False)
        elif user.role == 'EMPLOYEE':
            # Scoped strictly to employee's own sales and receivables
            q_qs = Quotation.objects.filter(company=company, is_deleted=False).filter(
                Q(created_by=user) | Q(lead__assigned_to=user)
            )
            inv_qs = Invoice.objects.filter(company=company, is_deleted=False).filter(
                Q(created_by=user) | Q(lead__assigned_to=user)
            )
        else:
            q_qs = Quotation.objects.filter(company=company, is_deleted=False)
            inv_qs = Invoice.objects.filter(company=company, is_deleted=False)

        date_from = request.query_params.get('date_from')
        date_to = request.query_params.get('date_to')
        if date_from:
            q_qs = q_qs.filter(date__gte=date_from)
            inv_qs = inv_qs.filter(date__gte=date_from)
        if date_to:
            q_qs = q_qs.filter(date__lte=date_to)
            inv_qs = inv_qs.filter(date__lte=date_to)

        _, _, target_currency, target_symbol = resolve_request_country(request, company=company)
        rates = get_fx_rates()

        q_count = q_qs.count()
        q_by_curr = {}
        for row in q_qs.values('currency').annotate(total_val=Sum('grand_total')):
            curr = (row['currency'] or target_currency).strip().upper()
            q_by_curr[curr] = q_by_curr.get(curr, 0.0) + float(row['total_val'] or 0.0)

        active_inv_qs = inv_qs.exclude(payment_status='CANCELLED')
        inv_count = active_inv_qs.count()
        billed_by_curr = {}
        paid_by_curr = {}
        refunded_by_curr = {}
        pending_by_curr = {}
        for inv in active_inv_qs.only('currency', 'grand_total', 'amount_paid', 'refunded_amount', 'payment_status'):
            curr = (inv.currency or target_currency).strip().upper()
            gt = float(inv.grand_total or 0.0)
            paid = float(inv.amount_paid or 0.0)
            ref = float(inv.refunded_amount or 0.0)
            net_inv = max(0.0, gt - ref)
            net_paid = max(0.0, paid - ref)
            bal = 0.0 if inv.payment_status in ('REFUNDED', 'PARTIALLY_REFUNDED') else max(0.0, gt - paid)
            billed_by_curr[curr] = billed_by_curr.get(curr, 0.0) + net_inv
            paid_by_curr[curr] = paid_by_curr.get(curr, 0.0) + net_paid
            if ref > 0:
                refunded_by_curr[curr] = refunded_by_curr.get(curr, 0.0) + ref
            pending_by_curr[curr] = pending_by_curr.get(curr, 0.0) + bal

        total_quote_val, q_fx, q_text, q_items = build_fx_metric(q_by_curr, target_currency, target_symbol, rates)
        total_billed, inv_fx, inv_text, inv_items = build_fx_metric(billed_by_curr, target_currency, target_symbol, rates)
        total_paid, paid_fx, paid_text, paid_items = build_fx_metric(paid_by_curr, target_currency, target_symbol, rates)
        total_refunded, ref_fx, ref_text, ref_items = build_fx_metric(refunded_by_curr, target_currency, target_symbol, rates)
        pending_receivables, pend_fx, pend_text, pend_items = build_fx_metric(pending_by_curr, target_currency, target_symbol, rates)

        paid_inv_count = active_inv_qs.filter(payment_status='PAID').count()
        pending_inv_count = active_inv_qs.filter(payment_status__in=['PENDING', 'PARTIAL']).count()

        return Response({
            "quotation_count": q_count,
            "total_quotation_value": total_quote_val,
            "invoice_count": inv_count,
            "total_billed": total_billed,
            "total_collected": total_paid,
            "total_refunded": total_refunded,
            "pending_receivables": pending_receivables,
            "paid_invoice_count": paid_inv_count,
            "pending_invoice_count": pending_inv_count,
            "target_currency": target_currency,
            "target_currency_symbol": target_symbol,
            "has_fx_conversion": q_fx or inv_fx or paid_fx or ref_fx or pend_fx,
            "fx_breakdown": {
                "quotations_text": q_text,
                "refunded_text": ref_text,
                "refunded_items": ref_items,
                "invoiced_text": inv_text,
                "collected_text": paid_text,
                "pending_text": pend_text,
                "quotations": q_items,
                "invoiced": inv_items,
                "collected": paid_items,
                "pending": pend_items,
            },
        })


class DocumentTemplateListCreateView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_any_permission(
                'templates.manage',
                'quotations.view', 'quotations.create',
                'invoices.view', 'invoices.create',
                'receipts.view_print', 'receipts.create',
            )()]
        return [require_any_permission(
            'templates.manage',
            'quotations.create', 'quotations.edit', 'quotations.convert_to_invoice',
            'invoices.create', 'invoices.edit',
        )()]

    def get(self, request):
        company = request.user.company
        if not company:
            return Response([], status=status.HTTP_200_OK)
        qs = DocumentTemplate.objects.filter(company=company, is_active=True)
        doc_type = request.query_params.get('doc_type')
        if doc_type:
            qs = qs.filter(doc_type=doc_type.upper())
        branch_id = request.query_params.get('branch_id')
        if branch_id:
            qs = qs.filter(Q(branch_id=branch_id) | Q(branch__isnull=True))
        return Response(DocumentTemplateSerializer(qs, many=True).data)

    def post(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "No company associated."}, status=status.HTTP_400_BAD_REQUEST)
        serializer = DocumentTemplateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        with transaction.atomic():
            is_default = serializer.validated_data.get('is_default', False)
            doc_type = serializer.validated_data['doc_type']
            branch = serializer.validated_data.get('branch')
            if is_default:
                DocumentTemplate.objects.filter(
                    company=company, doc_type=doc_type, branch=branch, is_default=True
                ).update(is_default=False)
            tpl = serializer.save(company=company, created_by=request.user)
        return Response(DocumentTemplateSerializer(tpl).data, status=status.HTTP_201_CREATED)


class DocumentTemplateDetailView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_any_permission(
                'templates.manage',
                'quotations.view', 'quotations.create',
                'invoices.view', 'invoices.create',
                'receipts.view_print', 'receipts.create',
            )()]
        return [require_any_permission(
            'templates.manage',
            'quotations.create', 'quotations.edit', 'quotations.convert_to_invoice',
            'invoices.create', 'invoices.edit',
        )()]

    def _get_obj(self, request, pk):
        return DocumentTemplate.objects.filter(id=pk, company=request.user.company).first()

    def get(self, request, pk):
        tpl = self._get_obj(request, pk)
        if not tpl:
            return Response({"error": "Template not found."}, status=status.HTTP_404_NOT_FOUND)
        return Response(DocumentTemplateSerializer(tpl).data)

    def patch(self, request, pk):
        tpl = self._get_obj(request, pk)
        if not tpl:
            return Response({"error": "Template not found."}, status=status.HTTP_404_NOT_FOUND)
        serializer = DocumentTemplateSerializer(tpl, data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        with transaction.atomic():
            if serializer.validated_data.get('is_default') is True:
                doc_type = serializer.validated_data.get('doc_type', tpl.doc_type)
                branch = serializer.validated_data.get('branch', tpl.branch)
                DocumentTemplate.objects.filter(
                    company=request.user.company, doc_type=doc_type, branch=branch, is_default=True
                ).exclude(id=tpl.id).update(is_default=False)
            tpl = serializer.save()
        return Response(DocumentTemplateSerializer(tpl).data)

    def put(self, request, pk):
        return self.patch(request, pk)

    def delete(self, request, pk):
        tpl = self._get_obj(request, pk)
        if not tpl:
            return Response({"error": "Template not found."}, status=status.HTTP_404_NOT_FOUND)
        tpl.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class DocumentTemplateSetDefaultView(views.APIView):
    permission_classes = [require_permission('templates.manage')]

    def post(self, request, pk):
        tpl = DocumentTemplate.objects.filter(id=pk, company=request.user.company, is_active=True).first()
        if not tpl:
            return Response({"error": "Template not found."}, status=status.HTTP_404_NOT_FOUND)
        with transaction.atomic():
            DocumentTemplate.objects.filter(
                company=request.user.company, doc_type=tpl.doc_type, branch=tpl.branch, is_default=True
            ).update(is_default=False)
            tpl.is_default = True
            tpl.save(update_fields=['is_default', 'updated_at'])
        return Response(DocumentTemplateSerializer(tpl).data)
