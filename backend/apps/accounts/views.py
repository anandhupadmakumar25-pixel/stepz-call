import math
from datetime import datetime
from rest_framework import generics, status, views
from rest_framework.response import Response
from rest_framework.permissions import IsAuthenticated, AllowAny
from rest_framework_simplejwt.views import TokenObtainPairView
from rest_framework_simplejwt.tokens import RefreshToken
from django.contrib.auth import get_user_model
from django.db import transaction, models
from django.utils import timezone

from apps.accounts.email_service import (
    generate_temporary_password,
    send_credentials_email,
)
from apps.accounts.models import (
    Team, EmployeeProfile, Department, AttendanceRecord, FieldVisit, FieldShop, CustomRole,
    SectionDelegation, PermissionAuditLog,
)
from apps.accounts.permissions_catalog import (
    PERMISSION_GROUPS, ALL_PERMISSION_KEYS, get_menu_key_for_permission,
)
from apps.accounts.region_utils import get_company_local_now
from apps.leads.models import Branch
from apps.accounts.serializers import (
    CustomTokenObtainPairSerializer,
    UserProfileSerializer,
    EmployeeListSerializer,
    EmployeeCreateSerializer,
    TeamSerializer,
    DepartmentSerializer,
    CustomRoleSerializer,
    AttendanceRecordSerializer,
    FieldVisitSerializer,
    FieldShopSerializer,
    ChangePasswordSerializer,
    SectionDelegationSerializer,
    PermissionAuditLogSerializer,
)
from apps.core.permissions import (
    IsCompanyAdmin, IsManager, require_permission, require_any_permission,
)


def _get_client_ip(request):
    xff = request.META.get('HTTP_X_FORWARDED_FOR')
    if xff:
        return xff.split(',')[0].strip()
    return request.META.get('REMOTE_ADDR')


def _log_permission_audit(request, action, target_model='', target_id='', details=None, on_behalf_of=None):
    company = getattr(request.user, 'company', None)
    if not company:
        return
    PermissionAuditLog.objects.create(
        company=company,
        actor=request.user,
        on_behalf_of=on_behalf_of,
        action=action,
        target_model=target_model,
        target_id=str(target_id) if target_id else '',
        details=details or {},
        ip_address=_get_client_ip(request),
    )

User = get_user_model()

class CustomTokenObtainPairView(TokenObtainPairView):
    permission_classes = [AllowAny]
    serializer_class = CustomTokenObtainPairSerializer

class LogoutView(views.APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        try:
            refresh_token = request.data.get("refresh")
            if refresh_token:
                token = RefreshToken(refresh_token)
                token.blacklist()
            return Response({"message": "Successfully logged out."}, status=status.HTTP_200_OK)
        except Exception as e:
            return Response({"error": str(e)}, status=status.HTTP_400_BAD_REQUEST)

class UserProfileView(generics.RetrieveUpdateAPIView):
    serializer_class = UserProfileSerializer
    permission_classes = [IsAuthenticated]

    def get_object(self):
        return self.request.user

class EmployeeListCreateView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_any_permission('employees.view', 'employees.create', 'employees.edit', 'delegation.manage', 'leads.assign', 'tasks.manage_team')()]
        return [require_permission('employees.create')()]

    def get(self, request):
        company = request.user.company
        if not company:
            if request.user.is_super_admin:
                employees = User.objects.filter(role__in=['COMPANY_ADMIN', 'MANAGER', 'EMPLOYEE'])
            else:
                return Response([])
        else:
            employees = User.objects.filter(company=company, role__in=['COMPANY_ADMIN', 'MANAGER', 'EMPLOYEE'])
            
        # Optional query filters
        role = request.query_params.get('role')
        if role:
            employees = employees.filter(role=role)
        branch_id = request.query_params.get('branch')
        if branch_id and branch_id != 'ALL':
            employees = employees.filter(branch_id=branch_id)
        team_id = request.query_params.get('team')
        if team_id:
            employees = employees.filter(employee_profile__team_id=team_id)
        status_filter = (request.query_params.get('status') or '').strip().lower()
        if status_filter == 'active':
            employees = employees.filter(is_active=True)
        elif status_filter == 'inactive':
            employees = employees.filter(is_active=False)
        search = request.query_params.get('search')
        if search:
            employees = employees.filter(
                models.Q(first_name__icontains=search) |
                models.Q(last_name__icontains=search) |
                models.Q(email__icontains=search)
            )

        serializer = EmployeeListSerializer(employees.select_related('branch', 'employee_profile').order_by('-created_at'), many=True)
        return Response(serializer.data)

    def post(self, request):
        from apps.leads.models import Branch
        serializer = EmployeeCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        company = request.user.company
        if not company:
            return Response({"error": "Admin must be associated with a company to add employees."}, status=status.HTTP_400_BAD_REQUEST)

        with transaction.atomic():
            branch = None
            if data.get('branch_id'):
                branch = Branch.objects.filter(id=data['branch_id'], company=company).first()

            raw_password = (data.get('password') or '').strip() or generate_temporary_password(10)

            user = User.objects.create_user(
                email=data['email'],
                password=raw_password,
                first_name=data['first_name'],
                last_name=data.get('last_name', ''),
                phone=data.get('phone', ''),
                role=data['role'],
                company=company,
                branch=branch,
                is_active=True
            )

            team = None
            if data.get('team_id'):
                team = Team.objects.filter(id=data['team_id'], company=company).first()

            manager = None
            if data.get('manager_id'):
                manager = User.objects.filter(id=data['manager_id'], company=company).first()

            department = None
            if data.get('department_id'):
                department = Department.objects.filter(id=data['department_id'], company=company).first()

            q_approver = None
            if data.get('quotation_approver_id'):
                q_approver = User.objects.filter(id=data['quotation_approver_id'], company=company).first()

            profile = EmployeeProfile.objects.create(
                user=user,
                team=team,
                manager=manager,
                department=department,
                employee_code=data.get('employee_code', ''),
                daily_call_target=data.get('daily_call_target', 0),
                call_target_period=data.get('call_target_period', 'DAILY') or 'DAILY',
                visit_target=data.get('visit_target', 0),
                visit_target_period=data.get('visit_target_period', 'DAILY') or 'DAILY',
                is_geofence_required=data.get('is_geofence_required', True),
                joining_date=data.get('joining_date'),
                shift_start_time=data.get('shift_start_time') or '09:00:00',
                shift_end_time=data.get('shift_end_time') or '18:00:00',
                grace_period_minutes=int(data['grace_period_minutes']) if data.get('grace_period_minutes') not in (None, '') else 15,
                require_checkin_override=data.get('require_checkin_override', 'INHERIT'),
                require_quotation_approval=bool(data.get('require_quotation_approval', False)),
                quotation_approver=q_approver,
                status='ACTIVE'
            )

            # Assign allowed branches (support both allowed_branch_ids and allowed_branches keys)
            raw_allowed_branches = data.get('allowed_branch_ids') or request.data.get('allowed_branches') or []
            if raw_allowed_branches:
                branches = Branch.objects.filter(id__in=raw_allowed_branches, company=company)
                profile.allowed_branches.set(branches)
            elif department and department.allowed_branches.exists():
                profile.allowed_branches.set(department.allowed_branches.all())
            elif branch:
                profile.allowed_branches.add(branch)

            # Assign custom roles
            if data.get('custom_role_ids'):
                roles = CustomRole.objects.filter(id__in=data['custom_role_ids'], company=company)
                user.custom_roles.set(roles)

            # Optional initial salary structure at employee onboarding
            basic_sal = data.get('basic_salary') or 0
            hra_sal = data.get('hra') or 0
            allow_sal = data.get('allowances') or 0
            bank_name = (data.get('bank_name') or '').strip()
            if float(basic_sal) > 0 or float(hra_sal) > 0 or float(allow_sal) > 0 or bank_name:
                from apps.accounts.models import EmployeeSalaryStructure
                EmployeeSalaryStructure.objects.update_or_create(
                    user=user,
                    defaults={
                        'company': company,
                        'currency': (data.get('salary_currency') or company.currency or 'INR').strip().upper(),
                        'basic_salary': basic_sal,
                        'hra': hra_sal,
                        'allowances': allow_sal,
                        'pf_deduction': data.get('pf_deduction') or 0,
                        'esi_deduction': data.get('esi_deduction') or 0,
                        'tax_deduction': data.get('tax_deduction') or 0,
                        'bank_name': bank_name,
                        'account_number': (data.get('account_number') or '').strip(),
                        'ifsc_iban': (data.get('ifsc_iban') or '').strip(),
                    },
                )

        email_sent, email_error = send_credentials_email(
            recipient_email=user.email,
            full_name=user.full_name,
            role=user.role,
            password=raw_password,
            company_name=company.name,
            is_reset=False,
        )

        payload = dict(EmployeeListSerializer(user).data)
        payload['temp_password'] = raw_password
        payload['email_sent'] = email_sent
        payload['email_error'] = email_error or ''
        return Response(payload, status=status.HTTP_201_CREATED)

