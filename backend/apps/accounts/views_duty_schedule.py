from datetime import datetime
from django.contrib.auth import get_user_model
from django.db import transaction
from django.utils import timezone
from rest_framework import status, views
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from apps.accounts.models import DutySchedule
from apps.accounts.serializers import DutyScheduleSerializer
from apps.core.permissions import require_permission
from apps.notifications.models import Notification

User = get_user_model()


def _format_date_range(start_date, end_date):
    s = start_date.strftime('%d %b %Y')
    e = end_date.strftime('%d %b %Y')
    return s if start_date == end_date else f"{s} – {e}"


def _notify_duty_schedule(schedule, action='created', actor=None):
    """Send an in-app notification to the employee whenever a duty schedule is created, updated, or cancelled."""
    try:
        mode_label = 'Field Duty (GPS & Client Visits)' if schedule.duty_mode == 'FIELD_STAFF' else 'Office Duty (Branch Geofence)'
        date_range = _format_date_range(schedule.start_date, schedule.end_date)
        actor_name = (actor.full_name or actor.email) if actor else 'Admin'
        note_part = f" Note: {schedule.notes.strip()}" if (schedule.notes or '').strip() else ''

        if action == 'created':
            title = f"{'Field' if schedule.duty_mode == 'FIELD_STAFF' else 'Office'} Duty Scheduled ({date_range})"
            message = (
                f"{actor_name} scheduled you for {mode_label} from {date_range}. "
                f"Your check-in/check-out mode and permissions will update automatically for these dates.{note_part}"
            )
        elif action == 'updated':
            title = f"Duty Schedule Updated ({date_range})"
            message = (
                f"{actor_name} updated your schedule to {mode_label} ({date_range}).{note_part}"
            )
        else:
            title = f"Duty Schedule Cancelled ({date_range})"
            message = (
                f"{actor_name} cancelled your {mode_label} schedule for {date_range}. "
                "Your regular attendance mode applies."
            )

        Notification.objects.create(
            company=schedule.company,
            user=schedule.employee,
            title=title[:255],
            message=message,
            notification_type='SYSTEM',
            entity_type='duty_schedule',
            entity_id=str(schedule.id),
        )
    except Exception:
        pass


