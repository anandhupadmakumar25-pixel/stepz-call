from datetime import datetime
from django.utils import timezone
from rest_framework import serializers, status, views
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from apps.leads.models import CallingTask, DailyWorkReport


class DailyWorkReportSerializer(serializers.ModelSerializer):
    employee_name = serializers.SerializerMethodField()
    employee_email = serializers.CharField(source='employee.email', read_only=True)
    employee_branch_name = serializers.CharField(source='employee.branch.name', read_only=True, default='')
    task_title = serializers.CharField(source='task.title', read_only=True, default='')
    is_other_work = serializers.SerializerMethodField()

    class Meta:
        model = DailyWorkReport
        fields = [
            'id', 'employee', 'employee_name', 'employee_email', 'employee_branch_name',
            'task', 'task_title', 'is_other_work',
            'work_date', 'work_title', 'summary', 'status', 'is_private', 'manager_note',
            'created_at', 'updated_at',
        ]
        read_only_fields = ['id', 'employee', 'created_at', 'updated_at']

    def get_employee_name(self, obj):
        return obj.employee.full_name or obj.employee.email

    def get_is_other_work(self, obj):
        return obj.task_id is None


class DailyWorkReportListCreateView(views.APIView):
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
            or user.has_permission('tasks.manage')
            or user.has_permission('tasks.view_all')
            or user.has_permission('attendance.view_team')
        )

        qs = DailyWorkReport.objects.filter(company=company).select_related(
            'employee', 'employee__branch', 'task'
        )
        is_private_param = (request.query_params.get('is_private') or '').strip().lower()
        if is_private_param in ('1', 'true', 'yes'):
            # Personal notes are strictly private to the logged-in employee
            qs = qs.filter(employee=user, is_private=True)
        else:
            qs = qs.filter(is_private=False)
            mine_only = (request.query_params.get('mine') or '').strip().lower() in ('1', 'true', 'yes')
            if mine_only or not can_view_all:
                qs = qs.filter(employee=user)

        emp_id = (request.query_params.get('employee_id') or '').strip()
        if emp_id and emp_id.upper() != 'ALL':
            qs = qs.filter(employee_id=emp_id)

        branch_id = (request.query_params.get('branch_id') or '').strip()
        if branch_id and branch_id.upper() != 'ALL':
            qs = qs.filter(employee__branch_id=branch_id)

        st = (request.query_params.get('status') or '').strip().upper()
        if st in ('COMPLETED', 'IN_PROGRESS', 'BLOCKED'):
            qs = qs.filter(status=st)

        date_from = (request.query_params.get('date_from') or '').strip()
        if date_from:
            try:
                qs = qs.filter(work_date__gte=datetime.strptime(date_from, '%Y-%m-%d').date())
            except ValueError:
                pass
        date_to = (request.query_params.get('date_to') or '').strip()
        if date_to:
            try:
                qs = qs.filter(work_date__lte=datetime.strptime(date_to, '%Y-%m-%d').date())
            except ValueError:
                pass

        reports = list(qs.order_by('-work_date', '-created_at')[:300])
        return Response(DailyWorkReportSerializer(reports, many=True).data)

    def post(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response({"error": "No company associated with user."}, status=status.HTTP_400_BAD_REQUEST)

        summary = str(request.data.get('summary') or '').strip()
        if not summary:
            return Response({"error": "Please enter your work summary / notes."}, status=status.HTTP_400_BAD_REQUEST)

        task_id = str(request.data.get('task_id') or request.data.get('task') or '').strip()
        task_obj = None
        if task_id and task_id.upper() != 'OTHER':
            task_obj = CallingTask.objects.filter(id=task_id, company=company).first()
            if not task_obj:
                return Response({"error": "Selected task not found."}, status=status.HTTP_404_NOT_FOUND)

        work_title = str(request.data.get('work_title') or '').strip()[:255]
        if task_obj and not work_title:
            work_title = task_obj.title[:255]
        elif not work_title:
            work_title = 'General / Other Work'

        rep_status = str(request.data.get('status') or 'COMPLETED').strip().upper()
        if rep_status not in ('COMPLETED', 'IN_PROGRESS', 'BLOCKED'):
            rep_status = 'COMPLETED'

        raw_date = str(request.data.get('work_date') or '').strip()
        work_date = timezone.localdate()
        if raw_date:
            try:
                work_date = datetime.strptime(raw_date, '%Y-%m-%d').date()
            except ValueError:
                pass

        is_private_raw = request.data.get('is_private', False)
        is_private = str(is_private_raw).lower() in ('1', 'true', 'yes') if isinstance(is_private_raw, str) else bool(is_private_raw)

        report = DailyWorkReport.objects.create(
            company=company,
            employee=user,
            task=None if is_private else task_obj,
            work_date=work_date,
            work_title=work_title if work_title else ('Personal Note' if is_private else 'General / Other Work'),
            summary=summary,
            status=rep_status,
            is_private=is_private,
        )

        return Response(DailyWorkReportSerializer(report).data, status=status.HTTP_201_CREATED)


class DailyWorkReportDetailView(views.APIView):
    permission_classes = [IsAuthenticated]

    def _get_report(self, request, pk):
        company = request.user.company
        if not company:
            return None
        return DailyWorkReport.objects.filter(id=pk, company=company).select_related('employee', 'task').first()

    def patch(self, request, pk):
        report = self._get_report(request, pk)
        if not report:
            return Response({"error": "Work report not found."}, status=status.HTTP_404_NOT_FOUND)

        user = request.user
        is_mgr = (
            getattr(user, 'is_super_admin', False)
            or getattr(user, 'is_company_admin', False)
            or getattr(user, 'role', '') == 'MANAGER'
            or user.has_permission('tasks.manage')
        )
        if report.employee_id != user.id and not is_mgr:
            return Response({"error": "Permission denied."}, status=status.HTTP_403_FORBIDDEN)

        if 'summary' in request.data:
            s = str(request.data.get('summary') or '').strip()
            if s:
                report.summary = s
        if 'work_title' in request.data:
            report.work_title = str(request.data.get('work_title') or '').strip()[:255]
        if 'status' in request.data:
            st = str(request.data.get('status') or '').strip().upper()
            if st in ('COMPLETED', 'IN_PROGRESS', 'BLOCKED'):
                report.status = st
        if is_mgr and 'manager_note' in request.data:
            report.manager_note = str(request.data.get('manager_note') or '').strip()
        report.save()
        return Response(DailyWorkReportSerializer(report).data)

    def delete(self, request, pk):
        report = self._get_report(request, pk)
        if not report:
            return Response({"error": "Work report not found."}, status=status.HTTP_404_NOT_FOUND)

        user = request.user
        is_mgr = (
            getattr(user, 'is_super_admin', False)
            or getattr(user, 'is_company_admin', False)
            or getattr(user, 'role', '') == 'MANAGER'
            or user.has_permission('tasks.manage')
        )
        if report.employee_id != user.id and not is_mgr:
            return Response({"error": "Permission denied."}, status=status.HTTP_403_FORBIDDEN)

        report.delete()
        return Response({"message": "Work report deleted."})