class EmployeeDetailView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_permission('employees.view')()]
        if self.request.method == 'DELETE':
            return [require_permission('employees.deactivate')()]
        return [require_permission('employees.edit')()]

    def get(self, request, pk):
        company = request.user.company
        user = User.objects.filter(id=pk, company=company).first()
        if not user:
            return Response({"error": "Employee not found."}, status=status.HTTP_404_NOT_FOUND)
        return Response(EmployeeListSerializer(user).data)

    def patch(self, request, pk):
        company = request.user.company
        user = User.objects.filter(id=pk, company=company).first()
        if not user:
            return Response({"error": "Employee not found."}, status=status.HTTP_404_NOT_FOUND)

        if 'is_active' in request.data:
            new_active = bool(request.data['is_active'])
            if not new_active and str(user.id) == str(request.user.id):
                return Response(
                    {"error": "You cannot deactivate your own currently logged-in account."},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            user.is_active = new_active
        if 'branch_id' in request.data:
            bid = request.data['branch_id']
            user.branch = Branch.objects.filter(id=bid, company=company).first() if bid else None
        if 'first_name' in request.data:
            user.first_name = request.data['first_name']
        if 'last_name' in request.data:
            user.last_name = request.data['last_name']
        if 'phone' in request.data:
            user.phone = request.data['phone']
        if 'role' in request.data and request.data['role'] in ['MANAGER', 'EMPLOYEE']:
            user.role = request.data['role']
        if 'password' in request.data and request.data['password']:
            user.set_password(request.data['password'])
        user.save()

        if 'custom_role_ids' in request.data:
            role_ids = request.data.get('custom_role_ids', [])
            user.custom_roles.set(CustomRole.objects.filter(id__in=role_ids, company=company))

        profile, _ = EmployeeProfile.objects.get_or_create(user=user)
        if 'status' in request.data:
            profile.status = request.data['status']
        if 'daily_call_target' in request.data:
            profile.daily_call_target = max(0, int(request.data['daily_call_target'] or 0))
        if 'call_target_period' in request.data and request.data['call_target_period'] in ('DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY'):
            profile.call_target_period = request.data['call_target_period']
        if 'visit_target' in request.data:
            profile.visit_target = max(0, int(request.data['visit_target'] or 0))
        if 'visit_target_period' in request.data and request.data['visit_target_period'] in ('DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY'):
            profile.visit_target_period = request.data['visit_target_period']
        if 'department_id' in request.data:
            dept_id = request.data['department_id']
            profile.department = Department.objects.filter(id=dept_id, company=company).first() if dept_id else None
        if 'allowed_branch_ids' in request.data or 'allowed_branches' in request.data:
            branch_ids = request.data.get('allowed_branch_ids')
            if branch_ids is None:
                branch_ids = request.data.get('allowed_branches', [])
            profile.allowed_branches.set(Branch.objects.filter(id__in=branch_ids or [], company=company))
        if 'is_geofence_required' in request.data:
            profile.is_geofence_required = bool(request.data['is_geofence_required'])
        if 'shift_start_time' in request.data:
            profile.shift_start_time = request.data['shift_start_time']
        if 'shift_end_time' in request.data:
            profile.shift_end_time = request.data['shift_end_time']
        if 'grace_period_minutes' in request.data:
            try:
                profile.grace_period_minutes = max(0, int(request.data['grace_period_minutes']))
            except (TypeError, ValueError):
                pass
        if 'joining_date' in request.data:
            profile.joining_date = request.data['joining_date'] or None
        if 'require_checkin_override' in request.data:
            profile.require_checkin_override = request.data['require_checkin_override'] or 'INHERIT'
        if 'require_quotation_approval' in request.data:
            profile.require_quotation_approval = bool(request.data['require_quotation_approval'])
        if 'quotation_approver_id' in request.data:
            app_id = request.data['quotation_approver_id']
            profile.quotation_approver = User.objects.filter(id=app_id, company=company).first() if app_id else None
        if 'team_id' in request.data:
            team_id = request.data['team_id']
            profile.team = Team.objects.filter(id=team_id, company=company).first() if team_id else None
        profile.save()

        return Response(EmployeeListSerializer(user).data)


class EmployeeResetPasswordView(views.APIView):
    def get_permissions(self):
        return [require_permission('employees.edit')()]

    def post(self, request, pk):
        company = request.user.company
        if request.user.is_super_admin:
            user = User.objects.filter(id=pk, role__in=['MANAGER', 'EMPLOYEE']).first()
        else:
            user = User.objects.filter(id=pk, company=company, role__in=['MANAGER', 'EMPLOYEE']).first()

        if not user:
            return Response({"error": "Employee not found."}, status=status.HTTP_404_NOT_FOUND)

        new_email = (request.data.get('email') or '').strip()
        if new_email and new_email.lower() != user.email.lower():
            if User.objects.filter(email__iexact=new_email).exclude(id=user.id).exists():
                return Response(
                    {"error": f"A user with email '{new_email}' already exists."},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            user.email = new_email

        new_password = (request.data.get('password') or '').strip() or generate_temporary_password(10)
        user.set_password(new_password)
        user.save()

        comp_name = user.company.name if user.company else ''
        email_sent, email_error = send_credentials_email(
            recipient_email=user.email,
            full_name=user.full_name,
            role=user.role,
            password=new_password,
            company_name=comp_name,
            is_reset=True,
        )

        return Response({
            "id": str(user.id),
            "email": user.email,
            "full_name": user.full_name,
            "temp_password": new_password,
            "email_sent": email_sent,
            "email_error": email_error or '',
            "message": (
                f"Password reset and sent to {user.email}."
                if email_sent
                else f"Password reset, but email failed to send to {user.email}."
            ),
        })

class DepartmentListCreateView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_any_permission('departments.manage', 'employees.view', 'attendance.view_team')()]
        return [require_permission('departments.manage')()]

    def get(self, request):
        company = request.user.company
        if not company:
            depts = Department.objects.all() if request.user.is_super_admin else Department.objects.none()
        else:
            depts = Department.objects.filter(company=company)
        return Response(DepartmentSerializer(depts, many=True).data)

    def post(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "Company required"}, status=status.HTTP_400_BAD_REQUEST)

        name = request.data.get('name', '').strip()
        if not name:
            return Response({"error": "Department name is required."}, status=status.HTTP_400_BAD_REQUEST)

        code = request.data.get('code', '').strip().lower().replace(' ', '_') or name.lower().replace(' ', '_')
        attendance_mode = request.data.get('attendance_mode', 'GEOFENCE')
        description = request.data.get('description', '')

        with transaction.atomic():
            dept = Department.objects.create(
                company=company,
                name=name,
                code=code,
                attendance_mode=attendance_mode,
                description=description,
                is_active=True
            )
            branch_ids = request.data.get('allowed_branches', [])
            if branch_ids:
                branches = Branch.objects.filter(id__in=branch_ids, company=company)
                dept.allowed_branches.set(branches)

        return Response(DepartmentSerializer(dept).data, status=status.HTTP_201_CREATED)

class DepartmentDetailView(views.APIView):
    permission_classes = [require_permission('departments.manage')]

    def get(self, request, pk):
        company = request.user.company
        dept = Department.objects.filter(id=pk, company=company).first()
        if not dept:
            return Response({"error": "Department not found."}, status=status.HTTP_404_NOT_FOUND)
        return Response(DepartmentSerializer(dept).data)

    def patch(self, request, pk):
        company = request.user.company
        dept = Department.objects.filter(id=pk, company=company).first()
        if not dept:
            return Response({"error": "Department not found."}, status=status.HTTP_404_NOT_FOUND)

        if 'name' in request.data:
            dept.name = request.data['name'].strip()
        if 'code' in request.data:
            dept.code = request.data['code'].strip().lower().replace(' ', '_')
        if 'description' in request.data:
            dept.description = request.data['description']
        if 'attendance_mode' in request.data:
            dept.attendance_mode = request.data['attendance_mode']
        if 'is_active' in request.data:
            dept.is_active = bool(request.data['is_active'])
        dept.save()

        if 'allowed_branches' in request.data:
            branch_ids = request.data.get('allowed_branches', [])
            branches = Branch.objects.filter(id__in=branch_ids, company=company)
            dept.allowed_branches.set(branches)

        return Response(DepartmentSerializer(dept).data)

    def delete(self, request, pk):
        company = request.user.company
        dept = Department.objects.filter(id=pk, company=company).first()
        if not dept:
            return Response({"error": "Department not found."}, status=status.HTTP_404_NOT_FOUND)
        dept.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)

class CustomRoleListCreateView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_any_permission('roles.manage', 'employees.view')()]
        return [require_permission('roles.manage')()]

    def get(self, request):
        company = request.user.company
        if not company:
            return Response([])

        # Ensure standard default roles exist
        CustomRole.ensure_default_roles(company)

        roles = CustomRole.objects.filter(company=company, is_active=True).order_by('name')
        return Response(CustomRoleSerializer(roles, many=True).data)

    def post(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "Company required"}, status=status.HTTP_400_BAD_REQUEST)

        name = request.data.get('name', '').strip()
        if not name:
            return Response({"error": "Role name is required"}, status=status.HTTP_400_BAD_REQUEST)

        code = request.data.get('code', '').strip() or name.upper().replace(' ', '_')
        description = request.data.get('description', '').strip()
        permissions = request.data.get('permissions', [])

        if request.user.role != 'COMPANY_ADMIN' and not request.user.is_superuser:
            disallowed = [p for p in permissions if not request.user.has_permission(p)]
            if disallowed:
                return Response(
                    {"error": f"You cannot grant permissions you do not hold: {', '.join(disallowed)}"},
                    status=status.HTTP_403_FORBIDDEN
                )

        role = CustomRole.objects.create(
            company=company,
            name=name,
            code=code,
            description=description,
            permissions=permissions,
            is_system_default=False,
            is_active=True
        )

        return Response(CustomRoleSerializer(role).data, status=status.HTTP_201_CREATED)

