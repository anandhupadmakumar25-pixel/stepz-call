from datetime import timedelta
from django.db.models import Q
from django.utils import timezone
from rest_framework import status, views
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from apps.billing.models import Quotation, Invoice
from apps.callbacks.models import Callback
from apps.calls.models import CallAttempt, CallRecording
from apps.notifications.models import Notification


def _is_cleanup_admin(user):
    return bool(
        user
        and user.is_authenticated
        and (getattr(user, 'is_super_admin', False) or getattr(user, 'is_company_admin', False))
    )


def _get_cutoff(days):
    if days <= 0:
        return None
    return timezone.now() - timedelta(days=days)


def _scope_qs(qs, user):
    if getattr(user, 'is_super_admin', False) and not user.company_id:
        return qs
    return qs.filter(company=user.company)


def _eligible_querysets(user, days):
    cutoff = _get_cutoff(days)

    q_qs = _scope_qs(Quotation.objects.filter(is_deleted=True), user).select_related('deleted_by')
    if cutoff:
        q_qs = q_qs.filter(Q(deleted_at__lte=cutoff) | Q(deleted_at__isnull=True, updated_at__lte=cutoff))

    inv_qs = _scope_qs(Invoice.objects.filter(is_deleted=True), user).select_related('deleted_by')
    if cutoff:
        inv_qs = inv_qs.filter(Q(deleted_at__lte=cutoff) | Q(deleted_at__isnull=True, updated_at__lte=cutoff))

    cb_qs = _scope_qs(
        Callback.objects.filter(status__in=['COMPLETED', 'CANCELLED']),
        user,
    ).select_related('lead', 'assigned_employee')
    if cutoff:
        cb_qs = cb_qs.filter(Q(completed_at__lte=cutoff) | Q(completed_at__isnull=True, updated_at__lte=cutoff))

    call_qs = _scope_qs(CallAttempt.objects.all(), user).select_related('lead', 'employee')
    if cutoff:
        call_qs = call_qs.filter(created_at__lte=cutoff)

    rec_qs = _scope_qs(CallRecording.objects.all(), user).select_related('lead', 'employee')
    if cutoff:
        rec_qs = rec_qs.filter(created_at__lte=cutoff)

    notif_qs = _scope_qs(Notification.objects.filter(is_read=True), user)
    if cutoff:
        notif_qs = notif_qs.filter(created_at__lte=cutoff)

    return {
        'deleted_quotations': q_qs.order_by('-deleted_at', '-updated_at'),
        'deleted_invoices': inv_qs.order_by('-deleted_at', '-updated_at'),
        'completed_callbacks': cb_qs.order_by('-completed_at', '-updated_at'),
        'call_history': call_qs.order_by('-created_at'),
        'call_recordings': rec_qs.order_by('-created_at'),
        'read_notifications': notif_qs.order_by('-created_at'),
    }


