import ipaddress
import urllib.request
from datetime import timedelta, timezone as dt_timezone
from zoneinfo import ZoneInfo
from django.core.cache import cache
from django.utils import timezone as dj_timezone

COUNTRY_TIMEZONES = {
    # South Asia
    'IN': ('Asia/Kolkata', 330),
    'PK': ('Asia/Karachi', 300),
    'BD': ('Asia/Dhaka', 360),
    'LK': ('Asia/Colombo', 330),
    'NP': ('Asia/Kathmandu', 345),
    'MV': ('Indian/Maldives', 300),
    # Middle East / GCC
    'QA': ('Asia/Qatar', 180),
    'AE': ('Asia/Dubai', 240),
    'SA': ('Asia/Riyadh', 180),
    'OM': ('Asia/Muscat', 240),
    'KW': ('Asia/Kuwait', 180),
    'BH': ('Asia/Bahrain', 180),
    'JO': ('Asia/Amman', 180),
    'LB': ('Asia/Beirut', 120),
    'IQ': ('Asia/Baghdad', 180),
    'EG': ('Africa/Cairo', 120),
    'TR': ('Europe/Istanbul', 180),
    'IL': ('Asia/Jerusalem', 120),
    # Southeast & East Asia
    'SG': ('Asia/Singapore', 480),
    'MY': ('Asia/Kuala_Lumpur', 480),
    'ID': ('Asia/Jakarta', 420),
    'TH': ('Asia/Bangkok', 420),
    'VN': ('Asia/Ho_Chi_Minh', 420),
    'PH': ('Asia/Manila', 480),
    'HK': ('Asia/Hong_Kong', 480),
    'CN': ('Asia/Shanghai', 480),
    'TW': ('Asia/Taipei', 480),
    'JP': ('Asia/Tokyo', 540),
    'KR': ('Asia/Seoul', 540),
    # Europe
    'GB': ('Europe/London', 0),
    'UK': ('Europe/London', 0),
    'IE': ('Europe/Dublin', 0),
    'PT': ('Europe/Lisbon', 0),
    'FR': ('Europe/Paris', 60),
    'DE': ('Europe/Berlin', 60),
    'IT': ('Europe/Rome', 60),
    'ES': ('Europe/Madrid', 60),
    'NL': ('Europe/Amsterdam', 60),
    'BE': ('Europe/Brussels', 60),
    'CH': ('Europe/Zurich', 60),
    'AT': ('Europe/Vienna', 60),
    'SE': ('Europe/Stockholm', 60),
    'NO': ('Europe/Oslo', 60),
    'DK': ('Europe/Copenhagen', 60),
    'PL': ('Europe/Warsaw', 60),
    'GR': ('Europe/Athens', 120),
    'RO': ('Europe/Bucharest', 120),
    'RU': ('Europe/Moscow', 180),
    # Americas
    'US': ('America/New_York', -300),
    'CA': ('America/Toronto', -300),
    'MX': ('America/Mexico_City', -360),
    'BR': ('America/Sao_Paulo', -180),
    'AR': ('America/Argentina/Buenos_Aires', -180),
    'CO': ('America/Bogota', -300),
    'CL': ('America/Santiago', -240),
    # Africa
    'ZA': ('Africa/Johannesburg', 120),
    'NG': ('Africa/Lagos', 60),
    'KE': ('Africa/Nairobi', 180),
    'GH': ('Africa/Accra', 0),
    'MA': ('Africa/Casablanca', 60),
    # Oceania
    'AU': ('Australia/Sydney', 600),
    'NZ': ('Pacific/Auckland', 720),
}

DIAL_CODE_TO_ISO = {
    '+91': 'IN', '91': 'IN',
    '+92': 'PK', '92': 'PK',
    '+880': 'BD', '880': 'BD',
    '+94': 'LK', '94': 'LK',
    '+977': 'NP', '977': 'NP',
    '+960': 'MV', '960': 'MV',
    '+974': 'QA', '974': 'QA',
    '+971': 'AE', '971': 'AE',
    '+966': 'SA', '966': 'SA',
    '+968': 'OM', '968': 'OM',
    '+965': 'KW', '965': 'KW',
    '+973': 'BH', '973': 'BH',
    '+962': 'JO', '962': 'JO',
    '+961': 'LB', '961': 'LB',
    '+964': 'IQ', '964': 'IQ',
    '+20': 'EG', '20': 'EG',
    '+90': 'TR', '90': 'TR',
    '+972': 'IL', '972': 'IL',
    '+65': 'SG', '65': 'SG',
    '+60': 'MY', '60': 'MY',
    '+62': 'ID', '62': 'ID',
    '+66': 'TH', '66': 'TH',
    '+84': 'VN', '84': 'VN',
    '+63': 'PH', '63': 'PH',
    '+852': 'HK', '852': 'HK',
    '+86': 'CN', '86': 'CN',
    '+886': 'TW', '886': 'TW',
    '+81': 'JP', '81': 'JP',
    '+82': 'KR', '82': 'KR',
    '+44': 'GB', '44': 'GB',
    '+353': 'IE', '353': 'IE',
    '+351': 'PT', '351': 'PT',
    '+33': 'FR', '33': 'FR',
    '+49': 'DE', '49': 'DE',
    '+39': 'IT', '39': 'IT',
    '+34': 'ES', '34': 'ES',
    '+31': 'NL', '31': 'NL',
    '+32': 'BE', '32': 'BE',
    '+41': 'CH', '41': 'CH',
    '+43': 'AT', '43': 'AT',
    '+46': 'SE', '46': 'SE',
    '+47': 'NO', '47': 'NO',
    '+45': 'DK', '45': 'DK',
    '+48': 'PL', '48': 'PL',
    '+30': 'GR', '30': 'GR',
    '+40': 'RO', '40': 'RO',
    '+7': 'RU', '7': 'RU',
    '+1': 'US', '1': 'US',
    '+52': 'MX', '52': 'MX',
    '+55': 'BR', '55': 'BR',
    '+54': 'AR', '54': 'AR',
    '+57': 'CO', '57': 'CO',
    '+56': 'CL', '56': 'CL',
    '+27': 'ZA', '27': 'ZA',
    '+234': 'NG', '234': 'NG',
    '+254': 'KE', '254': 'KE',
    '+233': 'GH', '233': 'GH',
    '+212': 'MA', '212': 'MA',
    '+61': 'AU', '61': 'AU',
    '+64': 'NZ', '64': 'NZ',
}