class CustomRoleDetailView(views.APIView):
    permission_classes = [require_permission('roles.manage')]

    def get(self, request, pk):
        company = request.user.company
        role = CustomRole.objects.filter(id=pk, company=company).first()
        if not role:
            return Response({"error": "Role not found"}, status=status.HTTP_404_NOT_FOUND)
        return Response(CustomRoleSerializer(role).data)

    def patch(self, request, pk):
        company = request.user.company
        role = CustomRole.objects.filter(id=pk, company=company).first()
        if not role:
            return Response({"error": "Role not found"}, status=status.HTTP_404_NOT_FOUND)

        if 'name' in request.data:
            role.name = request.data['name'].strip()
        if 'code' in request.data:
            role.code = request.data['code'].strip()
        if 'description' in request.data:
            role.description = request.data['description'].strip()
        if 'permissions' in request.data:
            new_perms = request.data['permissions']
            if request.user.role != 'COMPANY_ADMIN' and not request.user.is_superuser:
                disallowed = [p for p in new_perms if not request.user.has_permission(p)]
                if disallowed:
                    return Response(
                        {"error": f"You cannot grant permissions you do not hold: {', '.join(disallowed)}"},
                        status=status.HTTP_403_FORBIDDEN
                    )
            role.permissions = new_perms
        if 'is_active' in request.data:
            role.is_active = bool(request.data['is_active'])

        role.save()
        return Response(CustomRoleSerializer(role).data)

    def delete(self, request, pk):
        company = request.user.company
        role = CustomRole.objects.filter(id=pk, company=company).first()
        if not role:
            return Response({"error": "Role not found"}, status=status.HTTP_404_NOT_FOUND)
        if role.is_system_default:
            return Response({"error": "System default roles cannot be deleted."}, status=status.HTTP_400_BAD_REQUEST)

        role.is_active = False
        role.save()
        return Response(status=status.HTTP_204_NO_CONTENT)


def calculate_haversine_distance(lat1, lon1, lat2, lon2):
    R = 6371000.0  # Earth radius in meters
    phi1 = math.radians(float(lat1))
    phi2 = math.radians(float(lat2))
    delta_phi = math.radians(float(lat2) - float(lat1))
    delta_lambda = math.radians(float(lon2) - float(lon1))

    a = math.sin(delta_phi / 2.0)**2 + \
        math.cos(phi1) * math.cos(phi2) * math.sin(delta_lambda / 2.0)**2
    c = 2.0 * math.atan2(math.sqrt(a), math.sqrt(1.0 - a))
    return R * c

def _reverse_geocode_place(lat, lng):
    """Resolve a human-readable place name from GPS coordinates using Nominatim (cached 7 days, 2s timeout)."""
    if lat is None or lng is None:
        return ''
    try:
        lat_f = float(lat)
        lng_f = float(lng)
    except (TypeError, ValueError):
        return ''

    import json
    import urllib.request
    from django.core.cache import cache

    cache_key = f"revgeo_en_{round(lat_f, 4)}_{round(lng_f, 4)}"
    cached = cache.get(cache_key)
    if isinstance(cached, str) and cached:
        return cached

    try:
        url = (
            f"https://nominatim.openstreetmap.org/reverse"
            f"?format=jsonv2&lat={lat_f}&lon={lng_f}&zoom=16&addressdetails=1&accept-language=en"
        )
        req = urllib.request.Request(
            url,
            headers={'User-Agent': 'TotalDeskCRM/1.0', 'Accept-Language': 'en'},
        )
        with urllib.request.urlopen(req, timeout=2.0) as resp:
            payload = json.loads(resp.read().decode('utf-8', errors='ignore'))
        addr = payload.get('address') if isinstance(payload, dict) else None
        place = ''
        if isinstance(addr, dict):
            parts = []
            for key in ('amenity', 'building', 'road', 'neighbourhood', 'suburb', 'city_district', 'town', 'city', 'state', 'country'):
                val = (addr.get(key) or '').strip()
                if val and val not in parts:
                    parts.append(val)
                if len(parts) >= 4:
                    break
            place = ', '.join(parts)
        if not place and isinstance(payload, dict):
            place = str(payload.get('display_name') or '').strip()
        place = place[:250]
        if place:
            cache.set(cache_key, place, 604800)
        return place
    except Exception:
        return ''


def _phone_digits_tail(phone):
    import re
    digits = re.sub(r'\D+', '', str(phone or ''))
    if len(digits) < 7:
        return ''
    return digits[-10:] if len(digits) >= 10 else digits


def _find_field_shop_by_phone(company, client_phone):
    tail = _phone_digits_tail(client_phone)
    if not company or not tail:
        return None
    for candidate in FieldShop.objects.filter(company=company).exclude(client_phone='').only(
        'id', 'shop_name', 'contact_person', 'client_phone', 'address', 'visit_count', 'last_visited_at', 'latitude', 'longitude'
    ):
        if _phone_digits_tail(candidate.client_phone) == tail:
            return candidate
    return None


FIELD_CLIENT_ALLOWED_RADIUS_METERS = 200.0


def _upsert_field_shop(
    company,
    user,
    shop_name,
    client_phone='',
    address='',
    lat=None,
    lng=None,
    contact_person='',
    increment_visit=True,
    shop_id=None,
):
    """Auto-save or update a visited client in the company's FieldShop directory (deduped by id, phone, then name)."""
    clean_name = (shop_name or '').strip()
    clean_contact = (contact_person or '').strip()[:150]
    if not company or not clean_name:
        return None
    now = timezone.now()
    existing = None
    if shop_id:
        existing = FieldShop.objects.filter(company=company, id=shop_id).first()
    if not existing:
        existing = _find_field_shop_by_phone(company, client_phone)
    if not existing:
        existing = FieldShop.objects.filter(company=company, shop_name__iexact=clean_name).first()
    if existing:
        update_fields = ['last_visited_at']
        existing.last_visited_at = now
        if increment_visit:
            existing.visit_count = (existing.visit_count or 0) + 1
            update_fields.append('visit_count')
        if clean_contact and not existing.contact_person:
            existing.contact_person = clean_contact
            update_fields.append('contact_person')
        if client_phone and not existing.client_phone:
            existing.client_phone = client_phone[:32]
            update_fields.append('client_phone')
        if address and not existing.address:
            existing.address = address[:500]
            update_fields.append('address')
        # Preserve original saved GPS coordinates; only populate if not saved yet
        if (existing.latitude is None or existing.longitude is None) and lat is not None and lng is not None:
            existing.latitude = lat
            existing.longitude = lng
            update_fields.extend(['latitude', 'longitude'])
        existing.save(update_fields=update_fields)
        return existing
    return FieldShop.objects.create(
        company=company,
        shop_name=clean_name[:200],
        contact_person=clean_contact,
        client_phone=(client_phone or '')[:32],
        address=(address or '')[:500],
        latitude=lat,
        longitude=lng,
        created_by=user,
        visit_count=1,
        last_visited_at=now,
    )


def _resolve_user_tracking_mode(user):
    """
    Resolve effective attendance tracking mode for a user:
    Returns (tracking_mode, department_name).
    Priority:
      1. Active DutySchedule for today (start_date <= today <= end_date) overrides mode.
      2. Department attendance_mode == 'FIELD_STAFF' or EmployeeProfile.is_geofence_required == False -> 'FIELD_STAFF'.
      3. Department attendance_mode == 'GEOFENCE' -> 'GEOFENCE' (multi-role office staff switch via DutySchedule).
      4. Fallback: non-admin user with 'attendance.field_visit' permission -> 'FIELD_STAFF'.
    """
    profile = getattr(user, 'employee_profile', None)
    department = profile.department if profile else None
    dept_name = department.name if department else ''

    # 1. Active DutySchedule for today takes top priority
    active_schedules = user.get_active_duty_schedules() if hasattr(user, 'get_active_duty_schedules') else []
    if active_schedules:
        return active_schedules[0].duty_mode, dept_name

    # 2. Pure Field Staff department or geofence-exempt profile
    if department and department.attendance_mode == 'FIELD_STAFF':
        return 'FIELD_STAFF', dept_name
    if profile and profile.is_geofence_required is False:
        return 'FIELD_STAFF', dept_name

    # 3. Office (GEOFENCE) department stays GEOFENCE unless scheduled for Field Duty
    if department and department.attendance_mode == 'GEOFENCE':
        return 'GEOFENCE', dept_name

    # 4. Fallback for staff without a department
    if not user.is_company_admin and not user.is_super_admin and user.has_permission('attendance.field_visit'):
        return 'FIELD_STAFF', dept_name
    return 'GEOFENCE', dept_name


