import html
import logging
import secrets

from django.conf import settings
from django.core.mail import EmailMultiAlternatives

logger = logging.getLogger(__name__)

ROLE_LABELS = {
    'MASTER_ADMIN': 'Master Admin',
    'SUPER_ADMIN': 'Super Admin',
    'COMPANY_ADMIN': 'Company Admin',
    'MANAGER': 'Manager',
    'EMPLOYEE': 'Employee',
}


def generate_temporary_password(length: int = 10) -> str:
    """Generate a random temporary password with letters, digits, and a symbol."""
    length = max(length, 8)
    upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
    lower = 'abcdefghijkmnopqrstuvwxyz'
    digits = '23456789'
    symbols = '@#$%&*'
    required = [
        secrets.choice(upper),
        secrets.choice(lower),
        secrets.choice(digits),
        secrets.choice(symbols),
    ]
    pool = upper + lower + digits
    rest = [secrets.choice(pool) for _ in range(length - len(required))]
    chars = required + rest
    secrets.SystemRandom().shuffle(chars)
    return ''.join(chars)


def send_credentials_email(
    *,
    recipient_email: str,
    full_name: str,
    role: str,
    password: str,
    company_name: str = '',
    username: str = '',
    is_reset: bool = False,
) -> tuple[bool, str | None]:
    """
    Send a branded Total Desk HTML + plain-text email containing login credentials.
    Uses pure HTML/CSS branding (no image attachments) so there are never broken images
    or attachment flags. Returns (True, None) on success, or (False, error_message) on failure.
    """
    recipient = (recipient_email or '').strip()
    if not recipient:
        return False, 'Recipient email address is empty.'

    login_url = getattr(settings, 'FRONTEND_URL', 'https://totaldesk.app').rstrip('/')
    role_label = ROLE_LABELS.get(role, role.replace('_', ' ').title() if role else 'User')
    display_name = (full_name or '').strip() or 'Team Member'

    if is_reset:
        subject = f'Total Desk access updated for {display_name}'
        headline = 'Account Access Updated'
        intro = (
            'Your administrator has updated your Total Desk access details. '
            'You can use the credentials below to open your workspace.'
        )
    else:
        subject = (
            f'Total Desk workspace ready for {company_name}'
            if company_name
            else f'Total Desk account ready for {display_name}'
        )
        headline = 'Welcome to Total Desk'
        intro = (
            f'Your Total Desk workspace for <strong>{html.escape(company_name)}</strong> '
            'has been set up. Here are your account details.'
            if company_name
            else 'Your Total Desk account has been set up. Here are your account details.'
        )

    safe_name = html.escape(display_name)
    safe_email = html.escape(recipient)
    safe_password = html.escape(password)
    safe_role = html.escape(role_label)
    safe_company = html.escape(company_name) if company_name else ''
    safe_username = html.escape(username) if username else ''
    safe_login_url = html.escape(login_url)

    company_row = (
        f'''
        <tr>
          <td style="padding:11px 16px;border-bottom:1px solid #E2E8F0;color:#64748B;font-size:13px;width:130px;">Workspace</td>
          <td style="padding:11px 16px;border-bottom:1px solid #E2E8F0;color:#0F172A;font-size:13px;font-weight:600;">{safe_company}</td>
        </tr>
        '''
        if safe_company
        else ''
    )

    username_row = (
        f'''
        <tr>
          <td style="padding:11px 16px;border-bottom:1px solid #E2E8F0;color:#64748B;font-size:13px;width:130px;">Username</td>
          <td style="padding:11px 16px;border-bottom:1px solid #E2E8F0;color:#0F172A;font-size:13px;font-weight:600;">{safe_username}</td>
        </tr>
        '''
        if safe_username
        else ''
    )

    html_body = f'''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>{html.escape(subject)}</title>
</head>
<body style="margin:0;padding:0;background-color:#F1F5F9;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color:#F1F5F9;padding:32px 16px;">
    <tr>
      <td align="center">
        <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="max-width:580px;background-color:#FFFFFF;border-radius:16px;overflow:hidden;border:1px solid #E2E8F0;">
          <!-- Header (Zero-attachment crisp HTML/CSS Brand Mark) -->
          <tr>
            <td style="background-color:#0F172A;padding:24px 28px;">
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0">
                <tr>
                  <td width="56" style="width:56px;vertical-align:middle;">
                    <table role="presentation" cellspacing="0" cellpadding="0" border="0">
                      <tr>
                        <td align="center" valign="middle" width="44" height="44" style="width:44px;height:44px;background-color:#2563EB;border-radius:10px;color:#FFFFFF;font-size:16px;font-weight:800;letter-spacing:0.5px;">
                          TD
                        </td>
                      </tr>
                    </table>
                  </td>
                  <td style="vertical-align:middle;">
                    <div style="color:#FFFFFF;font-size:20px;font-weight:700;letter-spacing:-0.3px;">Total Desk</div>
                    <div style="color:#94A3B8;font-size:12px;margin-top:2px;">Enterprise CRM &amp; Workforce Platform</div>
                  </td>
                </tr>
              </table>
            </td>
          </tr>

          <!-- Accent Bar -->
          <tr>
            <td style="height:4px;background-color:#2563EB;font-size:0;line-height:0;">&nbsp;</td>
          </tr>

          <!-- Main Content -->
          <tr>
            <td style="padding:30px 28px 24px 28px;">
              <h1 style="margin:0 0 12px 0;color:#0F172A;font-size:21px;font-weight:700;line-height:1.3;">{html.escape(headline)}</h1>
              <p style="margin:0 0 14px 0;color:#334155;font-size:14px;line-height:1.6;">Hi {safe_name},</p>
              <p style="margin:0 0 22px 0;color:#475569;font-size:14px;line-height:1.6;">{intro}</p>

              <!-- Credentials Card -->
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color:#F8FAFC;border:1px solid #CBD5E1;border-radius:12px;overflow:hidden;">
                {company_row}
                <tr>
                  <td style="padding:11px 16px;border-bottom:1px solid #E2E8F0;color:#64748B;font-size:13px;width:130px;">Role</td>
                  <td style="padding:11px 16px;border-bottom:1px solid #E2E8F0;color:#0F172A;font-size:13px;font-weight:600;">{safe_role}</td>
                </tr>
                <tr>
                  <td style="padding:11px 16px;border-bottom:1px solid #E2E8F0;color:#64748B;font-size:13px;width:130px;">Email</td>
                  <td style="padding:11px 16px;border-bottom:1px solid #E2E8F0;color:#0F172A;font-size:13px;font-weight:600;">{safe_email}</td>
                </tr>
                {username_row}
                <tr>
                  <td style="padding:13px 16px;color:#64748B;font-size:13px;width:130px;vertical-align:middle;">Password</td>
                  <td style="padding:13px 16px;vertical-align:middle;">
                    <span style="display:inline-block;background-color:#EFF6FF;border:1px solid #BFDBFE;color:#1D4ED8;font-family:'Courier New',Courier,monospace;font-size:15px;font-weight:700;letter-spacing:0.6px;padding:6px 12px;border-radius:8px;">{safe_password}</span>
                  </td>
                </tr>
              </table>

              <p style="margin:22px 0 0 0;color:#334155;font-size:13.5px;line-height:1.6;">
                <strong>Workspace Portal:</strong> <a href="{safe_login_url}" style="color:#2563EB;text-decoration:none;">{safe_login_url}</a>
              </p>

              <p style="margin:14px 0 0 0;color:#64748B;font-size:13px;line-height:1.6;">
                Once signed in, you can update your password anytime from the <strong>Change Password</strong> option in your account menu.
              </p>
            </td>
          </tr>

          <!-- Footer -->
          <tr>
            <td style="background-color:#F8FAFC;border-top:1px solid #E2E8F0;padding:16px 28px;text-align:center;">
              <div style="color:#64748B;font-size:12px;line-height:1.5;">
                Total Desk &bull; Need help? Reply directly to this email.
              </div>
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>'''

    plain_lines = [
        f'Hi {display_name},',
        '',
        'Your Total Desk access details have been updated.' if is_reset else 'Your Total Desk account has been set up.',
        '',
        *([f'Workspace: {company_name}'] if company_name else []),
        f'Role: {role_label}',
        f'Email: {recipient}',
        *([f'Username: {username}'] if username else []),
        f'Password: {password}',
        f'Workspace Portal: {login_url}',
        '',
        'Once signed in, you can update your password anytime from the Change Password option in your account menu.',
    ]
    text_body = '\n'.join(plain_lines)

    reply_addr = getattr(settings, 'EMAIL_HOST_USER', '') or settings.DEFAULT_FROM_EMAIL

    try:
        msg = EmailMultiAlternatives(
            subject=subject,
            body=text_body,
            from_email=settings.DEFAULT_FROM_EMAIL,
            to=[recipient],
            reply_to=[reply_addr] if reply_addr else None,
        )
        msg.attach_alternative(html_body, 'text/html')
        msg.send(fail_silently=False)
        return True, None
    except Exception as exc:
        logger.exception('Failed to send credentials email to %s', recipient)
        return False, str(exc)
