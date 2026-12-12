from django.contrib.auth import get_user_model
from django.test import TestCase
from rest_framework.test import APIClient

from apps.billing.models import DocumentTemplate, Invoice, Quotation, ReceiptVoucher
from apps.companies.models import Company, Plan

User = get_user_model()


class BillingConversionAndPaymentTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.plan = Plan.objects.create(
            name='Pro',
            code='pro',
            price_monthly=1999,
            price_yearly=19990,
            currency='INR',
            allowed_menus=['dashboard', 'quotations', 'billing'],
        )
        self.company = Company.objects.create(
            name='Billing Test Co',
            contact_email='billing@testco.example.com',
            plan=self.plan,
            status='ACTIVE',
        )
        self.admin = User.objects.create_user(
            email='admin@testco.example.com',
            password='AdminPassword@123',
            first_name='Admin',
            role='COMPANY_ADMIN',
            company=self.company,
            is_active=True,
        )
        self.super_admin = User.objects.create_user(
            email='sa@totaldesk.app',
            password='SuperPassword@123',
            first_name='Super',
            role='SUPER_ADMIN',
            is_active=True,
            is_staff=True,
        )
        self.receipt_tpl = DocumentTemplate.objects.create(
            company=self.company,
            name='Default Receipt',
            doc_type='RECEIPT',
            is_default=True,
            is_active=True,
            layout_json={'primary_color': '#2563EB'},
        )
        self.client.force_authenticate(user=self.admin)

    def test_zero_qty_cost_and_patch_recompute(self):
        res = self.client.post(
            '/api/v1/billing/quotations/',
            {
                'customer_name': 'Client A',
                'customer_phone': '9876543210',
                'items': [
                    {'description': 'Free Item', 'qty': 0, 'unit_price': 100, 'cst': 50, 'total': 0},
                    {'description': 'Paid Item', 'qty': 2, 'unit_price': 200, 'cst': 100, 'total': 400},
                ],
                'subtotal': 400,
                'grand_total': 400,
            },
            format='json',
        )
        self.assertEqual(res.status_code, 201, res.data)
        self.assertEqual(float(res.data['total_cost']), 200.0)
        self.assertEqual(float(res.data['gross_margin']), 200.0)

        qid = res.data['id']
        patch_res = self.client.patch(
            f'/api/v1/billing/quotations/{qid}/',
            {
                'items': [
                    {'description': 'Paid Item', 'qty': 3, 'unit_price': 200, 'cst': 100, 'total': 600},
                ],
                'grand_total': 600,
            },
            format='json',
        )
        self.assertEqual(patch_res.status_code, 200, patch_res.data)
        self.assertEqual(float(patch_res.data['total_cost']), 300.0)
        self.assertEqual(float(patch_res.data['gross_margin']), 300.0)

    def test_convert_quotation_recomputes_margin_and_blocks_duplicate_or_expired(self):
        quote = Quotation.objects.create(
            company=self.company,
            quotation_number='QT-2026-0001',
            customer_name='Client B',
            status='EXPIRED',
            items=[{'description': 'Item 1', 'qty': 1, 'unit_price': 500, 'cst': 200, 'total': 500}],
            subtotal=500,
            grand_total=500,
            total_cost=200,
            gross_margin=300,
        )
        res_exp = self.client.post(f'/api/v1/billing/quotations/{quote.id}/convert-to-invoice/', {}, format='json')
        self.assertEqual(res_exp.status_code, 403)

        quote.status = 'APPROVED'
        quote.save(update_fields=['status'])

        self.client.force_authenticate(user=self.super_admin)
        res_conv = self.client.post(
            f'/api/v1/billing/quotations/{quote.id}/convert-to-invoice/',
            {
                'items': [{'description': 'Item 1', 'qty': 2, 'unit_price': 450, 'cst': 150, 'total': 900}],
                'subtotal': 900,
                'grand_total': 900,
            },
            format='json',
        )
        self.assertEqual(res_conv.status_code, 201, res_conv.data)
        self.assertEqual(float(res_conv.data['total_cost']), 300.0)
        self.assertEqual(float(res_conv.data['gross_margin']), 600.0)

        res_dup = self.client.post(f'/api/v1/billing/quotations/{quote.id}/convert-to-invoice/', {}, format='json')
        self.assertEqual(res_dup.status_code, 400)

    def test_payment_precision_marks_paid_and_receipt_uses_receipt_template(self):
        inv = Invoice.objects.create(
            company=self.company,
            invoice_number='INV-2026-0001',
            customer_name='Client C',
            currency='INR',
            subtotal=100,
            grand_total=100,
        )
        res_pay = self.client.post(
            f'/api/v1/billing/invoices/{inv.id}/record-payment/',
            {'amount': 100.00, 'payment_mode': 'CASH', 'generate_receipt': True},
            format='json',
        )
        self.assertEqual(res_pay.status_code, 200, res_pay.data)
        self.assertEqual(res_pay.data['payment_status'], 'PAID')
        self.assertEqual(ReceiptVoucher.objects.filter(invoice=inv).count(), 1)

        res_rv = self.client.post(
            '/api/v1/billing/receipt-vouchers/',
            {'customer_name': 'Client C', 'amount': 50.00, 'payment_method': 'CASH'},
            format='json',
        )
        self.assertEqual(res_rv.status_code, 201, res_rv.data)
        self.assertEqual(res_rv.data['template_snapshot'], {'primary_color': '#2563EB'})
