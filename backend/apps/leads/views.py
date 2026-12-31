from rest_framework import views, status, generics
from rest_framework.response import Response
from rest_framework.permissions import IsAuthenticated
from rest_framework.parsers import MultiPartParser, FormParser, JSONParser
from django.db import transaction
from django.db.models import Q
from django.utils import timezone

from apps.leads.models import Lead, Branch, LeadCategory, CallingTask, ImportBatch, PermanentPhoneNumberRegistry, Customer
from apps.leads.serializers import (
    LeadSerializer,
    LeadDetailSerializer,
    BranchSerializer,
    LeadCategorySerializer,
    CallingTaskSerializer,
    ImportBatchSerializer,
    PermanentPhoneNumberRegistrySerializer,
    BulkAssignSerializer,
    CustomerSerializer,
)
from apps.leads.customer_service import convert_lead_to_customer
from apps.leads.services.import_service import LeadImportService
from apps.leads.services.assignment_service import LeadAssignmentService
from apps.core.permissions import IsCompanyAdmin, IsEmployee
from apps.core.phone_utils import normalize_phone_number

class BranchListCreateView(views.APIView):
    permission_classes = [IsEmployee]

    def get(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response([])
        # Strictly limit to single main branch if multi-branch permission is not granted by Super Admin
        if not company.can_manage_branches():
            main_branch = Branch.objects.filter(company=company, is_active=True).first()
            if main_branch:
                return Response([BranchSerializer(main_branch).data])
            return Response([])
        branches = Branch.objects.filter(company=company, is_active=True).order_by('name')
        return Response(BranchSerializer(branches, many=True).data)

    def post(self, request):
        user = request.user
        company = user.company
        if not company or not user.is_company_admin:
            return Response({"error": "Admin permission required."}, status=status.HTTP_403_FORBIDDEN)
        if not company.can_manage_branches():
            return Response(
                {"error": "Multi-branch management is not enabled for your company plan. Strictly managed by platform super administrator."},
                status=status.HTTP_403_FORBIDDEN
            )
        name = request.data.get('name', '').strip()
        if not name:
            return Response({"name": ["Branch name is required."]}, status=status.HTTP_400_BAD_REQUEST)
        branch, created = Branch.objects.get_or_create(
            company=company,
            name=name,
            defaults={
                'code': request.data.get('code', '').strip(),
                'address': request.data.get('address', '').strip(),
                'latitude': request.data.get('latitude'),
                'longitude': request.data.get('longitude'),
                'radius_meters': request.data.get('radius_meters', 100),
                'geofence_enabled': request.data.get('geofence_enabled', True),
                'is_active': True
            }
        )
        if not created and not branch.is_active:
            branch.is_active = True
            branch.save(update_fields=['is_active'])
        return Response(BranchSerializer(branch).data, status=status.HTTP_201_CREATED)

class BranchDetailView(views.APIView):
    permission_classes = [IsCompanyAdmin]

    def get(self, request, pk):
        company = request.user.company
        branch = Branch.objects.filter(id=pk, company=company).first()
        if not branch:
            return Response({"error": "Branch not found."}, status=status.HTTP_404_NOT_FOUND)
        return Response(BranchSerializer(branch).data)

    def patch(self, request, pk):
        company = request.user.company
        if not company:
            return Response({"error": "No company associated."}, status=status.HTTP_400_BAD_REQUEST)
        branch = Branch.objects.filter(id=pk, company=company).first()
        if not branch:
            return Response({"error": "Branch not found."}, status=status.HTTP_404_NOT_FOUND)
        serializer = BranchSerializer(branch, data=request.data, partial=True)
        if serializer.is_valid():
            serializer.save()
            return Response(serializer.data, status=status.HTTP_200_OK)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

    def put(self, request, pk):
        return self.patch(request, pk)

    def delete(self, request, pk):
        company = request.user.company
        if not company or not company.can_manage_branches():
            return Response(
                {"error": "Multi-branch management is not enabled for your company plan. Access denied."},
                status=status.HTTP_403_FORBIDDEN
            )
        branch = Branch.objects.filter(id=pk, company=company).first()
        if not branch:
            return Response({"error": "Branch not found."}, status=status.HTTP_404_NOT_FOUND)
        branch.is_active = False
        branch.save(update_fields=['is_active'])
        return Response({"message": "Branch deleted successfully."}, status=status.HTTP_200_OK)

class LeadCategoryListCreateView(views.APIView):
    permission_classes = [IsEmployee]

    def get(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response([])
        categories = LeadCategory.objects.filter(company=company, is_active=True).order_by('name')
        return Response(LeadCategorySerializer(categories, many=True).data)

    def post(self, request):
        user = request.user
        company = user.company
        if not company or not user.is_company_admin:
            return Response({"error": "Admin permission required."}, status=status.HTTP_403_FORBIDDEN)
        name = request.data.get('name', '').strip()
        if not name:
            return Response({"name": ["Category name is required."]}, status=status.HTTP_400_BAD_REQUEST)
        category, created = LeadCategory.objects.get_or_create(
            company=company,
            name=name,
            defaults={
                'color_code': request.data.get('color_code', '#6366F1'),
                'description': request.data.get('description', '').strip(),
                'is_active': True
            }
        )
        if not created and not category.is_active:
            category.is_active = True
            category.save(update_fields=['is_active'])
        return Response(LeadCategorySerializer(category).data, status=status.HTTP_201_CREATED)

class LeadCategoryDetailView(views.APIView):
    permission_classes = [IsCompanyAdmin]

    def delete(self, request, pk):
        category = LeadCategory.objects.filter(id=pk, company=request.user.company).first()
        if not category:
            return Response({"error": "Category not found."}, status=status.HTTP_404_NOT_FOUND)
        category.is_active = False
        category.save(update_fields=['is_active'])
        return Response({"message": "Category deleted successfully."}, status=status.HTTP_200_OK)

class LeadListCreateView(views.APIView):
    permission_classes = [IsEmployee]

    def get(self, request):
        user = request.user
        company = user.company

        if not company:
            return Response([])

        if user.has_permission('leads.view_all'):
            leads = Lead.objects.filter(company=company)
        else:
            # Individual workspace: strictly only their own assigned leads within their company
            leads = Lead.objects.filter(company=company, assigned_to=user)

        # Date range filtering
        date_from = request.query_params.get('date_from')
        date_to = request.query_params.get('date_to')
        if date_from:
            leads = leads.filter(created_at__date__gte=date_from)
        if date_to:
            leads = leads.filter(created_at__date__lte=date_to)

        # Exclude converted (COMPLETED) leads from Company Leads (they live in Customers)
        leads = leads.exclude(status='COMPLETED')
        status_param = request.query_params.get('status')
        if status_param and status_param != 'ALL':
            leads = leads.filter(status=status_param)

        branch_param = request.query_params.get('branch')
        if branch_param and branch_param != 'ALL':
            leads = leads.filter(branch_id=branch_param)

        category_param = request.query_params.get('category')
        if category_param and category_param != 'ALL':
            leads = leads.filter(category_id=category_param)

        assigned_to_param = request.query_params.get('assigned_to')
        if assigned_to_param and user.has_permission('leads.view_all'):
            if assigned_to_param == 'unassigned':
                leads = leads.filter(assigned_to__isnull=True)
            else:
                leads = leads.filter(assigned_to_id=assigned_to_param)

        search = request.query_params.get('search')
        if search:
            leads = leads.filter(
                Q(first_name__icontains=search) |
                Q(last_name__icontains=search) |
                Q(raw_phone__icontains=search) |
                Q(normalized_phone__icontains=search) |
                Q(secondary_phone__icontains=search) |
                Q(business_name__icontains=search) |
                Q(email__icontains=search) |
                Q(city__icontains=search)
            )

        # Simple pagination or full list
        leads = leads.select_related('branch', 'category', 'assigned_to').order_by('-created_at')
        serializer = LeadSerializer(leads[:200], many=True)
        return Response(serializer.data)

    def post(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response({"error": "User must belong to a company to create leads."}, status=status.HTTP_400_BAD_REQUEST)
        if not (user.is_company_admin or user.has_permission('leads.create')):
            return Response({"error": "Permission denied: requires 'leads.create' permission."}, status=status.HTTP_403_FORBIDDEN)

        raw_phone = str(request.data.get('raw_phone') or '').strip()
        first_name = str(request.data.get('first_name') or '').strip()

        if not raw_phone:
            return Response({"error": "Phone number is required."}, status=status.HTTP_400_BAD_REQUEST)

        normalized_phone, is_valid, err_msg = normalize_phone_number(raw_phone, company.default_country_iso or 'IN')
        if not is_valid:
            return Response({"raw_phone": [f"Invalid phone number: {err_msg}"]}, status=status.HTTP_400_BAD_REQUEST)

        # MANDATORY INVARIANT: Check Permanent Phone Number Blocking
        if PermanentPhoneNumberRegistry.objects.filter(company=company, normalized_phone=normalized_phone).exists():
            return Response(
                {"raw_phone": [f"Phone number {normalized_phone} is permanently blocked in this company as it was previously assigned."]},
                status=status.HTTP_400_BAD_REQUEST
            )

        # Check existing active leads in company
        if Lead.objects.filter(company=company, normalized_phone=normalized_phone).exists():
            return Response(
                {"raw_phone": [f"A lead with phone number {normalized_phone} already exists in the company directory."]},
                status=status.HTTP_400_BAD_REQUEST
            )

        # Dynamic Branch and Category resolution
        branch_id = request.data.get('branch') or request.data.get('branch_id')
        category_id = request.data.get('category') or request.data.get('category_id')

        branch = None
        if branch_id and str(branch_id).upper() != 'ALL':
            try:
                branch = Branch.objects.filter(id=branch_id, company=company).first()
            except Exception:
                branch = None

        category = None
        if category_id and str(category_id).upper() != 'ALL':
            try:
                category = LeadCategory.objects.filter(id=category_id, company=company).first()
            except Exception:
                category = None

        assigned_to = None
        lead_status = 'UNASSIGNED'
        assigned_at = None

        if user.role == 'EMPLOYEE':
            assigned_to = user
            lead_status = 'ASSIGNED'
            assigned_at = timezone.now()

        custom_fields = request.data.get('custom_fields')
        if not isinstance(custom_fields, dict):
            custom_fields = {}

        lead = Lead.objects.create(
            company=company,
            branch=branch,
            category=category,
            first_name=first_name,
            last_name=str(request.data.get('last_name') or '').strip(),
            raw_phone=raw_phone,
            normalized_phone=normalized_phone,
            secondary_phone=str(request.data.get('secondary_phone') or '').strip(),
            business_name=str(request.data.get('business_name') or '').strip(),
            email=str(request.data.get('email') or '').strip(),
            city=str(request.data.get('city') or '').strip(),
            state=str(request.data.get('state') or '').strip(),
            source=str(request.data.get('source') or 'MANUAL').strip() or 'MANUAL',
            status=lead_status,
            assigned_to=assigned_to,
            assigned_at=assigned_at,
            custom_fields=custom_fields
        )

        return Response(LeadSerializer(lead).data, status=status.HTTP_201_CREATED)

class LeadDetailView(views.APIView):
    permission_classes = [IsEmployee]

    def get(self, request, pk):
        user = request.user
        company = user.company
        if not company:
            return Response({"error": "Company context required"}, status=status.HTTP_403_FORBIDDEN)
        lead = Lead.objects.filter(id=pk, company=company).first()
        if not lead:
            return Response({"error": "Lead not found"}, status=status.HTTP_404_NOT_FOUND)

        if not user.has_permission('leads.view_all') and lead.assigned_to_id != user.id:
            return Response({"error": "Unauthorized"}, status=status.HTTP_403_FORBIDDEN)

        return Response(LeadDetailSerializer(lead).data)

    def patch(self, request, pk):
        user = request.user
        company = user.company
        if not company:
            return Response({"error": "Company context required"}, status=status.HTTP_403_FORBIDDEN)
        lead = Lead.objects.filter(id=pk, company=company).first()
        if not lead:
            return Response({"error": "Lead not found"}, status=status.HTTP_404_NOT_FOUND)

        if not user.has_permission('leads.view_all') and lead.assigned_to_id != user.id:
            return Response({"error": "Unauthorized"}, status=status.HTTP_403_FORBIDDEN)

        if not (user.is_company_admin or user.has_permission('leads.edit') or (lead.assigned_to_id == user.id)):
            return Response({"error": "Permission denied: requires 'leads.edit' permission."}, status=status.HTTP_403_FORBIDDEN)

        if 'notes' in request.data or 'note' in request.data:
            note_val = request.data.get('note') or request.data.get('notes', '')
            cf = dict(lead.custom_fields or {})
            cf['notes'] = note_val
            lead.custom_fields = cf
            lead.save(update_fields=['custom_fields'])

        serializer = LeadSerializer(lead, data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        serializer.save()
        if lead.status == 'COMPLETED':
            convert_lead_to_customer(lead, converted_by=request.user)
        return Response(serializer.data)

    def delete(self, request, pk):
        user = request.user
        company = user.company
        if not company:
            return Response({"error": "Company context required"}, status=status.HTTP_403_FORBIDDEN)
        lead = Lead.objects.filter(id=pk, company=company).first()
        if not lead:
            return Response({"error": "Lead not found"}, status=status.HTTP_404_NOT_FOUND)
        if not (user.is_company_admin or user.has_permission('leads.delete')):
            return Response({"error": "Permission denied: requires 'leads.delete' permission."}, status=status.HTTP_403_FORBIDDEN)
        lead.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)

class LeadImportUploadView(views.APIView):
    permission_classes = [IsEmployee]
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if not (request.user.is_company_admin or request.user.has_permission('leads.import')):
            return Response({"error": "Permission denied: requires 'leads.import' permission."}, status=status.HTTP_403_FORBIDDEN)

        company = request.user.company
        if not company:
            return Response({"error": "Company required"}, status=status.HTTP_400_BAD_REQUEST)

        file_obj = request.FILES.get('file')
        if not file_obj:
            return Response({"error": "No file uploaded. Please upload a .xlsx or .csv file."}, status=status.HTTP_400_BAD_REQUEST)

        try:
            batch = LeadImportService.preview_import(
                company=company,
                uploaded_by=request.user,
                file_obj=file_obj,
                filename=file_obj.name
            )
            return Response(ImportBatchSerializer(batch).data, status=status.HTTP_201_CREATED)
        except Exception as e:
            return Response({"error": str(e)}, status=status.HTTP_400_BAD_REQUEST)

class LeadImportConfirmView(views.APIView):
    permission_classes = [IsEmployee]

    def post(self, request, pk):
        if not (request.user.is_company_admin or request.user.has_permission('leads.import')):
            return Response({"error": "Permission denied: requires 'leads.import' permission."}, status=status.HTTP_403_FORBIDDEN)

        company = request.user.company
        branch_id = request.data.get('branch_id')
        category_id = request.data.get('category_id')
        try:
            created_count = LeadImportService.confirm_import(
                batch_id=pk,
                company=company,
                confirmed_by=request.user,
                branch_id=branch_id,
                category_id=category_id,
            )
            return Response({
                "success": True,
                "message": f"Successfully imported {created_count} leads.",
                "imported_count": created_count
            })
        except Exception as e:
            return Response({"error": str(e)}, status=status.HTTP_400_BAD_REQUEST)

class ImportBatchListView(views.APIView):
    permission_classes = [IsEmployee]

    def get(self, request):
        if not (request.user.is_company_admin or request.user.has_permission('leads.import')):
            return Response({"error": "Permission denied: requires 'leads.import' permission."}, status=status.HTTP_403_FORBIDDEN)

        company = request.user.company
        batches = ImportBatch.objects.filter(company=company).order_by('-created_at')
        return Response(ImportBatchSerializer(batches, many=True).data)

class LeadBulkAssignView(views.APIView):
    permission_classes = [IsEmployee]

    def post(self, request):
        if not (request.user.is_company_admin or request.user.has_permission('leads.assign')):
            return Response({"error": "Permission denied: requires 'leads.assign' permission."}, status=status.HTTP_403_FORBIDDEN)

        company = request.user.company
        serializer = BulkAssignSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        try:
            result = LeadAssignmentService.bulk_assign(
                company=company,
                assigned_by=request.user,
                lead_ids=data['lead_ids'],
                allocations=data['allocations'],
                method=data.get('method', 'EQUAL')
            )
            return Response(result)
        except Exception as e:
            return Response({"error": str(e)}, status=status.HTTP_400_BAD_REQUEST)


class LeadReassignView(views.APIView):
    permission_classes = [IsEmployee]

    def post(self, request):
        if not (request.user.is_company_admin or request.user.has_permission('leads.assign')):
            return Response({"error": "Permission denied: requires 'leads.assign' permission."}, status=status.HTTP_403_FORBIDDEN)

        company = request.user.company
        lead_ids = request.data.get('lead_ids') or []
        target_employee_id = request.data.get('target_employee_id') or request.data.get('assigned_to')
        notes = str(request.data.get('notes') or '')

        if not isinstance(lead_ids, list) or not lead_ids:
            return Response({"error": "Please select at least one assigned lead to reassign."}, status=status.HTTP_400_BAD_REQUEST)
        if not target_employee_id:
            return Response({"error": "Please select a target employee for reassignment."}, status=status.HTTP_400_BAD_REQUEST)

        try:
            result = LeadAssignmentService.reassign_leads(
                company=company,
                reassigned_by=request.user,
                lead_ids=lead_ids,
                target_employee_id=str(target_employee_id),
                notes=notes,
            )
            if not result.get('success'):
                return Response({"error": result.get('message', 'Reassignment failed.')}, status=status.HTTP_400_BAD_REQUEST)
            return Response(result)
        except Exception as e:
            return Response({"error": str(e)}, status=status.HTTP_400_BAD_REQUEST)

class PermanentRegistryListView(views.APIView):
    permission_classes = [IsCompanyAdmin]

    def get(self, request):
        company = request.user.company
        numbers = PermanentPhoneNumberRegistry.objects.filter(company=company).order_by('-first_assigned_at')
        search = request.query_params.get('search')
        if search:
            numbers = numbers.filter(normalized_phone__icontains=search)
        return Response(PermanentPhoneNumberRegistrySerializer(numbers[:200], many=True).data)

class CallingTaskListCreateView(views.APIView):
    permission_classes = [IsEmployee]

    def get(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response([])

        tasks = CallingTask.objects.filter(company=company)
        if user.role == 'EMPLOYEE':
            # Telecaller strictly only sees tasks assigned to them
            tasks = tasks.filter(assigned_to=user)
        else:
            # Filters for Admin / Manager
            assigned_to = request.query_params.get('assigned_to')
            if assigned_to and assigned_to != 'ALL':
                tasks = tasks.filter(assigned_to_id=assigned_to)

        branch_id = request.query_params.get('branch')
        if branch_id and branch_id != 'ALL':
            tasks = tasks.filter(branch_id=branch_id)

        category_id = request.query_params.get('category')
        if category_id and category_id != 'ALL':
            tasks = tasks.filter(category_id=category_id)

        status_param = request.query_params.get('status')
        if status_param and status_param != 'ALL':
            tasks = tasks.filter(status=status_param)

        search = request.query_params.get('search')
        if search:
            tasks = tasks.filter(
                Q(title__icontains=search) |
                Q(description__icontains=search)
            )

        tasks = tasks.select_related('branch', 'category', 'assigned_to', 'created_by').prefetch_related('leads').order_by('-created_at')
        return Response(CallingTaskSerializer(tasks, many=True).data)

    def post(self, request):
        from django.contrib.auth import get_user_model
        from django.utils import timezone
        from apps.leads.models import LeadAssignmentHistory
        from django.db import transaction

        user = request.user
        company = user.company
        if not (user.is_company_admin or user.has_permission('tasks.create')):
            return Response({"error": "Permission denied: requires 'tasks.create' permission to create calling tasks."}, status=status.HTTP_403_FORBIDDEN)

        title = request.data.get('title', '').strip()
        if not title:
            return Response({"title": ["Task title is required."]}, status=status.HTTP_400_BAD_REQUEST)

        assigned_to_id = request.data.get('assigned_to_id') or request.data.get('assigned_to')
        if not assigned_to_id:
            return Response({"assigned_to_id": ["Please select an employee to assign this task."]}, status=status.HTTP_400_BAD_REQUEST)

        import uuid
        from apps.accounts.models import EmployeeProfile
        User = get_user_model()
        try:
            assigned_uuid = uuid.UUID(str(assigned_to_id))
        except (ValueError, TypeError, AttributeError):
            return Response({"assigned_to_id": ["Invalid employee ID format."]}, status=status.HTTP_400_BAD_REQUEST)

        assigned_user = None
        if company:
            assigned_user = User.objects.filter(id=assigned_uuid, company=company).first()
            if not assigned_user:
                profile = EmployeeProfile.objects.filter(id=assigned_uuid, user__company=company).select_related('user').first()
                if profile:
                    assigned_user = profile.user
        elif user.is_super_admin:
            assigned_user = User.objects.filter(id=assigned_uuid).first()
            if not assigned_user:
                profile = EmployeeProfile.objects.filter(id=assigned_uuid).select_related('user').first()
                if profile:
                    assigned_user = profile.user
            if assigned_user:
                company = assigned_user.company

        if not assigned_user:
            return Response({"assigned_to_id": ["Target employee not found in your company."]}, status=status.HTTP_400_BAD_REQUEST)
        if not assigned_user.is_active:
            return Response({"assigned_to_id": ["Target employee is deactivated."]}, status=status.HTTP_400_BAD_REQUEST)
        if not company:
            return Response({"error": "Target employee is not associated with any company."}, status=status.HTTP_400_BAD_REQUEST)

        branch_id = request.data.get('branch_id') or request.data.get('branch')
        branch = None
        if branch_id:
            try:
                b_uuid = uuid.UUID(str(branch_id))
                branch = Branch.objects.filter(id=b_uuid, company=company).first()
            except (ValueError, TypeError, AttributeError):
                pass

        category_id = request.data.get('category_id') or request.data.get('category')
        category = None
        if category_id:
            try:
                c_uuid = uuid.UUID(str(category_id))
                category = LeadCategory.objects.filter(id=c_uuid, company=company).first()
            except (ValueError, TypeError, AttributeError):
                pass

        priority = request.data.get('priority', 'MEDIUM')
        task_type = str(request.data.get('task_type') or 'GENERAL').upper()
        target_role = str(request.data.get('target_role') or '').strip()
        if not target_role and assigned_user:
            profile = getattr(assigned_user, 'employee_profile', None)
            if profile and getattr(profile, 'custom_role', None):
                target_role = profile.custom_role.name
            else:
                target_role = assigned_user.role or ''
        due_date = request.data.get('due_date') or None
        description = request.data.get('description', '').strip()

        lead_ids = request.data.get('lead_ids', [])
        lead_count = int(request.data.get('lead_count', 0) or 0)

        with transaction.atomic():
            leads_to_assign = []
            if lead_ids:
                import uuid
                clean_lead_ids = []
                for item in lead_ids:
                    try:
                        clean_lead_ids.append(uuid.UUID(str(item)))
                    except (ValueError, TypeError, AttributeError):
                        return Response({"lead_ids": [f"Invalid lead UUID: '{item}'."]}, status=status.HTTP_400_BAD_REQUEST)
                clean_lead_ids = list(dict.fromkeys(clean_lead_ids))
                leads_to_assign = list(Lead.objects.select_for_update().filter(id__in=clean_lead_ids, company=company))
                if len(leads_to_assign) != len(clean_lead_ids):
                    return Response({"lead_ids": ["One or more selected leads do not exist or belong to another company."]}, status=status.HTTP_400_BAD_REQUEST)

                # Validate lead eligibility
                blocked_phones = set(PermanentPhoneNumberRegistry.objects.filter(company=company).values_list('normalized_phone', flat=True))
                for l in leads_to_assign:
                    if l.status != 'UNASSIGNED' or l.task_id is not None:
                        return Response({"lead_ids": [f"Lead '{l.full_name}' ({l.normalized_phone}) is already assigned."]}, status=status.HTTP_400_BAD_REQUEST)
                    if branch and l.branch_id and l.branch_id != branch.id:
                        return Response({"lead_ids": [f"Lead '{l.full_name}' belongs to branch '{l.branch.name}', not the selected branch."]}, status=status.HTTP_400_BAD_REQUEST)
                    if category and l.category_id and l.category_id != category.id:
                        return Response({"lead_ids": [f"Lead '{l.full_name}' belongs to category '{l.category.name}', not the selected category."]}, status=status.HTTP_400_BAD_REQUEST)
                    if l.normalized_phone in blocked_phones:
                        return Response({"lead_ids": [f"Phone number {l.normalized_phone} is permanently blocked in this company."]}, status=status.HTTP_400_BAD_REQUEST)
            elif lead_count > 0:
                qs = Lead.objects.select_for_update().filter(company=company, status='UNASSIGNED', task__isnull=True)
                if branch:
                    qs = qs.filter(branch=branch)
                if category:
                    qs = qs.filter(category=category)
                leads_to_assign = list(qs[:lead_count])

            task = CallingTask.objects.create(
                company=company,
                title=title,
                description=description,
                task_type=task_type,
                target_role=target_role,
                branch=branch,
                category=category,
                assigned_to=assigned_user,
                created_by=user,
                priority=priority,
                due_date=due_date,
                status='PENDING',
                target_count=len(leads_to_assign)
            )

            now = timezone.now()
            registries_to_create = []
            history_to_create = []

            for lead in leads_to_assign:
                lead.task = task
                lead.assigned_to = assigned_user
                lead.assigned_at = now
                lead.status = 'ASSIGNED'
                lead.is_assigned_ever = True
                update_cols = ['task', 'assigned_to', 'assigned_at', 'status', 'is_assigned_ever']
                if branch:
                    lead.branch = branch
                    update_cols.append('branch')
                elif not lead.branch_id and assigned_user.branch_id:
                    lead.branch_id = assigned_user.branch_id
                    update_cols.append('branch')
                lead.save(update_fields=update_cols)

                # Permanent Registry Invariant
                if not PermanentPhoneNumberRegistry.objects.filter(company=company, normalized_phone=lead.normalized_phone).exists():
                    registries_to_create.append(PermanentPhoneNumberRegistry(
                        company=company,
                        normalized_phone=lead.normalized_phone,
                        first_assigned_to=assigned_user,
                        original_lead_id=lead.id,
                        notes=f"Auto-registered via Task '{task.title}'"
                    ))

                history_to_create.append(LeadAssignmentHistory(
                    company=company,
                    lead=lead,
                    assigned_to=assigned_user,
                    assigned_by=user,
                    assignment_method='CUSTOM',
                    notes=f"Assigned via Calling Task: {task.title}"
                ))

            if registries_to_create:
                PermanentPhoneNumberRegistry.objects.bulk_create(registries_to_create, ignore_conflicts=True)
            if history_to_create:
                LeadAssignmentHistory.objects.bulk_create(history_to_create)

        return Response(CallingTaskSerializer(task).data, status=status.HTTP_201_CREATED)

class CallingTaskDetailView(views.APIView):
    permission_classes = [IsEmployee]

    def get(self, request, pk):
        user = request.user
        company = user.company
        if not company:
            return Response({"error": "Company required"}, status=status.HTTP_403_FORBIDDEN)
        task_qs = CallingTask.objects.filter(company=company)
        task = task_qs.filter(id=pk).first()
        if not task:
            return Response({"error": "Calling task not found."}, status=status.HTTP_404_NOT_FOUND)
        if user.role == 'EMPLOYEE' and task.assigned_to_id != user.id:
            return Response({"error": "Permission denied."}, status=status.HTTP_403_FORBIDDEN)

        data = CallingTaskSerializer(task).data
        # Include task leads
        leads = task.leads.select_related('branch', 'category').order_by('-created_at')
        data['leads'] = LeadSerializer(leads, many=True).data
        return Response(data)

    def patch(self, request, pk):
        user = request.user
        company = user.company
        if not company:
            return Response({"error": "Company required"}, status=status.HTTP_403_FORBIDDEN)
        task_qs = CallingTask.objects.filter(company=company)
        task = task_qs.filter(id=pk).first()
        if not task:
            return Response({"error": "Calling task not found."}, status=status.HTTP_404_NOT_FOUND)

        if user.role == 'EMPLOYEE' and task.assigned_to_id != user.id:
            return Response({"error": "Permission denied."}, status=status.HTTP_403_FORBIDDEN)

        report_submitted = False
        with transaction.atomic():
            if 'status' in request.data:
                task.status = request.data['status']
            if 'completion_report' in request.data:
                report_text = str(request.data['completion_report'] or '').strip()
                task.completion_report = report_text
                if report_text:
                    task.report_submitted_at = timezone.now()
                    report_submitted = True
            if user.is_company_admin:
                if 'priority' in request.data:
                    task.priority = request.data['priority']
                if 'title' in request.data:
                    task.title = request.data['title']
                if 'description' in request.data:
                    task.description = request.data['description']
                if 'due_date' in request.data:
                    task.due_date = request.data['due_date'] or None

                assigned_to_val = request.data.get('assigned_to_id') or request.data.get('assigned_to')
                if assigned_to_val:
                    import uuid
                    from django.contrib.auth import get_user_model
                    from apps.accounts.models import EmployeeProfile
                    User = get_user_model()
                    try:
                        assigned_uuid = uuid.UUID(str(assigned_to_val))
                    except (ValueError, TypeError, AttributeError):
                        return Response({"assigned_to_id": ["Invalid employee ID format."]}, status=status.HTTP_400_BAD_REQUEST)

                    target_company = company or task.company
                    new_assignee = User.objects.filter(id=assigned_uuid, is_active=True)
                    if target_company:
                        new_assignee = new_assignee.filter(company=target_company)
                    new_assignee = new_assignee.first()
                    if not new_assignee:
                        profile = EmployeeProfile.objects.filter(id=assigned_uuid, user__is_active=True)
                        if target_company:
                            profile = profile.filter(user__company=target_company)
                        profile = profile.select_related('user').first()
                        if profile:
                            new_assignee = profile.user

                    if not new_assignee:
                        return Response({"assigned_to_id": ["Target employee not found or inactive."]}, status=status.HTTP_400_BAD_REQUEST)
                    task.assigned_to = new_assignee
                    task.leads.update(assigned_to=new_assignee)

            task.save()
        if report_submitted and task.created_by and task.created_by_id != user.id:
            try:
                Notification.objects.create(
                    company=company,
                    user=task.created_by,
                    title=f"Task Report Submitted: {task.title}",
                    message=f"{user.full_name or user.email} submitted a report ({task.status}).",
                    notification_type='SYSTEM',
                    entity_type='task',
                    entity_id=str(task.id),
                )
            except Exception:
                pass
        return Response(CallingTaskSerializer(task).data)

    def delete(self, request, pk):
        user = request.user
        if not user.is_company_admin:
            return Response({"error": "Admin permission required."}, status=status.HTTP_403_FORBIDDEN)
        if not user.company:
            return Response({"error": "Company required"}, status=status.HTTP_403_FORBIDDEN)
        task_qs = CallingTask.objects.filter(company=user.company)
        task = task_qs.filter(id=pk).first()
        if not task:
            return Response({"error": "Calling task not found."}, status=status.HTTP_404_NOT_FOUND)
        task.status = 'CANCELLED'
        task.save(update_fields=['status'])
        return Response({"message": "Task cancelled successfully."})


class CustomerListCreateView(views.APIView):
    permission_classes = [IsEmployee]

    def get(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response([])

        if user.has_permission('leads.view_all') or user.is_company_admin:
            qs = Customer.objects.filter(company=company)
        else:
            qs = Customer.objects.filter(company=company).filter(
                Q(account_manager=user) | Q(source_lead__assigned_to=user)
            )

        branch_param = request.query_params.get('branch')
        if branch_param and branch_param != 'ALL':
            qs = qs.filter(branch_id=branch_param)

        date_from = request.query_params.get('date_from')
        date_to = request.query_params.get('date_to')
        if date_from:
            qs = qs.filter(converted_at__date__gte=date_from)
        if date_to:
            qs = qs.filter(converted_at__date__lte=date_to)

        search = (request.query_params.get('search') or '').strip()
        if search:
            qs = qs.filter(
                Q(name__icontains=search) |
                Q(business_name__icontains=search) |
                Q(phone__icontains=search) |
                Q(normalized_phone__icontains=search) |
                Q(secondary_phone__icontains=search) |
                Q(email__icontains=search) |
                Q(city__icontains=search) |
                Q(gstin_trn__icontains=search)
            )

        qs = qs.select_related('branch', 'account_manager', 'source_lead').prefetch_related('quotations', 'invoices')
        from apps.accounts.region_utils import resolve_request_country
        from apps.billing.fx_utils import get_fx_rates
        _, _, target_currency, _ = resolve_request_country(request, company=company)
        rates = get_fx_rates()
        return Response(CustomerSerializer(qs, many=True, context={'target_currency': target_currency, 'fx_rates': rates}).data)

    def post(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response({"error": "Company context required"}, status=status.HTTP_400_BAD_REQUEST)

        name = (request.data.get('name') or '').strip()
        phone = (request.data.get('phone') or '').strip()
        if not name:
            return Response({"error": "Customer name is required."}, status=status.HTTP_400_BAD_REQUEST)
        if not phone:
            return Response({"error": "Phone number is required."}, status=status.HTTP_400_BAD_REQUEST)

        norm_phone, is_valid, err_msg = normalize_phone_number(phone, company.default_country_iso or 'IN')
        if not is_valid:
            norm_phone = ''.join(ch for ch in phone if ch.isdigit())

        branch_id = request.data.get('branch')
        branch = None
        if branch_id:
            branch = Branch.objects.filter(id=branch_id, company=company).first()

        customer = Customer.objects.create(
            company=company,
            branch=branch,
            account_manager=user,
            name=name,
            business_name=(request.data.get('business_name') or '').strip(),
            phone=phone,
            normalized_phone=norm_phone,
            secondary_phone=(request.data.get('secondary_phone') or '').strip(),
            email=(request.data.get('email') or '').strip(),
            address=(request.data.get('address') or '').strip(),
            city=(request.data.get('city') or '').strip(),
            state=(request.data.get('state') or '').strip(),
            gstin_trn=(request.data.get('gstin_trn') or '').strip(),
            client_code=(request.data.get('client_code') or '').strip(),
            notes=(request.data.get('notes') or '').strip(),
        )
        return Response(CustomerSerializer(customer).data, status=status.HTTP_201_CREATED)


class CustomerDetailView(views.APIView):
    permission_classes = [IsEmployee]

    def _get_customer(self, request, pk):
        user = request.user
        company = user.company
        if not company:
            return None, Response({"error": "Company context required"}, status=status.HTTP_403_FORBIDDEN)
        customer = Customer.objects.filter(id=pk, company=company).select_related(
            'branch', 'account_manager', 'source_lead'
        ).first()
        if not customer:
            return None, Response({"error": "Customer not found"}, status=status.HTTP_404_NOT_FOUND)
        if not (user.has_permission('leads.view_all') or user.is_company_admin):
            if customer.account_manager_id != user.id and (
                not customer.source_lead or customer.source_lead.assigned_to_id != user.id
            ):
                return None, Response({"error": "Unauthorized"}, status=status.HTTP_403_FORBIDDEN)
        return customer, None

    def get(self, request, pk):
        customer, err = self._get_customer(request, pk)
        if err:
            return err

        from apps.billing.models import Quotation, Invoice, ReceiptVoucher
        from apps.billing.serializers import QuotationSerializer, InvoiceSerializer, ReceiptVoucherSerializer
        from apps.calls.models import CallAttempt
        from apps.callbacks.models import Callback

        q_filter = Q(customer=customer)
        inv_filter = Q(customer=customer)
        if customer.source_lead_id:
            q_filter |= Q(lead_id=customer.source_lead_id)
            inv_filter |= Q(lead_id=customer.source_lead_id)

        quotations = Quotation.objects.filter(company=customer.company, is_deleted=False).filter(q_filter).order_by('-created_at')
        invoices = Invoice.objects.filter(company=customer.company, is_deleted=False).filter(inv_filter).order_by('-created_at')
        receipts = ReceiptVoucher.objects.filter(
            company=customer.company,
            invoice__in=invoices,
        ).order_by('-created_at')

        calls_data = []
        callbacks_data = []
        if customer.source_lead_id:
            for cl in CallAttempt.objects.filter(company=customer.company, lead_id=customer.source_lead_id).select_related('employee').order_by('-created_at')[:50]:
                calls_data.append({
                    'id': str(cl.id),
                    'outcome': cl.outcome,
                    'duration_seconds': getattr(cl, 'duration_seconds', 0),
                    'notes': getattr(cl, 'notes', '') or '',
                    'employee_name': cl.employee.full_name if cl.employee else '',
                    'created_at': cl.created_at.isoformat() if cl.created_at else '',
                })
            for cb in Callback.objects.filter(company=customer.company, lead_id=customer.source_lead_id).select_related('assigned_employee').order_by('-scheduled_at')[:30]:
                cb_note = (getattr(cb, 'completion_notes', '') or getattr(cb, 'initial_notes', '') or '').strip()
                callbacks_data.append({
                    'id': str(cb.id),
                    'status': cb.status,
                    'notes': cb_note,
                    'scheduled_at': cb.scheduled_at.isoformat() if cb.scheduled_at else '',
                    'employee_name': cb.assigned_employee.full_name if cb.assigned_employee else '',
                })

        from apps.accounts.region_utils import resolve_request_country
        from apps.billing.fx_utils import get_fx_rates, build_fx_metric

        _, _, target_currency, target_symbol = resolve_request_country(request, company=customer.company)
        rates = get_fx_rates()

        q_by_curr = {}
        for q in quotations:
            curr = (q.currency or target_currency).strip().upper()
            q_by_curr[curr] = q_by_curr.get(curr, 0.0) + float(q.grand_total or 0)

        inv_by_curr = {}
        paid_by_curr = {}
        pend_by_curr = {}
        active_invoices = [inv for inv in invoices if inv.payment_status != 'CANCELLED']
        for inv in active_invoices:
            curr = (inv.currency or target_currency).strip().upper()
            inv_by_curr[curr] = inv_by_curr.get(curr, 0.0) + inv.net_invoiced
            paid_by_curr[curr] = paid_by_curr.get(curr, 0.0) + inv.net_collected
            pend_by_curr[curr] = pend_by_curr.get(curr, 0.0) + float(inv.balance_due)

        total_quoted, q_fx, q_text, q_items = build_fx_metric(q_by_curr, target_currency, target_symbol, rates)
        total_invoiced, inv_fx, inv_text, inv_items = build_fx_metric(inv_by_curr, target_currency, target_symbol, rates)
        total_paid, paid_fx, paid_text, paid_items = build_fx_metric(paid_by_curr, target_currency, target_symbol, rates)
        balance_due, pend_fx, pend_text, pend_items = build_fx_metric(pend_by_curr, target_currency, target_symbol, rates)

        data = CustomerSerializer(customer, context={'target_currency': target_currency, 'fx_rates': rates}).data
        data['dealings'] = {
            'summary': {
                'quotations_count': quotations.count(),
                'invoices_count': invoices.count(),
                'receipts_count': receipts.count(),
                'calls_count': len(calls_data),
                'callbacks_count': len(callbacks_data),
                'total_quoted': total_quoted,
                'total_invoiced': total_invoiced,
                'total_paid': total_paid,
                'balance_due': balance_due,
                'target_currency': target_currency,
                'target_currency_symbol': target_symbol,
                'has_fx_conversion': q_fx or inv_fx or paid_fx or pend_fx,
                'fx_breakdown': {
                    'quotations_text': q_text,
                    'invoiced_text': inv_text,
                    'collected_text': paid_text,
                    'pending_text': pend_text,
                    'quotations': q_items,
                    'invoiced': inv_items,
                    'collected': paid_items,
                    'pending': pend_items,
                },
            },
            'quotations': QuotationSerializer(quotations, many=True).data,
            'invoices': InvoiceSerializer(invoices, many=True).data,
            'receipts': ReceiptVoucherSerializer(receipts, many=True).data,
            'calls': calls_data,
            'callbacks': callbacks_data,
        }
        return Response(data)

    def patch(self, request, pk):
        customer, err = self._get_customer(request, pk)
        if err:
            return err
        serializer = CustomerSerializer(customer, data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response(serializer.data)

    def delete(self, request, pk):
        customer, err = self._get_customer(request, pk)
        if err:
            return err
        if not (request.user.is_company_admin or request.user.has_permission('leads.delete')):
            return Response({"error": "Permission denied"}, status=status.HTTP_403_FORBIDDEN)
        customer.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)
