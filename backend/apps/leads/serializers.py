from rest_framework import serializers
from apps.leads.models import (
    Lead,
    Branch,
    LeadCategory,
    CallingTask,
    ImportBatch,
    ImportRowError,
    PermanentPhoneNumberRegistry,
    LeadAssignmentHistory,
    Customer,
)

class BranchSerializer(serializers.ModelSerializer):
    lead_count = serializers.SerializerMethodField()
    employee_count = serializers.SerializerMethodField()
    effective_logo = serializers.SerializerMethodField()

    class Meta:
        model = Branch
        fields = [
            'id', 'name', 'code', 'address', 'logo', 'effective_logo',
            'latitude', 'longitude', 'radius_meters', 'geofence_enabled',
            'is_active', 'lead_count', 'employee_count', 'created_at'
        ]
        read_only_fields = ['id', 'created_at', 'lead_count', 'employee_count', 'effective_logo']

    def get_lead_count(self, obj):
        return obj.leads.count()

    def get_employee_count(self, obj):
        return obj.employees.count()

    def get_effective_logo(self, obj):
        if obj.logo:
            return obj.logo
        return obj.company.logo if obj.company else ''

class LeadCategorySerializer(serializers.ModelSerializer):
    lead_count = serializers.SerializerMethodField()

    class Meta:
        model = LeadCategory
        fields = ['id', 'name', 'color_code', 'description', 'is_active', 'lead_count', 'created_at']
        read_only_fields = ['id', 'created_at', 'lead_count']

    def get_lead_count(self, obj):
        return obj.leads.count()

class CallingTaskSerializer(serializers.ModelSerializer):
    branch_name = serializers.CharField(source='branch.name', read_only=True)
    category_name = serializers.CharField(source='category.name', read_only=True)
    category_color = serializers.CharField(source='category.color_code', read_only=True)
    assigned_to_name = serializers.CharField(source='assigned_to.full_name', read_only=True)
    assigned_to_role = serializers.SerializerMethodField()
    created_by_name = serializers.CharField(source='created_by.full_name', read_only=True)
    total_leads_count = serializers.SerializerMethodField()
    completed_leads_count = serializers.SerializerMethodField()
    in_progress_leads_count = serializers.SerializerMethodField()
    progress_percent = serializers.SerializerMethodField()

    class Meta:
        model = CallingTask
        fields = [
            'id', 'title', 'description', 'task_type', 'target_role',
            'branch', 'branch_name', 'category', 'category_name', 'category_color',
            'assigned_to', 'assigned_to_name', 'assigned_to_role',
            'created_by', 'created_by_name',
            'priority', 'status', 'due_date', 'target_count',
            'completion_report', 'report_submitted_at',
            'total_leads_count', 'completed_leads_count', 'in_progress_leads_count',
            'progress_percent', 'created_at', 'updated_at'
        ]
        read_only_fields = ['id', 'created_at', 'updated_at', 'report_submitted_at']

    def get_assigned_to_role(self, obj):
        if obj.target_role:
            return obj.target_role
        u = obj.assigned_to
        if not u:
            return ''
        profile = getattr(u, 'employee_profile', None)
        if profile and getattr(profile, 'custom_role', None):
            return profile.custom_role.name
        return u.role or ''

    def get_total_leads_count(self, obj):
        return obj.leads.count()

    def get_completed_leads_count(self, obj):
        return obj.leads.filter(status__in=['COMPLETED', 'QUALIFIED', 'NOT_INTERESTED']).count()

    def get_in_progress_leads_count(self, obj):
        return obj.leads.filter(status__in=['IN_PROGRESS', 'CALLBACK_REQUESTED', 'BUSY', 'NO_ANSWER']).count()

    def get_progress_percent(self, obj):
        total = obj.leads.count()
        if total == 0:
            if obj.status == 'COMPLETED':
                return 100
            if obj.status == 'IN_PROGRESS':
                return 50
            return 0
        done = obj.leads.filter(status__in=['COMPLETED', 'INTERESTED', 'NOT_INTERESTED']).count()
        return round((done / total) * 100, 1)

class LeadSerializer(serializers.ModelSerializer):
    first_name = serializers.CharField(required=False, allow_blank=True, default='')
    raw_phone = serializers.CharField(required=True)
    assigned_to_name = serializers.CharField(source='assigned_to.full_name', read_only=True)
    branch_name = serializers.CharField(source='branch.name', read_only=True)
    category_name = serializers.CharField(source='category.name', read_only=True)
    category_color = serializers.CharField(source='category.color_code', read_only=True)
    task_title = serializers.CharField(source='task.title', read_only=True)
    full_name = serializers.CharField(read_only=True)
    notes = serializers.SerializerMethodField()

    class Meta:
        model = Lead
        fields = [
            'id', 'first_name', 'last_name', 'full_name', 'raw_phone', 'normalized_phone',
            'secondary_phone', 'business_name',
            'email', 'city', 'state', 'source', 'status', 'branch', 'branch_name',
            'category', 'category_name', 'category_color', 'task', 'task_title',
            'assigned_to', 'assigned_to_name', 'notes',
            'assigned_at', 'is_assigned_ever', 'custom_fields', 'created_at', 'updated_at'
        ]
        read_only_fields = ['id', 'normalized_phone', 'assigned_at', 'is_assigned_ever', 'created_at', 'updated_at']

    def get_notes(self, obj):
        return (obj.custom_fields or {}).get('notes', '')