class AttendanceCheckInView(views.APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        user = request.user
        if not (user.is_company_admin or user.has_permission('attendance.mark_own') or user.has_permission('attendance.punch')):
            return Response({"error": "Permission denied: requires 'attendance.mark_own' permission."}, status=status.HTTP_403_FORBIDDEN)

        company = user.company
        if not company:
            return Response({"error": "Company not found for user."}, status=status.HTTP_400_BAD_REQUEST)

        now = timezone.now()
        local_now = get_company_local_now(company, now)
        today = local_now.date()
        open_att = AttendanceRecord.objects.filter(
            user=user, date=today, check_in_time__isnull=False, check_out_time__isnull=True
        ).order_by('-check_in_time').first()
        if open_att:
            return Response(
                {"error": "You are already checked in. Please check out first.", "attendance": AttendanceRecordSerializer(open_att).data},
                status=status.HTTP_400_BAD_REQUEST
            )
        has_prior_today = AttendanceRecord.objects.filter(
            user=user, date=today, check_in_time__isnull=False
        ).exists()

        lat = request.data.get('latitude')
        lng = request.data.get('longitude')
        address = (request.data.get('address') or '').strip()
        is_generic_addr = (
            not address
            or address.lower().endswith('perimeter')
            or address.lower().startswith('live gps')
        )
        if is_generic_addr and lat is not None and lng is not None:
            resolved_place = _reverse_geocode_place(lat, lng)
            if resolved_place:
                address = resolved_place
        shop_name = (request.data.get('shop_name') or '').strip()[:200]
        field_shop_id = (request.data.get('field_shop_id') or '').strip()
        contact_person = (request.data.get('contact_person') or '').strip()[:150]
        client_phone = (request.data.get('client_phone') or '').strip()[:32]
        notes = (request.data.get('notes') or '').strip()
        is_mocked = bool(request.data.get('is_mocked', False))
        try:
            gps_accuracy = float(request.data.get('accuracy') or 0.0)
        except (TypeError, ValueError):
            gps_accuracy = 0.0

        if is_mocked:
            return Response(
                {"error": "Mock / spoofed GPS location detected. Please disable fake GPS apps to check in."},
                status=status.HTTP_403_FORBIDDEN,
            )

        profile = getattr(user, 'employee_profile', None)
        department = profile.department if profile else None

        # Tracking mode (respects department mode, profile geofence flag, and field_visit permission)
        tracking_mode, _ = _resolve_user_tracking_mode(user)

        matched_branch = None
        min_distance = None
        is_in_geofence = False
        att_status = 'PRESENT'

        if tracking_mode == 'GEOFENCE':
            # Resolve allowed branches: user overrides -> department branches -> user.branch
            branches = []
            if profile and profile.allowed_branches.exists():
                branches = list(profile.allowed_branches.filter(is_active=True))
            elif department and department.allowed_branches.exists():
                branches = list(department.allowed_branches.filter(is_active=True))
            elif user.branch:
                branches = [user.branch]
            else:
                branches = list(Branch.objects.filter(company=company, is_active=True))

            if lat is not None and lng is not None and branches:
                closest_branch = None
                closest_dist = float('inf')
                for b in branches:
                    if getattr(b, 'geofence_enabled', True) and b.latitude is not None and b.longitude is not None:
                        dist = calculate_haversine_distance(lat, lng, b.latitude, b.longitude)
                        if dist < closest_dist:
                            closest_dist = dist
                            closest_branch = b

                if closest_branch is not None:
                    matched_branch = closest_branch
                    min_distance = round(closest_dist, 1)
                    radius = closest_branch.radius_meters or 100
                    # Compensate for real-world GPS horizontal accuracy drift (only for valid GPS fixes <= 50m)
                    accuracy_buffer = min(max(gps_accuracy, 0.0), 15.0) if 0 < gps_accuracy <= 50.0 else 0.0
                    effective_radius = radius + accuracy_buffer
                    if closest_dist <= effective_radius:
                        is_in_geofence = True
                        att_status = 'PRESENT'
                    else:
                        return Response(
                            {
                                "error": (
                                    f"Check-in blocked: You are {min_distance}m away from {closest_branch.name} "
                                    f"(allowed radius: {radius}m, GPS accuracy: ±{round(gps_accuracy, 1)}m). "
                                    "Move inside the office radius and refresh GPS to check in."
                                ),
                                "distance_meters": min_distance,
                                "allowed_radius": radius,
                                "gps_accuracy": round(gps_accuracy, 1),
                                "branch_name": closest_branch.name,
                            },
                            status=status.HTTP_403_FORBIDDEN,
                        )
                else:
                    # No branch has GPS configured; accept check-in
                    is_in_geofence = True
                    att_status = 'PRESENT'
            else:
                is_in_geofence = True
                att_status = 'PRESENT'
        else:
            # Field Staff mode: validate GPS distance if checking in to an existing saved client with coordinates
            is_in_geofence = True
            att_status = 'PRESENT'
            if shop_name and lat is not None and lng is not None:
                matched_shop = None
                if field_shop_id:
                    matched_shop = FieldShop.objects.filter(company=company, id=field_shop_id).first()
                if not matched_shop:
                    matched_shop = _find_field_shop_by_phone(company, client_phone)
                if not matched_shop:
                    matched_shop = FieldShop.objects.filter(company=company, shop_name__iexact=shop_name).first()
                if matched_shop and matched_shop.latitude is not None and matched_shop.longitude is not None:
                    client_dist = calculate_haversine_distance(
                        lat, lng, matched_shop.latitude, matched_shop.longitude
                    )
                    min_distance = round(client_dist, 1)
                    accuracy_buffer = min(max(gps_accuracy, 0.0), 30.0) if 0 < gps_accuracy <= 100.0 else 0.0
                    effective_radius = FIELD_CLIENT_ALLOWED_RADIUS_METERS + accuracy_buffer
                    if client_dist > effective_radius:
                        dist_label = (
                            f"{round(client_dist / 1000.0, 2)} km"
                            if client_dist >= 1000
                            else f"{int(round(client_dist))}m"
                        )
                        return Response(
                            {
                                "error": (
                                    f"Location mismatch: You are {dist_label} away from saved client "
                                    f"'{matched_shop.shop_name}' (allowed radius: {int(FIELD_CLIENT_ALLOWED_RADIUS_METERS)}m). "
                                    "If this is a new client or different branch, please save it as a new client."
                                ),
                                "error_code": "CLIENT_LOCATION_MISMATCH",
                                "distance_meters": min_distance,
                                "allowed_radius": int(FIELD_CLIENT_ALLOWED_RADIUS_METERS),
                                "shop_name": matched_shop.shop_name,
                            },
                            status=status.HTTP_403_FORBIDDEN,
                        )

        # Lateness evaluation only on the first check-in of the day (in company's local timezone)
        if not has_prior_today and att_status != 'OUT_OF_FENCE' and profile and profile.shift_start_time:
            grace = profile.grace_period_minutes if profile.grace_period_minutes is not None else 15
            current_minute = local_now.hour * 60 + local_now.minute
            shift_minute = profile.shift_start_time.hour * 60 + profile.shift_start_time.minute
            if current_minute > shift_minute + grace:
                att_status = 'LATE'

        att = AttendanceRecord(
            company=company,
            user=user,
            department=department,
            matched_branch=matched_branch,
            date=today,
            tracking_mode=tracking_mode,
        )

        att.check_in_time = now
        att.check_in_lat = lat
        att.check_in_lng = lng
        att.check_in_address = address
        att.check_in_shop_name = shop_name
        att.check_in_client_phone = client_phone
        att.check_in_distance_meters = min_distance
        att.check_in_in_geofence = is_in_geofence
        att.status = att_status
        if notes:
            att.notes = notes
        att.save()

        if shop_name:
            _upsert_field_shop(
                company, user, shop_name, client_phone, address, lat, lng,
                contact_person=contact_person,
                increment_visit=True,
                shop_id=field_shop_id or None,
            )

        return Response(AttendanceRecordSerializer(att).data, status=status.HTTP_200_OK)

class AttendanceCheckOutView(views.APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        user = request.user
        now = timezone.now()
        local_now = get_company_local_now(user.company, now)
        today = local_now.date()
        att = AttendanceRecord.objects.filter(
            user=user, date=today, check_in_time__isnull=False, check_out_time__isnull=True
        ).order_by('-check_in_time').first()
        if not att:
            return Response({"error": "No active check-in session found. Please check in first."}, status=status.HTTP_400_BAD_REQUEST)

        lat = request.data.get('latitude')
        lng = request.data.get('longitude')
        address = (request.data.get('address') or '').strip()
        is_generic_addr = (
            not address
            or address.lower().endswith('perimeter')
            or address.lower().startswith('live gps')
        )
        if is_generic_addr and lat is not None and lng is not None:
            resolved_place = _reverse_geocode_place(lat, lng)
            if resolved_place:
                address = resolved_place
        shop_name = (request.data.get('shop_name') or '').strip()[:200]
        field_shop_id = (request.data.get('field_shop_id') or '').strip()
        contact_person = (request.data.get('contact_person') or '').strip()[:150]
        client_phone = (request.data.get('client_phone') or '').strip()[:32]
        notes = (request.data.get('notes') or '').strip()

        profile = getattr(user, 'employee_profile', None)
        tracking_mode, _ = _resolve_user_tracking_mode(user)
        shift_end = profile.shift_end_time if profile and profile.shift_end_time else None
        if tracking_mode != 'FIELD_STAFF' and shift_end and local_now.time() < shift_end and not notes:
            return Response(
                {"error": "Please provide a reason for checking out before office shift end time."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        att.check_out_time = now
        att.check_out_lat = lat
        att.check_out_lng = lng
        att.check_out_address = address
        att.check_out_shop_name = shop_name
        att.check_out_client_phone = client_phone
        if notes:
            att.notes = f"{att.notes}\nCheck-out note: {notes}".strip()

        # Calculate working hours
        duration_seconds = (now - att.check_in_time).total_seconds()
        att.working_hours = round(max(0.0, duration_seconds / 3600.0), 2)
        att.save()

        # Auto-close any still-open FieldVisit when ending the Attendance shift
        open_visits = FieldVisit.objects.filter(
            attendance=att, user=user, checked_out_at__isnull=True
        )
        for ov in open_visits:
            ov.checked_out_at = now
            ov.check_out_latitude = lat
            ov.check_out_longitude = lng
            ov.check_out_address = address
            if notes and not ov.check_out_remarks:
                ov.check_out_remarks = notes
            ov.save(update_fields=[
                'checked_out_at', 'check_out_latitude', 'check_out_longitude',
                'check_out_address', 'check_out_remarks',
            ])

        if shop_name:
            _upsert_field_shop(
                user.company, user, shop_name, client_phone, address, lat, lng,
                contact_person=contact_person,
                increment_visit=False,
            )

        return Response(AttendanceRecordSerializer(att).data, status=status.HTTP_200_OK)

class FieldVisitListCreateView(views.APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        today = get_company_local_now(user.company).date()
        visits = FieldVisit.objects.filter(user=user, attendance__date=today).order_by('visited_at')
        return Response(FieldVisitSerializer(visits, many=True).data)

    def post(self, request):
        """Field Visit IN: starts a client/site visit during an active Attendance shift."""
        user = request.user
        tracking_mode, _ = _resolve_user_tracking_mode(user)
        if not (user.is_company_admin or user.has_permission('attendance.field_visit') or tracking_mode == 'FIELD_STAFF'):
            return Response({"error": "Permission denied: requires Field Staff access."}, status=status.HTTP_403_FORBIDDEN)

        company = user.company
        today = get_company_local_now(company).date()
        att = AttendanceRecord.objects.filter(
            user=user, date=today, check_in_time__isnull=False, check_out_time__isnull=True
        ).order_by('-check_in_time').first()
        if not att:
            return Response(
                {"error": "Please mark your Attendance Check-In first before starting a Field Visit."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        open_visit = FieldVisit.objects.filter(
            user=user, attendance__date=today, checked_out_at__isnull=True
        ).order_by('-visited_at').first()
        if open_visit:
            return Response(
                {"error": f"You are currently in a visit at '{open_visit.place_name}'. Please Visit Out first."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        place_name = (request.data.get('place_name') or request.data.get('shop_name') or '').strip()[:255]
        if not place_name:
            return Response({"error": "Client / site / shop name is required."}, status=status.HTTP_400_BAD_REQUEST)

        field_shop_id = (request.data.get('field_shop_id') or '').strip()
        contact_person = (request.data.get('contact_person') or '').strip()[:150]
        client_phone = (request.data.get('client_phone') or '').strip()[:32]
        lat = request.data.get('latitude')
        lng = request.data.get('longitude')
        is_mocked = bool(request.data.get('is_mocked', False))
        try:
            gps_accuracy = float(request.data.get('accuracy') or 0.0)
        except (TypeError, ValueError):
            gps_accuracy = 0.0

        if is_mocked:
            return Response(
                {"error": "Mock / spoofed GPS detected. Please disable fake GPS apps."},
                status=status.HTTP_403_FORBIDDEN,
            )

        # Enforce 200m saved-client GPS match check when visiting an existing saved client
        if lat is not None and lng is not None:
            matched_shop = None
            if field_shop_id:
                matched_shop = FieldShop.objects.filter(company=company, id=field_shop_id).first()
            if not matched_shop:
                matched_shop = _find_field_shop_by_phone(company, client_phone)
            if not matched_shop:
                matched_shop = FieldShop.objects.filter(company=company, shop_name__iexact=place_name).first()
            if matched_shop and matched_shop.latitude is not None and matched_shop.longitude is not None:
                client_dist = calculate_haversine_distance(lat, lng, matched_shop.latitude, matched_shop.longitude)
                accuracy_buffer = min(max(gps_accuracy, 0.0), 30.0) if 0 < gps_accuracy <= 100.0 else 0.0
                effective_radius = FIELD_CLIENT_ALLOWED_RADIUS_METERS + accuracy_buffer
                if client_dist > effective_radius:
                    dist_label = (
                        f"{round(client_dist / 1000.0, 2)} km"
                        if client_dist >= 1000
                        else f"{int(round(client_dist))}m"
                    )
                    return Response(
                        {
                            "error": (
                                f"Location mismatch: You are {dist_label} away from saved client "
                                f"'{matched_shop.shop_name}' (allowed radius: {int(FIELD_CLIENT_ALLOWED_RADIUS_METERS)}m). "
                                "If this is a new client or different branch, please save it as a new client."
                            ),
                            "error_code": "CLIENT_LOCATION_MISMATCH",
                        },
                        status=status.HTTP_403_FORBIDDEN,
                    )

        address = (request.data.get('address') or '').strip()
        if lat is not None and lng is not None:
            resolved_place = _reverse_geocode_place(lat, lng)
            if resolved_place:
                address = resolved_place
            elif not address:
                address = f"Live GPS: {lat}, {lng}"
        remarks = (request.data.get('remarks') or request.data.get('notes') or '').strip()

        visit = FieldVisit.objects.create(
            company=company,
            attendance=att,
            user=user,
            place_name=place_name,
            contact_person=contact_person,
            client_phone=client_phone,
            latitude=lat,
            longitude=lng,
            address=address[:255],
            visited_at=timezone.now(),
            remarks=remarks,
        )

        _upsert_field_shop(
            company, user, place_name, client_phone, address, lat, lng,
            contact_person=contact_person,
            increment_visit=True,
            shop_id=field_shop_id or None,
        )

        return Response(FieldVisitSerializer(visit).data, status=status.HTTP_201_CREATED)


class ReverseGeocodeView(views.APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        lat = request.query_params.get('lat')
        lng = request.query_params.get('lng')
        if lat is None or lng is None:
            return Response({"address": ""})
        resolved = _reverse_geocode_place(lat, lng) or ''
        return Response({"address": resolved})


class FieldVisitCheckOutView(views.APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        """Field Visit OUT: closes the employee's active client/site visit."""
        user = request.user
        today = get_company_local_now(user.company).date()
        visit = FieldVisit.objects.filter(
            user=user, attendance__date=today, checked_out_at__isnull=True
        ).order_by('-visited_at').first()
        if not visit:
            return Response(
                {"error": "No active Field Visit found. Please Visit In first."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        lat = request.data.get('latitude')
        lng = request.data.get('longitude')
        address = (request.data.get('address') or '').strip()
        if lat is not None and lng is not None:
            resolved_place = _reverse_geocode_place(lat, lng)
            if resolved_place:
                address = resolved_place
            elif not address:
                address = f"Live GPS: {lat}, {lng}"
        remarks = (request.data.get('remarks') or request.data.get('notes') or '').strip()

        visit.checked_out_at = timezone.now()
        visit.check_out_latitude = lat
        visit.check_out_longitude = lng
        visit.check_out_address = address[:255]
        visit.check_out_remarks = remarks
        visit.save(update_fields=[
            'checked_out_at', 'check_out_latitude', 'check_out_longitude',
            'check_out_address', 'check_out_remarks',
        ])

        return Response(FieldVisitSerializer(visit).data, status=status.HTTP_200_OK)


class FieldShopListView(views.APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response([])

        can_view_all = (
            getattr(user, 'is_super_admin', False)
            or getattr(user, 'is_company_admin', False)
            or getattr(user, 'role', '') == 'MANAGER'
            or user.has_permission('attendance.view_team_board')
        )
        # Check-in/out search dropdown passes ?scope=all so employees can search & auto-fill shared company clients
        scope = (request.query_params.get('scope') or '').strip().lower()
        employee_id_param = (request.query_params.get('employee_id') or '').strip()

        # Determine which user_id to scope visit history / visible clients to
        scoped_user_id = None
        if scope == 'all':
            scoped_user_id = None
        elif not can_view_all:
            scoped_user_id = user.id
        elif employee_id_param and employee_id_param.upper() != 'ALL':
            scoped_user_id = employee_id_param

        qs = FieldShop.objects.filter(company=company).select_related('created_by')
        search = (request.query_params.get('search') or '').strip()
        if search:
            qs = qs.filter(
                models.Q(shop_name__icontains=search) |
                models.Q(contact_person__icontains=search) |
                models.Q(client_phone__icontains=search) |
                models.Q(address__icontains=search) |
                models.Q(notes__icontains=search)
            )
        crm_status = (request.query_params.get('status') or '').strip().upper()
        if crm_status == 'CUSTOMER':
            qs = qs.filter(converted_customer__isnull=False)
        elif crm_status == 'LEAD':
            qs = qs.filter(converted_lead__isnull=False, converted_customer__isnull=True)
        elif crm_status == 'VISITED':
            qs = qs.filter(converted_lead__isnull=True, converted_customer__isnull=True)

        # Optional date range filtering (start_date / end_date in YYYY-MM-DD)
        start_date_param = (request.query_params.get('start_date') or '').strip()
        end_date_param = (request.query_params.get('end_date') or '').strip()
        start_date_obj = None
        end_date_obj = None
        if start_date_param:
            try:
                start_date_obj = datetime.strptime(start_date_param, '%Y-%m-%d').date()
            except ValueError:
                pass
        if end_date_param:
            try:
                end_date_obj = datetime.strptime(end_date_param, '%Y-%m-%d').date()
            except ValueError:
                pass
        has_date_filter = (start_date_obj is not None) or (end_date_obj is not None)

        # Fetch attendance records once for visit history & per-employee / date scoping
        att_qs = (
            AttendanceRecord.objects.filter(company=company)
            .exclude(check_in_shop_name='', check_out_shop_name='')
            .select_related('user')
            .order_by('-date', '-check_in_time')
        )
        if scoped_user_id is not None:
            att_qs = att_qs.filter(user_id=scoped_user_id)
        if start_date_obj is not None:
            att_qs = att_qs.filter(date__gte=start_date_obj)
        if end_date_obj is not None:
            att_qs = att_qs.filter(date__lte=end_date_obj)

        att_records = list(att_qs[:600])
        visited_shop_keys_for_scope = set()
        visit_history_map = {}
        for rec in att_records:
            in_key = (rec.check_in_shop_name or '').strip().lower()
            out_key = (rec.check_out_shop_name or '').strip().lower()
            matched_keys = {k for k in (in_key, out_key) if k}
            if not matched_keys:
                continue
            visited_shop_keys_for_scope.update(matched_keys)
            entry = {
                'id': str(rec.id),
                'employee_id': str(rec.user_id),
                'employee_name': rec.user.full_name or rec.user.email,
                'date': str(rec.date),
                'check_in_time': rec.check_in_time.isoformat() if rec.check_in_time else None,
                'check_out_time': rec.check_out_time.isoformat() if rec.check_out_time else None,
                'working_hours': float(rec.working_hours or 0),
                'status': 'ACTIVE' if (rec.check_in_time and not rec.check_out_time) else rec.status,
                'notes': rec.notes or '',
                'address': rec.check_in_address or rec.check_out_address or '',
            }
            for k in matched_keys:
                visit_history_map.setdefault(k, []).append(entry)

        # Also include dedicated FieldVisit (Visit In / Visit Out) logs
        fv_qs = (
            FieldVisit.objects.filter(company=company)
            .select_related('user', 'attendance')
            .order_by('-visited_at')
        )
        if scoped_user_id is not None:
            fv_qs = fv_qs.filter(user_id=scoped_user_id)
        if start_date_obj is not None:
            fv_qs = fv_qs.filter(visited_at__date__gte=start_date_obj)
        if end_date_obj is not None:
            fv_qs = fv_qs.filter(visited_at__date__lte=end_date_obj)

        for fv in fv_qs[:600]:
            k = (fv.place_name or '').strip().lower()
            if not k:
                continue
            visited_shop_keys_for_scope.add(k)
            dur_hrs = 0.0
            if fv.visited_at and fv.checked_out_at:
                dur_hrs = round(max(0.0, (fv.checked_out_at - fv.visited_at).total_seconds() / 3600.0), 2)
            combined_notes = fv.remarks or ''
            if fv.check_out_remarks:
                combined_notes = f"{combined_notes}\nVisit-out: {fv.check_out_remarks}".strip()
            visit_history_map.setdefault(k, []).append({
                'id': str(fv.id),
                'employee_id': str(fv.user_id),
                'employee_name': fv.user.full_name or fv.user.email,
                'date': str(timezone.localtime(fv.visited_at).date() if fv.visited_at else fv.attendance.date),
                'check_in_time': fv.visited_at.isoformat() if fv.visited_at else None,
                'check_out_time': fv.checked_out_at.isoformat() if fv.checked_out_at else None,
                'working_hours': dur_hrs,
                'status': 'ACTIVE' if not fv.checked_out_at else 'COMPLETED',
                'notes': combined_notes,
                'address': fv.address or fv.check_out_address or '',
            })

        limit = 50 if search else 200
        shops = list(qs.order_by('-last_visited_at', 'shop_name')[:limit])

        def _in_date_range(dt_val):
            if not dt_val:
                return False
            d = timezone.localtime(dt_val).date() if timezone.is_aware(dt_val) else dt_val.date()
            if start_date_obj is not None and d < start_date_obj:
                return False
            if end_date_obj is not None and d > end_date_obj:
                return False
            return True

        # Apply Option A per-employee filtering and/or date range filtering
        if scoped_user_id is not None or has_date_filter:
            scoped_uid_str = str(scoped_user_id) if scoped_user_id is not None else None
            filtered_shops = []
            for s in shops:
                s_key = (s.shop_name or '').strip().lower()
                hist = visit_history_map.get(s_key, [])
                if scoped_uid_str is not None:
                    matches_emp = (str(s.created_by_id or '') == scoped_uid_str) or (s_key in visited_shop_keys_for_scope)
                    if not matches_emp:
                        continue
                if has_date_filter:
                    # Include if visited in range, or manually added in range without check-in logs
                    if not hist and not _in_date_range(s.last_visited_at or s.created_at):
                        continue
                if hist:
                    s.visit_count = len(hist)
                filtered_shops.append(s)
            shops = filtered_shops
        else:
            # Sync visit_count with actual visit sessions so repeat visits are never double-counted
            for s in shops:
                s_key = (s.shop_name or '').strip().lower()
                hist = visit_history_map.get(s_key, [])
                if hist:
                    s.visit_count = len(hist)

        return Response(
            FieldShopSerializer(
                shops,
                many=True,
                context={'visit_history_map': visit_history_map},
            ).data
        )

    def post(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "No company associated with user."}, status=status.HTTP_400_BAD_REQUEST)
        shop_name = (request.data.get('shop_name') or '').strip()[:200]
        if not shop_name:
            return Response({"error": "Client / location name is required."}, status=status.HTTP_400_BAD_REQUEST)
        contact_person = (request.data.get('contact_person') or '').strip()[:150]
        client_phone = (request.data.get('client_phone') or '').strip()[:32]
        address = (request.data.get('address') or '').strip()[:500]
        notes = (request.data.get('notes') or '').strip()
        dup = _find_field_shop_by_phone(company, client_phone)
        if dup:
            return Response(
                {
                    "error": f"A client with this phone number already exists: '{dup.shop_name}'.",
                    "existing_shop": FieldShopSerializer(dup).data,
                },
                status=status.HTTP_400_BAD_REQUEST,
            )
        shop = FieldShop.objects.create(
            company=company,
            shop_name=shop_name,
            contact_person=contact_person,
            client_phone=client_phone,
            address=address,
            notes=notes,
            created_by=request.user,
            visit_count=1,
            last_visited_at=timezone.now(),
        )
        return Response(FieldShopSerializer(shop).data, status=status.HTTP_201_CREATED)


class FieldShopDetailView(views.APIView):
    permission_classes = [IsAuthenticated]

    def _get_shop(self, request, pk):
        company = request.user.company
        if not company:
            return None
        return FieldShop.objects.filter(id=pk, company=company).select_related('created_by').first()

    def patch(self, request, pk):
        shop = self._get_shop(request, pk)
        if not shop:
            return Response({"error": "Client visit record not found."}, status=status.HTTP_404_NOT_FOUND)
        if 'shop_name' in request.data:
            name = (request.data.get('shop_name') or '').strip()[:200]
            if not name:
                return Response({"error": "Client / location name cannot be empty."}, status=status.HTTP_400_BAD_REQUEST)
            shop.shop_name = name
        if 'contact_person' in request.data:
            shop.contact_person = (request.data.get('contact_person') or '').strip()[:150]
        if 'client_phone' in request.data:
            shop.client_phone = (request.data.get('client_phone') or '').strip()[:32]
        if 'address' in request.data:
            shop.address = (request.data.get('address') or '').strip()[:500]
        if 'notes' in request.data:
            shop.notes = (request.data.get('notes') or '').strip()
        shop.save()
        return Response(FieldShopSerializer(shop).data, status=status.HTTP_200_OK)

    def delete(self, request, pk):
        user = request.user
        shop = self._get_shop(request, pk)
        if not shop:
            return Response({"error": "Client visit record not found."}, status=status.HTTP_404_NOT_FOUND)

        is_admin_or_mgr = (
            getattr(user, 'is_super_admin', False)
            or getattr(user, 'is_company_admin', False)
            or getattr(user, 'role', '') == 'MANAGER'
            or user.has_permission('attendance.view_team_board')
        )
        if not is_admin_or_mgr:
            if shop.created_by_id != user.id:
                return Response(
                    {"error": "Only admins or the employee who created this client record can delete it."},
                    status=status.HTTP_403_FORBIDDEN,
                )
            other_visited = AttendanceRecord.objects.filter(
                company=user.company
            ).exclude(user=user).filter(
                models.Q(check_in_shop_name__iexact=shop.shop_name) |
                models.Q(check_out_shop_name__iexact=shop.shop_name)
            ).exists()
            if other_visited:
                return Response(
                    {"error": "Other employees have also visited this client. Only an Admin can delete it."},
                    status=status.HTTP_403_FORBIDDEN,
                )

        shop.delete()
        return Response({"status": "deleted"}, status=status.HTTP_200_OK)


class FieldShopConvertView(views.APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, pk):
        import re
        from apps.leads.models import Lead, Customer, Branch

        company = request.user.company
        if not company:
            return Response({"error": "No company associated with user."}, status=status.HTTP_400_BAD_REQUEST)
        shop = FieldShop.objects.filter(id=pk, company=company).select_related('created_by').first()
        if not shop:
            return Response({"error": "Shop not found."}, status=status.HTTP_404_NOT_FOUND)

        target = (request.data.get('target') or '').strip().lower()
        if target not in ('lead', 'customer'):
            return Response({"error": "target must be 'lead' or 'customer'."}, status=status.HTTP_400_BAD_REQUEST)

        # Allow inline edits during conversion and persist them back to the shop
        shop_name = (request.data.get('shop_name') or shop.shop_name or '').strip()[:200]
        contact_person = (request.data.get('contact_person') if 'contact_person' in request.data else shop.contact_person) or ''
        contact_person = contact_person.strip()[:150]
        client_phone = (request.data.get('client_phone') if 'client_phone' in request.data else shop.client_phone) or ''
        client_phone = client_phone.strip()[:32]
        address = (request.data.get('address') if 'address' in request.data else shop.address) or ''
        address = address.strip()[:500]
        email = (request.data.get('email') or '').strip()
        notes = (request.data.get('notes') if 'notes' in request.data else shop.notes) or ''
        notes = notes.strip()
        branch_id = request.data.get('branch_id')
        branch = None
        if branch_id:
            branch = Branch.objects.filter(id=branch_id, company=company).first()
        if not branch:
            branch = getattr(request.user, 'branch', None)

        if not shop_name:
            return Response({"error": "Client / location name is required."}, status=status.HTTP_400_BAD_REQUEST)
        if not client_phone:
            return Response({"error": "Client phone number is required to convert."}, status=status.HTTP_400_BAD_REQUEST)

        digits = re.sub(r'\D+', '', client_phone)
        norm_phone = f"+{digits}" if digits else client_phone

        shop.shop_name = shop_name
        shop.contact_person = contact_person
        shop.client_phone = client_phone
        shop.address = address
        shop.notes = notes

        display_person = contact_person or shop_name

        if target == 'lead':
            if shop.converted_lead_id:
                return Response(
                    {"error": "This client has already been converted to a Lead.", "shop": FieldShopSerializer(shop).data},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            existing_lead = Lead.objects.filter(company=company, normalized_phone=norm_phone).first()
            if existing_lead:
                lead = existing_lead
            else:
                lead = Lead.objects.create(
                    company=company,
                    branch=branch,
                    first_name=display_person[:128],
                    business_name=shop_name[:255],
                    raw_phone=client_phone,
                    normalized_phone=norm_phone,
                    email=email,
                    source='FIELD_VISIT',
                    status='UNASSIGNED',
                    assigned_to=None,
                    assigned_at=None,
                    is_assigned_ever=False,
                    custom_fields={
                        'visited_by': request.user.full_name or request.user.email,
                        **({'address': address} if address else {}),
                        **({'field_visit_notes': notes} if notes else {}),
                    },
                )
                # Notify Company Admins & Managers so they can assign the new Field Visit Lead
                try:
                    from apps.notifications.models import Notification
                    admins = User.objects.filter(
                        company=company, role__in=['COMPANY_ADMIN', 'MANAGER'], is_active=True
                    ).exclude(id=request.user.id)
                    visitor_name = request.user.full_name or request.user.email
                    for adm in admins:
                        Notification.objects.create(
                            company=company,
                            user=adm,
                            title=f"New Field Visit Lead: {shop_name[:120]}",
                            message=(
                                f"{visitor_name} converted visited client '{shop_name}' ({client_phone}) "
                                "to a Lead. Please assign it to a caller from Company Leads."
                            ),
                            notification_type='SYSTEM',
                            entity_type='lead',
                            entity_id=str(lead.id),
                        )
                except Exception:
                    pass
            shop.converted_lead = lead
            shop.save()
            return Response(
                {
                    "status": "converted_to_lead",
                    "lead_id": str(lead.id),
                    "shop": FieldShopSerializer(shop).data,
                },
                status=status.HTTP_200_OK,
            )

        # target == 'customer'
        if shop.converted_customer_id:
            return Response(
                {"error": "This shop has already been converted to a Customer.", "shop": FieldShopSerializer(shop).data},
                status=status.HTTP_400_BAD_REQUEST,
            )
        existing_customer = Customer.objects.filter(company=company, normalized_phone=norm_phone).first()
        if existing_customer:
            customer = existing_customer
        else:
            customer = Customer.objects.create(
                company=company,
                source_lead=shop.converted_lead if (shop.converted_lead_id and not hasattr(shop.converted_lead, 'customer_profile')) else None,
                branch=branch,
                account_manager=request.user,
                name=shop_name[:255],
                business_name=shop_name[:255],
                phone=client_phone,
                normalized_phone=norm_phone,
                email=email,
                address=address,
                notes=notes or 'Converted from Field Visit',
            )
        if shop.converted_lead_id and shop.converted_lead.status != 'COMPLETED':
            shop.converted_lead.status = 'COMPLETED'
            shop.converted_lead.save(update_fields=['status'])
        shop.converted_customer = customer
        shop.save()
        return Response(
            {
                "status": "converted_to_customer",
                "customer_id": str(customer.id),
                "shop": FieldShopSerializer(shop).data,
            },
            status=status.HTTP_200_OK,
        )

class AttendanceTodayView(views.APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        today = get_company_local_now(user.company).date()
        records_today = list(AttendanceRecord.objects.filter(user=user, date=today).order_by('-check_in_time'))
        att = records_today[0] if records_today else None
        profile = getattr(user, 'employee_profile', None)
        shift_end_str = profile.shift_end_time.strftime('%H:%M:%S') if profile and profile.shift_end_time else '18:00:00'
        total_hours_today = round(sum(float(r.working_hours or 0) for r in records_today), 2)

        tracking_mode, dept_name = _resolve_user_tracking_mode(user)

        if not att:
            return Response({
                "checked_in": False,
                "checked_out": False,
                "tracking_mode": tracking_mode,
                "department_name": dept_name,
                "shift_end_time": shift_end_str,
                "sessions_today_count": 0,
                "total_hours_today": 0.0,
                "attendance": None,
            })
        return Response({
            "checked_in": att.check_in_time is not None,
            "checked_out": att.check_out_time is not None,
            "tracking_mode": att.tracking_mode or tracking_mode,
            "department_name": att.department.name if att.department else dept_name,
            "shift_end_time": shift_end_str,
            "sessions_today_count": len(records_today),
            "total_hours_today": total_hours_today,
            "attendance": AttendanceRecordSerializer(att).data,
        })

class AttendanceAdminRecordsView(views.APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        if not (user.is_company_admin or user.has_permission('attendance.view_team') or user.has_permission('attendance.view_team_board')):
            return Response({"error": "Permission denied: requires 'attendance.view_team' permission."}, status=status.HTTP_403_FORBIDDEN)

        company = request.user.company
        if not company:
            return Response({"error": "Company required"}, status=status.HTTP_400_BAD_REQUEST)

        date_from = request.query_params.get('date_from')
        date_to = request.query_params.get('date_to')
        date_str = request.query_params.get('date')
        if date_from or date_to:
            records = AttendanceRecord.objects.filter(company=company).select_related('user', 'department', 'matched_branch')
            if date_from:
                records = records.filter(date__gte=date_from)
            if date_to:
                records = records.filter(date__lte=date_to)
            target_date = timezone.now().date()
        else:
            if date_str:
                try:
                    target_date = timezone.datetime.strptime(date_str, '%Y-%m-%d').date()
                except ValueError:
                    target_date = get_company_local_now(company).date()
            else:
                target_date = get_company_local_now(company).date()
            records = AttendanceRecord.objects.filter(company=company, date=target_date).select_related('user', 'department', 'matched_branch')

        branch_id = request.query_params.get('branch_id')
        if branch_id and branch_id != 'ALL':
            records = records.filter(matched_branch_id=branch_id)

        department_id = request.query_params.get('department_id')
        if department_id and department_id != 'ALL':
            records = records.filter(department_id=department_id)

        status_filter = request.query_params.get('status')
        if status_filter:
            records = records.filter(status=status_filter)

        user_id = request.query_params.get('user_id')
        if user_id:
            records = records.filter(user_id=user_id)

        employee_count = User.objects.filter(company=company, role__in=['MANAGER', 'EMPLOYEE'], is_active=True).count()
        admin_punched_in_count = records.filter(
            user__role='COMPANY_ADMIN',
            check_in_time__isnull=False,
        ).values('user_id').distinct().count()
        total_employees = employee_count + admin_punched_in_count
        present_count = records.filter(status__in=['PRESENT', 'LATE']).values('user_id').distinct().count()
        late_count = records.filter(status='LATE').values('user_id').distinct().count()
        out_of_fence_count = records.filter(status='OUT_OF_FENCE').values('user_id').distinct().count()
        checked_in_count = records.filter(check_in_time__isnull=False).values('user_id').distinct().count()
        staff_checked_in_count = records.filter(
            user__role__in=['MANAGER', 'EMPLOYEE'],
            check_in_time__isnull=False,
        ).values('user_id').distinct().count()
        absent_count = max(0, employee_count - staff_checked_in_count)

        serialized_records = list(AttendanceRecordSerializer(records, many=True).data)

        # For single-day Live Team Attendance, also include active employees who haven't checked in yet
        if not (date_from or date_to) and not user_id and (not status_filter or status_filter == 'ABSENT'):
            all_day_user_ids = set(
                AttendanceRecord.objects.filter(company=company, date=target_date).values_list('user_id', flat=True)
            )
            staff_qs = User.objects.filter(
                company=company,
                role__in=['MANAGER', 'EMPLOYEE'],
                is_active=True,
            ).exclude(id__in=all_day_user_ids).select_related('branch', 'employee_profile__department')

            if branch_id and branch_id != 'ALL':
                staff_qs = staff_qs.filter(branch_id=branch_id)
            if department_id and department_id != 'ALL':
                staff_qs = staff_qs.filter(employee_profile__department_id=department_id)

            for emp in staff_qs:
                prof = getattr(emp, 'employee_profile', None)
                dept = prof.department if prof else None
                resolved_mode, resolved_dept_name = _resolve_user_tracking_mode(emp)
                serialized_records.append({
                    'id': f'absent-{emp.id}',
                    'user': str(emp.id),
                    'user_name': emp.full_name,
                    'user_email': emp.email,
                    'user_phone': emp.phone or '',
                    'department': str(dept.id) if dept else None,
                    'department_name': resolved_dept_name or (dept.name if dept else ''),
                    'matched_branch': str(emp.branch_id) if emp.branch_id else None,
                    'matched_branch_name': emp.branch.name if emp.branch else '',
                    'date': str(target_date),
                    'tracking_mode': resolved_mode,
                    'check_in_time': None,
                    'check_out_time': None,
                    'working_hours': 0.0,
                    'status': 'ABSENT',
                    'notes': '',
                    'field_visits': [],
                    'created_at': None,
                })

        return Response({
            'date': str(target_date),
            'summary': {
                'total_employees': total_employees,
                'present_count': present_count,
                'late_count': late_count,
                'out_of_fence_count': out_of_fence_count,
                'absent_count': absent_count,
                'checked_in_count': checked_in_count,
            },
            'records': serialized_records
        })

class TeamListCreateView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'GET':
            return [require_any_permission('departments.manage', 'employees.view')()]
        return [require_permission('departments.manage')()]

    def get(self, request):
        company = request.user.company
        if not company:
            teams = Team.objects.all() if request.user.is_super_admin else Team.objects.none()
        else:
            teams = Team.objects.filter(company=company)
        return Response(TeamSerializer(teams, many=True).data)

    def post(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "Company required"}, status=status.HTTP_400_BAD_REQUEST)

        serializer = TeamSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        team = serializer.save(company=company)
        return Response(TeamSerializer(team).data, status=status.HTTP_201_CREATED)

class TeamDetailView(generics.RetrieveUpdateDestroyAPIView):
    serializer_class = TeamSerializer
    permission_classes = [require_permission('departments.manage')]

    def get_queryset(self):
        if self.request.user.is_super_admin:
            return Team.objects.all()
        return Team.objects.filter(company=self.request.user.company)

class ChangePasswordView(views.APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        serializer = ChangePasswordSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = request.user
        if not user.check_password(serializer.validated_data['old_password']):
            return Response({
                "detail": "Current or temporary password is incorrect.",
                "error": "Current or temporary password is incorrect.",
                "old_password": ["Wrong password."]
            }, status=status.HTTP_400_BAD_REQUEST)
        user.set_password(serializer.validated_data['new_password'])
        user.save()
        return Response({"message": "Password changed successfully."})


class PermissionCatalogView(views.APIView):
    """
    Returns the grouped permission catalog filtered by the company's enabled plan modules.
    """
    permission_classes = [IsAuthenticated]

    def get(self, request):
        company = request.user.company
        groups = []
        for grp in PERMISSION_GROUPS:
            if company and not request.user.is_super_admin:
                if not company.has_menu_permission(grp['menu_key']):
                    continue
            groups.append(grp)
        return Response({'groups': groups})


class SectionDelegationListCreateView(views.APIView):
    """
    GET: Lists company delegations (or own received delegations).
    POST: Grants a time-bound section delegation ("Acting In-Charge") to an employee.
    """
    permission_classes = [IsAuthenticated]

    def get(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "Company required"}, status=status.HTTP_400_BAD_REQUEST)

        qs = SectionDelegation.objects.filter(company=company).select_related('delegator', 'delegatee', 'revoked_by')
        if not request.user.has_permission('delegation.manage'):
            qs = qs.filter(models.Q(delegator=request.user) | models.Q(delegatee=request.user))

        status_filter = request.query_params.get('status')
        today = get_company_local_now(company).date()
        if status_filter == 'ACTIVE':
            qs = qs.filter(is_active=True, start_date__lte=today, end_date__gte=today)
        elif status_filter == 'UPCOMING':
            qs = qs.filter(is_active=True, start_date__gt=today)
        elif status_filter == 'EXPIRED':
            qs = qs.filter(models.Q(is_active=False) | models.Q(end_date__lt=today))

        return Response(SectionDelegationSerializer(qs, many=True).data)

    def post(self, request):
        if not request.user.has_permission('delegation.manage'):
            return Response({"error": "Permission denied: requires 'delegation.manage'."}, status=status.HTTP_403_FORBIDDEN)

        company = request.user.company
        if not company:
            return Response({"error": "Company required"}, status=status.HTTP_400_BAD_REQUEST)

        serializer = SectionDelegationSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        delegatee = serializer.validated_data['delegatee']
        if delegatee.company_id != company.id or not delegatee.is_active:
            return Response({"error": "Delegatee must be an active employee of your company."}, status=status.HTTP_400_BAD_REQUEST)
        if delegatee.id == request.user.id:
            return Response({"error": "You cannot delegate sections to yourself."}, status=status.HTTP_400_BAD_REQUEST)

        # Prevent privilege escalation: validate requested permissions
        requested_perms = serializer.validated_data.get('permissions') or []
        requested_sections = serializer.validated_data.get('sections') or []

        # If sections are specified without explicit permissions, expand all permissions in those sections
        if requested_sections and not requested_perms:
            for grp in PERMISSION_GROUPS:
                if grp['key'] in requested_sections:
                    for p in grp['permissions']:
                        if request.user.has_permission(p['key']):
                            requested_perms.append(p['key'])

        invalid_perms = [p for p in requested_perms if p not in ALL_PERMISSION_KEYS and not p.endswith('.*')]
        if invalid_perms:
            return Response({"error": f"Unknown permission keys: {invalid_perms}"}, status=status.HTTP_400_BAD_REQUEST)

        unauthorized_perms = [
            p for p in requested_perms
            if not p.endswith('.*') and not request.user.has_permission(p)
        ]
        if unauthorized_perms:
            return Response(
                {"error": f"You cannot delegate permissions you do not hold: {unauthorized_perms}"},
                status=status.HTTP_403_FORBIDDEN
            )

        with transaction.atomic():
            delegation = serializer.save(
                company=company,
                delegator=request.user,
                permissions=list(dict.fromkeys(requested_perms)),
                sections=list(dict.fromkeys(requested_sections)),
            )
            _log_permission_audit(
                request,
                action='DELEGATION_CREATED',
                target_model='SectionDelegation',
                target_id=delegation.id,
                details={
                    'delegatee_id': str(delegatee.id),
                    'delegatee_name': delegatee.full_name,
                    'sections': delegation.sections,
                    'permissions_count': len(delegation.permissions),
                    'start_date': str(delegation.start_date),
                    'end_date': str(delegation.end_date),
                },
            )

        return Response(SectionDelegationSerializer(delegation).data, status=status.HTTP_201_CREATED)


class SectionDelegationRevokeView(views.APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, pk):
        company = request.user.company
        delegation = SectionDelegation.objects.filter(id=pk, company=company).first()
        if not delegation:
            return Response({"error": "Delegation not found."}, status=status.HTTP_404_NOT_FOUND)

        if delegation.delegator_id != request.user.id and not request.user.has_permission('delegation.manage'):
            return Response({"error": "Permission denied."}, status=status.HTTP_403_FORBIDDEN)

        if not delegation.is_active:
            return Response({"message": "Delegation is already inactive."})

        with transaction.atomic():
            delegation.is_active = False
            delegation.revoked_at = timezone.now()
            delegation.revoked_by = request.user
            delegation.save(update_fields=['is_active', 'revoked_at', 'revoked_by', 'updated_at'])
            _log_permission_audit(
                request,
                action='DELEGATION_REVOKED',
                target_model='SectionDelegation',
                target_id=delegation.id,
                details={
                    'delegatee_name': delegation.delegatee.full_name,
                    'sections': delegation.sections,
                },
            )

        return Response(SectionDelegationSerializer(delegation).data)


class PermissionAuditLogListView(views.APIView):
    permission_classes = [require_any_permission('roles.manage', 'delegation.manage')]

    def get(self, request):
        company = request.user.company
        if not company:
            return Response({"error": "Company required"}, status=status.HTTP_400_BAD_REQUEST)
        logs = PermissionAuditLog.objects.filter(company=company).select_related('actor', 'on_behalf_of')[:100]
        return Response(PermissionAuditLogSerializer(logs, many=True).data)