def get_company_tz(company):
    """Resolve the company's local tzinfo from its timezone, country ISO, or dial code (with safe fixed-offset fallback)."""
    if company is not None:
        explicit_tz = (getattr(company, 'timezone', '') or '').strip()
        if explicit_tz:
            try:
                return ZoneInfo(explicit_tz)
            except Exception:
                pass
    iso = ''
    if company is not None:
        iso = (getattr(company, 'default_country_iso', '') or '').strip().upper()
        if iso not in COUNTRY_TIMEZONES:
            dial = (getattr(company, 'default_country_code', '') or '').strip()
            iso = DIAL_CODE_TO_ISO.get(dial, '')
    tz_name, offset_mins = COUNTRY_TIMEZONES.get(iso, ('Asia/Kolkata', 330))
    try:
        return ZoneInfo(tz_name)
    except Exception:
        return dt_timezone(timedelta(minutes=offset_mins))


def get_company_local_now(company, now=None):
    """Return current datetime converted to the company's local timezone."""
    ref = now or dj_timezone.now()
    return ref.astimezone(get_company_tz(company))


def get_company_local_date(company, now=None):
    """Return today's date in the company's local timezone."""
    return get_company_local_now(company, now=now).date()

COUNTRY_META = {
    'IN': ('+91', 'INR', '₹'),
    'QA': ('+974', 'QAR', 'QAR'),
    'AE': ('+971', 'AED', 'AED'),
    'SA': ('+966', 'SAR', 'SAR'),
    'OM': ('+968', 'OMR', 'OMR'),
    'KW': ('+965', 'KWD', 'KWD'),
    'BH': ('+973', 'BHD', 'BHD'),
    'US': ('+1', 'USD', '$'),
    'GB': ('+44', 'GBP', '£'),
    'UK': ('+44', 'GBP', '£'),
}


def _extract_client_ip(request):
    if not request:
        return None
    xff = request.META.get('HTTP_X_FORWARDED_FOR')
    if xff:
        ip = xff.split(',')[0].strip()
        if ip:
            return ip
    return request.META.get('REMOTE_ADDR')


def _is_public_ip(ip_str):
    if not ip_str:
        return False
    try:
        ip_obj = ipaddress.ip_address(ip_str.strip())
        return not (
            ip_obj.is_private
            or ip_obj.is_loopback
            or ip_obj.is_link_local
            or ip_obj.is_reserved
            or ip_obj.is_multicast
        )
    except ValueError:
        return False


def _lookup_ip_country(ip_str):
    cache_key = f'geoip_iso_{ip_str}'
    cached = cache.get(cache_key)
    if cached is not None:
        return cached or None

    iso = ''
    try:
        req = urllib.request.Request(
            f'https://ipapi.co/{ip_str}/country/',
            headers={'User-Agent': 'StepzCall/1.0'},
        )
        with urllib.request.urlopen(req, timeout=1.2) as resp:
            text = resp.read().decode('utf-8', errors='ignore').strip().upper()
            if len(text) == 2 and text.isalpha():
                iso = text
    except Exception:
        iso = ''

    cache.set(cache_key, iso, 86400)
    return iso or None


def resolve_request_country(request, company=None):
    """
    Resolve (country_iso, dial_code, currency, currency_symbol) from:
    1. Client's public IP geolocation (if public IP)
    2. Client-detected country hint (`detected_country_iso` body or `X-Detected-Country` header)
    3. Company's configured country/currency fallback
    """
    detected_iso = None

    if request is not None:
        client_ip = _extract_client_ip(request)
        if _is_public_ip(client_ip):
            detected_iso = _lookup_ip_country(client_ip)

        if not detected_iso:
            body_iso = ''
            if hasattr(request, 'data') and isinstance(request.data, dict):
                body_iso = str(request.data.get('detected_country_iso') or '').strip().upper()
            header_iso = str(request.META.get('HTTP_X_DETECTED_COUNTRY') or '').strip().upper()
            candidate = body_iso or header_iso
            if candidate in COUNTRY_META:
                detected_iso = candidate

    if detected_iso and detected_iso in COUNTRY_META:
        normalized_iso = 'GB' if detected_iso == 'UK' else detected_iso
        dial_code, currency, symbol = COUNTRY_META[detected_iso]
        return normalized_iso, dial_code, currency, symbol

    if company is not None:
        return (
            company.default_country_iso or 'IN',
            company.default_country_code or '+91',
            company.currency or 'INR',
            company.currency_symbol or '₹',
        )

    return 'IN', '+91', 'INR', '₹'