class DutyScheduleListCreateView(views.APIView):
    def get_permissions(self):
        if self.request.method == 'POST':
            return [require_permission('attendance.schedule_duty')()]
        return [IsAuthenticated()]

    def get(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response([])

        can_manage = (
            getattr(user, 'is_super_admin', False)
            or getattr(user, 'is_company_admin', False)
            or getattr(user, 'role', '') == 'MANAGER'
            or user.has_permission('attendance.schedule_duty')
            or user.has_permission('attendance.view_team')
        )

        qs = DutySchedule.objects.filter(company=company).select_related(
            'employee', 'employee__branch', 'employee__employee_profile__department',
            'created_by', 'cancelled_by',
        )
        if not can_manage:
            qs = qs.filter(employee=user)

        employee_id = (request.query_params.get('employee_id') or '').strip()
        if employee_id and employee_id.upper() != 'ALL':
            qs = qs.filter(employee_id=employee_id)

        branch_id = (request.query_params.get('branch_id') or '').strip()
        if branch_id and branch_id.upper() != 'ALL':
            qs = qs.filter(employee__branch_id=branch_id)

        duty_mode = (request.query_params.get('duty_mode') or '').strip().upper()
        if duty_mode in ('FIELD_STAFF', 'GEOFENCE'):
            qs = qs.filter(duty_mode=duty_mode)

        state = (request.query_params.get('state') or '').strip().upper()
        from apps.accounts.region_utils import get_company_local_date
        today = get_company_local_date(company)
        if state == 'ACTIVE':
            qs = qs.filter(status='SCHEDULED', start_date__lte=today, end_date__gte=today)
        elif state == 'UPCOMING':
            qs = qs.filter(status='SCHEDULED', start_date__gt=today)
        elif state == 'COMPLETED':
            qs = qs.filter(status='SCHEDULED', end_date__lt=today)
        elif state == 'CANCELLED':
            qs = qs.filter(status='CANCELLED')

        schedules = list(qs.order_by('-start_date', '-created_at')[:300])
        return Response(DutyScheduleSerializer(schedules, many=True).data)

    def post(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response({"error": "No company associated with user."}, status=status.HTTP_400_BAD_REQUEST)

        emp_ids = request.data.get('employee_ids')
        if not emp_ids:
            single_id = request.data.get('employee_id') or request.data.get('employee')
            emp_ids = [single_id] if single_id else []
        if not isinstance(emp_ids, list) or not emp_ids:
            return Response({"error": "Please select at least one employee."}, status=status.HTTP_400_BAD_REQUEST)

        duty_mode = str(request.data.get('duty_mode') or 'FIELD_STAFF').strip().upper()
        if duty_mode not in ('FIELD_STAFF', 'GEOFENCE'):
            return Response({"error": "Invalid duty_mode. Must be FIELD_STAFF or GEOFENCE."}, status=status.HTTP_400_BAD_REQUEST)

        raw_start = str(request.data.get('start_date') or '').strip()
        raw_end = str(request.data.get('end_date') or '').strip()
        try:
            start_date = datetime.strptime(raw_start, '%Y-%m-%d').date()
            end_date = datetime.strptime(raw_end, '%Y-%m-%d').date()
        except ValueError:
            return Response({"error": "Valid start_date and end_date (YYYY-MM-DD) are required."}, status=status.HTTP_400_BAD_REQUEST)

        if end_date < start_date:
            return Response({"error": "End date cannot be earlier than start date."}, status=status.HTTP_400_BAD_REQUEST)

        extra_permissions = request.data.get('extra_permissions') or []
        if not isinstance(extra_permissions, list):
            extra_permissions = []
        extra_permissions = [str(p).strip() for p in extra_permissions if str(p).strip()]
        notes = str(request.data.get('notes') or '').strip()

        employees = list(User.objects.filter(id__in=emp_ids, company=company, is_active=True))
        if not employees:
            return Response({"error": "No valid active employees found."}, status=status.HTTP_400_BAD_REQUEST)

        # Check for overlapping active schedules
        conflicts = []
        for emp in employees:
            overlap = DutySchedule.objects.filter(
                company=company,
                employee=emp,
                status='SCHEDULED',
                start_date__lte=end_date,
                end_date__gte=start_date,
            ).first()
            if overlap:
                conflicts.append(
                    f"{emp.full_name or emp.email} already has a schedule "
                    f"({_format_date_range(overlap.start_date, overlap.end_date)})"
                )
        if conflicts:
            return Response(
                {"error": "Schedule overlap detected: " + "; ".join(conflicts)},
                status=status.HTTP_400_BAD_REQUEST,
            )

        created_schedules = []
        with transaction.atomic():
            for emp in employees:
                sched = DutySchedule.objects.create(
                    company=company,
                    employee=emp,
                    created_by=user,
                    duty_mode=duty_mode,
                    start_date=start_date,
                    end_date=end_date,
                    extra_permissions=extra_permissions,
                    notes=notes,
                    status='SCHEDULED',
                )
                created_schedules.append(sched)

        for sched in created_schedules:
            _notify_duty_schedule(sched, action='created', actor=user)

        return Response(
            {
                "message": f"Duty scheduled for {len(created_schedules)} employee(s).",
                "schedules": DutyScheduleSerializer(created_schedules, many=True).data,
            },
            status=status.HTTP_201_CREATED,
        )


class DutyScheduleDetailView(views.APIView):
    permission_classes = [require_permission('attendance.schedule_duty')]

    def _get_schedule(self, request, pk):
        company = request.user.company
        if not company:
            return None
        return DutySchedule.objects.filter(id=pk, company=company).select_related('employee').first()

    def patch(self, request, pk):
        sched = self._get_schedule(request, pk)
        if not sched:
            return Response({"error": "Duty schedule not found."}, status=status.HTTP_404_NOT_FOUND)
        if sched.status == 'CANCELLED':
            return Response({"error": "Cannot edit a cancelled schedule."}, status=status.HTTP_400_BAD_REQUEST)

        start_date = sched.start_date
        end_date = sched.end_date
        if 'start_date' in request.data:
            try:
                start_date = datetime.strptime(str(request.data['start_date']).strip(), '%Y-%m-%d').date()
            except ValueError:
                return Response({"error": "Invalid start_date format."}, status=status.HTTP_400_BAD_REQUEST)
        if 'end_date' in request.data:
            try:
                end_date = datetime.strptime(str(request.data['end_date']).strip(), '%Y-%m-%d').date()
            except ValueError:
                return Response({"error": "Invalid end_date format."}, status=status.HTTP_400_BAD_REQUEST)
        if end_date < start_date:
            return Response({"error": "End date cannot be earlier than start date."}, status=status.HTTP_400_BAD_REQUEST)

        overlap = DutySchedule.objects.filter(
            company=sched.company,
            employee=sched.employee,
            status='SCHEDULED',
            start_date__lte=end_date,
            end_date__gte=start_date,
        ).exclude(id=sched.id).first()
        if overlap:
            return Response(
                {
                    "error": (
                        f"Overlaps with existing schedule for {sched.employee.full_name} "
                        f"({_format_date_range(overlap.start_date, overlap.end_date)})."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        sched.start_date = start_date
        sched.end_date = end_date
        if 'duty_mode' in request.data:
            mode = str(request.data['duty_mode']).strip().upper()
            if mode in ('FIELD_STAFF', 'GEOFENCE'):
                sched.duty_mode = mode
        if 'extra_permissions' in request.data and isinstance(request.data['extra_permissions'], list):
            sched.extra_permissions = [str(p).strip() for p in request.data['extra_permissions'] if str(p).strip()]
        if 'notes' in request.data:
            sched.notes = str(request.data['notes'] or '').strip()
        sched.save()

        _notify_duty_schedule(sched, action='updated', actor=request.user)
        return Response(DutyScheduleSerializer(sched).data)

    def delete(self, request, pk):
        sched = self._get_schedule(request, pk)
        if not sched:
            return Response({"error": "Duty schedule not found."}, status=status.HTTP_404_NOT_FOUND)
        sched.delete()
        return Response({"message": "Duty schedule deleted."})


class DutyScheduleCancelView(views.APIView):
    permission_classes = [require_permission('attendance.schedule_duty')]

    def post(self, request, pk):
        company = request.user.company
        sched = DutySchedule.objects.filter(id=pk, company=company).select_related('employee').first()
        if not sched:
            return Response({"error": "Duty schedule not found."}, status=status.HTTP_404_NOT_FOUND)
        if sched.status == 'CANCELLED':
            return Response({"error": "Schedule is already cancelled."}, status=status.HTTP_400_BAD_REQUEST)

        sched.status = 'CANCELLED'
        sched.cancelled_by = request.user
        sched.cancelled_at = timezone.now()
        sched.save(update_fields=['status', 'cancelled_by', 'cancelled_at'])

        _notify_duty_schedule(sched, action='cancelled', actor=request.user)
        return Response(DutyScheduleSerializer(sched).data)


class MyDutySchedulesView(views.APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        company = user.company
        if not company:
            return Response({"active": None, "upcoming": []})
        from apps.accounts.region_utils import get_company_local_date
        today = get_company_local_date(company)
        active = (
            DutySchedule.objects.filter(
                company=company,
                employee=user,
                status='SCHEDULED',
                start_date__lte=today,
                end_date__gte=today,
            )
            .select_related('employee', 'created_by')
            .order_by('-created_at')
            .first()
        )
        upcoming = list(
            DutySchedule.objects.filter(
                company=company,
                employee=user,
                status='SCHEDULED',
                start_date__gt=today,
            )
            .select_related('employee', 'created_by')
            .order_by('start_date')[:5]
        )
        return Response({
            "active": DutyScheduleSerializer(active).data if active else None,
            "upcoming": DutyScheduleSerializer(upcoming, many=True).data,
        })