class DataCleanupPreviewView(views.APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        if not _is_cleanup_admin(request.user):
            return Response(
                {"error": "Only Company Admin or Super Admin can access Data Cleanup."},
                status=status.HTTP_403_FORBIDDEN,
            )

        try:
            days = int(request.query_params.get('days', 30))
        except (TypeError, ValueError):
            days = 30
        if days < 0:
            days = 0

        qsets = _eligible_querysets(request.user, days)

        q_items = [
            {
                'id': str(q.id),
                'title': f"{q.quotation_number} • {q.customer_name}",
                'subtitle': f"{q.currency} {float(q.grand_total or 0):.2f} • Deleted by {q.deleted_by.full_name if q.deleted_by else 'Admin'}",
                'detail': q.delete_reason or '',
                'date': (q.deleted_at or q.updated_at).isoformat() if (q.deleted_at or q.updated_at) else '',
                'status': 'DELETED',
            }
            for q in qsets['deleted_quotations'][:200]
        ]

        cb_items = [
            {
                'id': str(cb.id),
                'title': cb.lead.full_name if cb.lead else 'Callback',
                'subtitle': f"Assigned: {cb.assigned_employee.full_name if cb.assigned_employee else '-'} • {cb.status}",
                'detail': cb.completion_notes or cb.initial_notes or '',
                'date': (cb.completed_at or cb.updated_at).isoformat() if (cb.completed_at or cb.updated_at) else '',
                'status': cb.status,
            }
            for cb in qsets['completed_callbacks'][:200]
        ]

        call_items = [
            {
                'id': str(c.id),
                'title': c.lead.full_name if c.lead else 'Call Log',
                'subtitle': f"By {c.employee.full_name if c.employee else '-'} • {c.outcome} • {c.duration_seconds}s",
                'detail': c.notes or '',
                'date': c.created_at.isoformat() if c.created_at else '',
                'status': c.outcome,
            }
            for c in qsets['call_history'][:200]
        ]

        total_rec_bytes = 0
        rec_items = []
        for r in qsets['call_recordings'][:200]:
            fsize = int(r.file_size_bytes or 0)
            total_rec_bytes += fsize
            kb = round(fsize / 1024.0, 1) if fsize > 0 else 0
            rec_items.append({
                'id': str(r.id),
                'title': r.lead.full_name if r.lead else 'Call Recording',
                'subtitle': f"By {r.employee.full_name if r.employee else '-'} • {r.duration_seconds}s • {kb} KB",
                'detail': r.notes or (r.audio_file.name if r.audio_file else ''),
                'date': r.created_at.isoformat() if r.created_at else '',
                'status': r.source,
                'file_size_bytes': fsize,
            })

        notif_items = [
            {
                'id': str(n.id),
                'title': n.title or 'Notification',
                'subtitle': n.notification_type or 'INFO',
                'detail': n.message or '',
                'date': n.created_at.isoformat() if n.created_at else '',
                'status': 'READ',
            }
            for n in qsets['read_notifications'][:200]
        ]

        inv_items = [
            {
                'id': str(inv.id),
                'title': f"{inv.invoice_number} • {inv.customer_name}",
                'subtitle': f"{inv.currency} {float(inv.grand_total or 0):.2f} • {inv.payment_status} • Deleted by {inv.deleted_by.full_name if inv.deleted_by else 'Admin'}",
                'detail': inv.delete_reason or '',
                'date': (inv.deleted_at or inv.updated_at).isoformat() if (inv.deleted_at or inv.updated_at) else '',
                'status': 'DELETED',
            }
            for inv in qsets['deleted_invoices'][:200]
        ]

        counts = {
            'deleted_quotations': qsets['deleted_quotations'].count(),
            'deleted_invoices': qsets['deleted_invoices'].count(),
            'completed_callbacks': qsets['completed_callbacks'].count(),
            'call_history': qsets['call_history'].count(),
            'call_recordings': qsets['call_recordings'].count(),
            'read_notifications': qsets['read_notifications'].count(),
        }

        return Response({
            'days': days,
            'counts': counts,
            'total_items': sum(counts.values()),
            'total_recording_bytes': total_rec_bytes,
            'items': {
                'deleted_quotations': q_items,
                'deleted_invoices': inv_items,
                'completed_callbacks': cb_items,
                'call_history': call_items,
                'call_recordings': rec_items,
                'read_notifications': notif_items,
            },
        })


class DataCleanupDeleteView(views.APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        if not _is_cleanup_admin(request.user):
            return Response(
                {"error": "Only Company Admin or Super Admin can permanently delete records."},
                status=status.HTTP_403_FORBIDDEN,
            )

        try:
            days = int(request.data.get('days', 30))
        except (TypeError, ValueError):
            days = 30
        if days < 0:
            days = 0

        qsets = _eligible_querysets(request.user, days)
        selected_ids_map = request.data.get('selected_ids')
        bulk_categories = request.data.get('categories')

        deleted_counts = {}

        if isinstance(selected_ids_map, dict) and selected_ids_map:
            for key, id_list in selected_ids_map.items():
                if key not in qsets or not isinstance(id_list, list) or not id_list:
                    continue
                target_qs = qsets[key].filter(id__in=id_list)
                if key == 'call_recordings':
                    for rec in target_qs:
                        try:
                            if rec.audio_file:
                                rec.audio_file.delete(save=False)
                        except Exception:
                            pass
                count = target_qs.count()
                target_qs.delete()
                deleted_counts[key] = count
        elif isinstance(bulk_categories, list) and bulk_categories:
            for key in bulk_categories:
                if key not in qsets:
                    continue
                target_qs = qsets[key]
                if key == 'call_recordings':
                    for rec in target_qs:
                        try:
                            if rec.audio_file:
                                rec.audio_file.delete(save=False)
                        except Exception:
                            pass
                count = target_qs.count()
                target_qs.delete()
                deleted_counts[key] = count
        else:
            return Response(
                {"error": "Please select at least one item or category to permanently delete."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        return Response({
            'message': 'Selected records permanently deleted.',
            'deleted_counts': deleted_counts,
            'total_deleted': sum(deleted_counts.values()),
        })
