from django.db import transaction
from apps.leads.models import Customer


def convert_lead_to_customer(lead, converted_by=None):
    """
    Promotes a Lead (status='COMPLETED') into a Customer record,
    backfilling any existing Quotations & Invoices linked to that Lead.
    """
    if not lead or not lead.company_id:
        return None

    with transaction.atomic():
        if lead.status != 'COMPLETED':
            lead.status = 'COMPLETED'
            lead.save(update_fields=['status'])

        customer = Customer.objects.filter(source_lead=lead, company=lead.company).first()
        if not customer and lead.normalized_phone:
            customer = Customer.objects.filter(
                company=lead.company,
                normalized_phone=lead.normalized_phone,
            ).first()
            if customer and not customer.source_lead_id:
                customer.source_lead = lead
                customer.save(update_fields=['source_lead'])

        if not customer:
            notes = ''
            if isinstance(lead.custom_fields, dict):
                notes = str(lead.custom_fields.get('notes', '') or '')
            customer = Customer.objects.create(
                company=lead.company,
                source_lead=lead,
                branch=lead.branch,
                account_manager=lead.assigned_to or converted_by,
                name=lead.full_name,
                business_name=lead.business_name or '',
                phone=lead.raw_phone or '',
                normalized_phone=lead.normalized_phone or '',
                secondary_phone=lead.secondary_phone or '',
                email=lead.email or '',
                city=lead.city or '',
                state=lead.state or '',
                notes=notes,
            )

        # Backfill existing Quotations and Invoices linked to this Lead
        from apps.billing.models import Quotation, Invoice
        Quotation.objects.filter(
            company=lead.company,
            lead=lead,
            customer__isnull=True,
        ).update(customer=customer)
        Invoice.objects.filter(
            company=lead.company,
            lead=lead,
            customer__isnull=True,
        ).update(customer=customer)

        # Fill missing billing metadata onto customer if available from latest quotation/invoice
        latest_doc = (
            Invoice.objects.filter(company=lead.company, customer=customer).order_by('-created_at').first()
            or Quotation.objects.filter(company=lead.company, customer=customer).order_by('-created_at').first()
        )
        if latest_doc:
            update_fields = []
            if not customer.address and getattr(latest_doc, 'customer_address', ''):
                customer.address = latest_doc.customer_address
                update_fields.append('address')
            if not customer.gstin_trn and getattr(latest_doc, 'cr_number', ''):
                customer.gstin_trn = latest_doc.cr_number
                update_fields.append('gstin_trn')
            if not customer.client_code and getattr(latest_doc, 'client_code', ''):
                customer.client_code = latest_doc.client_code
                update_fields.append('client_code')
            if update_fields:
                customer.save(update_fields=update_fields)

    return customer
