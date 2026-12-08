from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.core import mail
from django.test import TestCase
from rest_framework.test import APIClient

from apps.companies.models import Company, Plan

User = get_user_model()


class CredentialEmailFlowsTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.plan = Plan.objects.create(
            name='Starter',
            code='starter',
            price_monthly=999,
            price_yearly=9990,
            allowed_menus=['dashboard', 'employees', 'leads'],
        )
        self.master = User.objects.create_user(
            email='master@totaldesk.app',
            password='MasterPassword@123',
            first_name='Root',
            last_name='Admin',
            role='MASTER_ADMIN',
            is_active=True,
            is_staff=True,
        )
        self.company = Company.objects.create(
            name='Apex Solutions',
            contact_email='apex@example.com',
            plan=self.plan,
            status='ACTIVE',
        )
        self.company_admin = User.objects.create_user(
            email='admin@apex.example.com',
            password='AdminPassword@123',
            first_name='Apex',
            last_name='Admin',
            role='COMPANY_ADMIN',
            company=self.company,
            is_active=True,
        )

    def test_employee_create_auto_password_and_email(self):
        self.client.force_authenticate(user=self.company_admin)
        res = self.client.post(
            '/api/v1/accounts/employees/',
            {
                'email': 'emp1@apex.example.com',
                'first_name': 'Jane',
                'last_name': 'Doe',
                'role': 'EMPLOYEE',
            },
            format='json',
        )
        self.assertEqual(res.status_code, 201, res.data)
        self.assertTrue(res.data['email_sent'])
        self.assertTrue(len(res.data['temp_password']) >= 8)
        self.assertEqual(len(mail.outbox), 1)
        self.assertIn('emp1@apex.example.com', mail.outbox[0].to)
        self.assertEqual(len(mail.outbox[0].attachments), 0)

        emp = User.objects.get(email='emp1@apex.example.com')
        self.assertTrue(emp.check_password(res.data['temp_password']))

    def test_employee_reset_password_with_email_edit_and_resend(self):
        emp = User.objects.create_user(
            email='typo@apex.example.com',
            password='OldPassword@123',
            first_name='Sam',
            role='EMPLOYEE',
            company=self.company,
            is_active=True,
        )
        self.client.force_authenticate(user=self.company_admin)
        res = self.client.post(
            f'/api/v1/accounts/employees/{emp.id}/reset-password/',
            {'email': 'fixed@apex.example.com'},
            format='json',
        )
        self.assertEqual(res.status_code, 200, res.data)
        self.assertTrue(res.data['email_sent'])
        self.assertEqual(res.data['email'], 'fixed@apex.example.com')
        emp.refresh_from_db()
        self.assertEqual(emp.email, 'fixed@apex.example.com')
        self.assertTrue(emp.check_password(res.data['temp_password']))
        self.assertEqual(len(mail.outbox), 1)
        self.assertIn('fixed@apex.example.com', mail.outbox[0].to)

    def test_company_create_sends_admin_email(self):
        self.client.force_authenticate(user=self.master)
        res = self.client.post(
            '/api/v1/companies/',
            {
                'name': 'Nova Corp',
                'admin_email': 'owner@novacorp.example.com',
                'admin_first_name': 'Nova',
                'plan_id': 'starter',
            },
            format='json',
        )
        self.assertEqual(res.status_code, 201, res.data)
        self.assertTrue(res.data['email_sent'])
        self.assertTrue(len(res.data['temp_password']) >= 8)
        self.assertEqual(len(mail.outbox), 1)
        self.assertIn('owner@novacorp.example.com', mail.outbox[0].to)

    def test_super_admin_create_and_reset_sends_email(self):
        self.client.force_authenticate(user=self.master)
        res = self.client.post(
            '/api/v1/companies/super-admins/',
            {
                'email': 'sa1@totaldesk.app',
                'first_name': 'Super',
                'last_name': 'One',
                'role': 'SUPER_ADMIN',
            },
            format='json',
        )
        self.assertEqual(res.status_code, 201, res.data)
        self.assertTrue(res.data['email_sent'])
        self.assertEqual(len(mail.outbox), 1)

        sa_id = res.data['id']
        res_reset = self.client.post(
            f'/api/v1/companies/super-admins/{sa_id}/reset-password/',
            {},
            format='json',
        )
        self.assertEqual(res_reset.status_code, 200, res_reset.data)
        self.assertTrue(res_reset.data['email_sent'])
        self.assertEqual(len(mail.outbox), 2)

    @patch('django.core.mail.EmailMultiAlternatives.send', side_effect=RuntimeError('SMTP down'))
    def test_creation_does_not_fail_when_smtp_errors(self, _mock_send):
        self.client.force_authenticate(user=self.company_admin)
        res = self.client.post(
            '/api/v1/accounts/employees/',
            {
                'email': 'emp2@apex.example.com',
                'first_name': 'Alex',
                'role': 'EMPLOYEE',
            },
            format='json',
        )
        self.assertEqual(res.status_code, 201, res.data)
        self.assertFalse(res.data['email_sent'])
        self.assertIn('SMTP down', res.data['email_error'])
        self.assertTrue(User.objects.filter(email='emp2@apex.example.com').exists())