class LeadDetailSerializer(LeadSerializer):
    call_attempts_count = serializers.SerializerMethodField()
    callbacks_count = serializers.SerializerMethodField()

    class Meta(LeadSerializer.Meta):
        fields = LeadSerializer.Meta.fields + ['call_attempts_count', 'callbacks_count']

    def get_call_attempts_count(self, obj):
        return obj.call_attempts.count()

    def get_callbacks_count(self, obj):
        return obj.callbacks.count()

class ImportRowErrorSerializer(serializers.ModelSerializer):
    class Meta:
        model = ImportRowError
        fields = ['id', 'row_number', 'raw_name', 'raw_phone', 'error_type', 'details']

class ImportBatchSerializer(serializers.ModelSerializer):
    uploaded_by_name = serializers.CharField(source='uploaded_by.full_name', read_only=True)
    row_errors = ImportRowErrorSerializer(many=True, read_only=True)

    class Meta:
        model = ImportBatch
        fields = [
            'id', 'file_name', 'total_rows', 'valid_new_count', 'duplicate_in_file_count',
            'previously_registered_count', 'permanently_blocked_count', 'invalid_rows_count',
            'status', 'uploaded_by', 'uploaded_by_name', 'staging_data', 'row_errors', 'created_at'
        ]
        read_only_fields = ['id', 'created_at']

class PermanentPhoneNumberRegistrySerializer(serializers.ModelSerializer):
    first_assigned_to_name = serializers.CharField(source='first_assigned_to.full_name', read_only=True)

    class Meta:
        model = PermanentPhoneNumberRegistry
        fields = [
            'id', 'normalized_phone', 'first_assigned_at', 'first_assigned_to',
            'first_assigned_to_name', 'original_lead_id', 'notes'
        ]

class BulkAssignSerializer(serializers.Serializer):
    lead_ids = serializers.ListField(child=serializers.UUIDField(), required=True)
    method = serializers.ChoiceField(choices=['EQUAL', 'PERCENTAGE', 'CUSTOM'], default='EQUAL')
    allocations = serializers.ListField(
        child=serializers.DictField(),
        required=True,
        help_text="List of {employee_id: uuid, percentage: float, count: int}"
    )


class CustomerSerializer(serializers.ModelSerializer):
    branch_name = serializers.CharField(source='branch.name', read_only=True, default='')
    account_manager_name = serializers.CharField(source='account_manager.full_name', read_only=True, default='')
    quotations_count = serializers.SerializerMethodField()
    invoices_count = serializers.SerializerMethodField()
    total_invoiced = serializers.SerializerMethodField()
    total_paid = serializers.SerializerMethodField()
    balance_due = serializers.SerializerMethodField()

    class Meta:
        model = Customer
        fields = [
            'id', 'source_lead', 'branch', 'branch_name', 'account_manager', 'account_manager_name',
            'name', 'business_name', 'phone', 'normalized_phone', 'secondary_phone',
            'email', 'address', 'city', 'state', 'gstin_trn', 'client_code', 'notes',
            'is_active', 'converted_at', 'created_at', 'updated_at',
            'quotations_count', 'invoices_count', 'total_invoiced', 'total_paid', 'balance_due',
        ]
        read_only_fields = [
            'id', 'source_lead', 'normalized_phone', 'branch_name', 'account_manager_name',
            'converted_at', 'created_at', 'updated_at',
        ]

    def get_quotations_count(self, obj):
        return obj.quotations.filter(is_deleted=False).count()

    def get_invoices_count(self, obj):
        return obj.invoices.exclude(payment_status='CANCELLED').count()

    def _sum_invoices_fx(self, obj, prop_name):
        from apps.billing.fx_utils import convert_amount, get_fx_rates
        target_currency = self.context.get('target_currency') or (obj.company.currency if obj.company else 'INR') or 'INR'
        rates = self.context.get('fx_rates') or get_fx_rates()
        total = 0.0
        for inv in obj.invoices.exclude(payment_status='CANCELLED'):
            amt = float(getattr(inv, prop_name, 0) or 0)
            curr = (inv.currency or target_currency).strip().upper()
            total += convert_amount(amt, curr, target_currency, rates)
        return round(total, 2)

    def get_total_invoiced(self, obj):
        return self._sum_invoices_fx(obj, 'net_invoiced')

    def get_total_paid(self, obj):
        return self._sum_invoices_fx(obj, 'net_collected')

    def get_balance_due(self, obj):
        return self._sum_invoices_fx(obj, 'balance_due')
