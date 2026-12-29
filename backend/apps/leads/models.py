import uuid
from django.db import models
from django.conf import settings
from apps.core.models import TenantModel, TimeStampedModel

class PermanentPhoneNumberRegistry(TimeStampedModel):
    """
    Mandatory invariant of the product:
    A normalized phone number may be assigned only once within the lifetime of a company's records.
    Scoped per company. Survives active lead deletion or archiving.
    """
    company = models.ForeignKey(
        'companies.Company',
        on_delete=models.CASCADE,
        related_name='permanent_phone_registry',
        db_index=True
    )
    normalized_phone = models.CharField(max_length=32, db_index=True)
    first_assigned_at = models.DateTimeField(auto_now_add=True)
    first_assigned_to = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='+'
    )
    original_lead_id = models.CharField(max_length=64, blank=True)
    notes = models.TextField(blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=['company', 'normalized_phone'],
                name='unique_company_normalized_phone'
            )
        ]
        verbose_name = 'Permanent Phone Number Registry Entry'
        verbose_name_plural = 'Permanent Phone Number Registry'
        ordering = ['-first_assigned_at']

    def __str__(self):
        return f"{self.normalized_phone} (Company: {self.company.name})"

class ImportBatch(TenantModel):
    STATUS_CHOICES = [
        ('PENDING', 'Pending Preview'),
        ('CONFIRMED', 'Confirmed & Imported'),
        ('FAILED', 'Failed'),
        ('CANCELLED', 'Cancelled'),
    ]

    uploaded_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        on_delete=models.SET_NULL,
        related_name='import_batches'
    )
    file_name = models.CharField(max_length=255)
    total_rows = models.PositiveIntegerField(default=0)
    valid_new_count = models.PositiveIntegerField(default=0)
    duplicate_in_file_count = models.PositiveIntegerField(default=0)
    previously_registered_count = models.PositiveIntegerField(default=0)
    permanently_blocked_count = models.PositiveIntegerField(default=0)
    invalid_rows_count = models.PositiveIntegerField(default=0)
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='PENDING', db_index=True)
    staging_data = models.JSONField(default=list, blank=True)

    class Meta:
        ordering = ['-created_at']

    def __str__(self):
        return f"Import {self.file_name} ({self.status}) - {self.total_rows} rows"

class ImportRowError(TimeStampedModel):
    ERROR_TYPES = [
        ('DUPLICATE_IN_FILE', 'Duplicate In Uploaded File'),
        ('PERMANENTLY_BLOCKED', 'Permanently Blocked / Previously Assigned in Company'),
        ('EXISTING_IN_DB', 'Already Exists as Active/Unassigned Lead'),
        ('INVALID_NUMBER', 'Invalid Phone Number Format'),
        ('MISSING_REQUIRED', 'Missing Required Field'),
    ]

    import_batch = models.ForeignKey(
        ImportBatch,
        on_delete=models.CASCADE,
        related_name='row_errors'
    )
    row_number = models.PositiveIntegerField()
    raw_name = models.CharField(max_length=255, blank=True)
    raw_phone = models.CharField(max_length=64, blank=True)
    error_type = models.CharField(max_length=32, choices=ERROR_TYPES)
    details = models.TextField()

    class Meta:
        ordering = ['row_number']

    def __str__(self):
        return f"Row {self.row_number}: {self.error_type} - {self.details}"

class Branch(TenantModel):
    """
    Dynamic company branch entity (e.g. 'Main Branch', 'Branch X', 'Branch Y').
    """
    name = models.CharField(max_length=150)
    code = models.CharField(max_length=50, blank=True)
    address = models.CharField(max_length=255, blank=True)
    logo = models.TextField(blank=True, default='')
    latitude = models.DecimalField(max_digits=10, decimal_places=7, null=True, blank=True)
    longitude = models.DecimalField(max_digits=10, decimal_places=7, null=True, blank=True)
    radius_meters = models.PositiveIntegerField(default=100)
    geofence_enabled = models.BooleanField(default=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ['name']
        constraints = [
            models.UniqueConstraint(
                fields=['company', 'name'],
                name='unique_company_branch_name'
            )
        ]

    def __str__(self):
        return f"{self.name} ({self.company.name})"

class LeadCategory(TenantModel):
    """
    Dynamic lead category entity (e.g. 'Academy', 'Client', 'Customer', 'Corporate').
    """
    name = models.CharField(max_length=150)
    color_code = models.CharField(max_length=20, default='#6366F1', blank=True)
    description = models.CharField(max_length=255, blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ['name']
        constraints = [
            models.UniqueConstraint(
                fields=['company', 'name'],
                name='unique_company_category_name'
            )
        ]

    def __str__(self):
        return f"{self.name} ({self.company.name})"

class CallingTask(TenantModel):
    """
    Structured calling task created by Admin to assign batches of leads to an employee/telecaller
    with target deadlines, branch, category, priorities, and script instructions.
    """
    PRIORITY_CHOICES = [
        ('LOW', 'Low'),
        ('MEDIUM', 'Medium'),
        ('HIGH', 'High'),
        ('URGENT', 'Urgent'),
    ]
    STATUS_CHOICES = [
        ('PENDING', 'Pending'),
        ('IN_PROGRESS', 'In Progress'),
        ('COMPLETED', 'Completed'),
        ('CANCELLED', 'Cancelled'),
    ]
    TASK_TYPE_CHOICES = [
        ('GENERAL', 'General'),
        ('CALLING', 'Calling'),
        ('FIELD_VISIT', 'Field Visit'),
        ('FOLLOW_UP', 'Follow-Up'),
        ('SUPPORT', 'Support'),
        ('ADMIN_WORK', 'Admin Work'),
    ]

    title = models.CharField(max_length=255)
    description = models.TextField(blank=True)
    task_type = models.CharField(max_length=30, choices=TASK_TYPE_CHOICES, default='GENERAL')
    target_role = models.CharField(max_length=100, blank=True, default='')
    branch = models.ForeignKey(
        Branch,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='tasks'
    )
    category = models.ForeignKey(
        LeadCategory,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='tasks'
    )
    assigned_to = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='assigned_tasks'
    )
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='created_tasks'
    )
    priority = models.CharField(max_length=20, choices=PRIORITY_CHOICES, default='MEDIUM')
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='PENDING', db_index=True)
    due_date = models.DateField(null=True, blank=True)
    completion_report = models.TextField(blank=True, default='')
    report_submitted_at = models.DateTimeField(null=True, blank=True)
    target_count = models.PositiveIntegerField(default=0)

    class Meta:
        ordering = ['-created_at']

    def __str__(self):
        return f"{self.title} -> {self.assigned_to.email} ({self.status})"

class Lead(TenantModel):
    STATUS_CHOICES = [
        ('UNASSIGNED', 'Unassigned'),
        ('ASSIGNED', 'Assigned'),
        ('IN_PROGRESS', 'In Progress'),
        ('CALLBACK_REQUESTED', 'Callback Requested'),
        ('INTERESTED', 'Interested'),
        ('NOT_INTERESTED', 'Not Interested'),
        ('BUSY', 'Busy'),
        ('NO_ANSWER', 'No Answer'),
        ('COMPLETED', 'Converted / Won'),
        ('BLOCKED', 'Permanently Blocked'),
    ]

    branch = models.ForeignKey(
        Branch,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='leads'
    )
    category = models.ForeignKey(
        LeadCategory,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='leads'
    )
    task = models.ForeignKey(
        CallingTask,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='leads'
    )
    first_name = models.CharField(max_length=128, blank=True, default='')
    last_name = models.CharField(max_length=128, blank=True)
    raw_phone = models.CharField(max_length=32)
    normalized_phone = models.CharField(max_length=32, db_index=True)
    secondary_phone = models.CharField(max_length=32, blank=True, default='')
    business_name = models.CharField(max_length=255, blank=True, default='')
    email = models.EmailField(blank=True)
    city = models.CharField(max_length=100, blank=True)
    state = models.CharField(max_length=100, blank=True)
    source = models.CharField(max_length=100, blank=True, default='MANUAL')
    import_batch = models.ForeignKey(
        ImportBatch,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='leads'
    )
    status = models.CharField(max_length=30, choices=STATUS_CHOICES, default='UNASSIGNED', db_index=True)
    assigned_to = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='assigned_leads'
    )
    assigned_at = models.DateTimeField(null=True, blank=True)
    is_assigned_ever = models.BooleanField(default=False, db_index=True)
    custom_fields = models.JSONField(default=dict, blank=True)

    class Meta:
        ordering = ['-created_at']

    def __str__(self):
        return f"{self.full_name} ({self.normalized_phone}) - {self.status}"

    @property
    def full_name(self):
        name = f"{self.first_name} {self.last_name}".strip()
        return name if name else (self.raw_phone or "Unnamed Lead")

class LeadAssignmentHistory(TenantModel):
    METHOD_CHOICES = [
        ('EQUAL', 'Equal Distribution'),
        ('PERCENTAGE', 'Percentage Split'),
        ('CUSTOM', 'Custom Count Allocation'),
        ('MANUAL', 'Manual Single Assignment'),
    ]

    lead = models.ForeignKey(
        Lead,
        on_delete=models.CASCADE,
        related_name='assignment_history'
    )
    assigned_to = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='received_assignments'
    )
    assigned_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        on_delete=models.SET_NULL,
        related_name='made_assignments'
    )
    assignment_method = models.CharField(max_length=20, choices=METHOD_CHOICES, default='MANUAL')
    notes = models.TextField(blank=True)

    class Meta:
        ordering = ['-created_at']

    def __str__(self):
        return f"Lead {self.lead_id} assigned to {self.assigned_to.email} by {self.assignment_method}"


class Customer(TenantModel):
    """
    Active customer promoted from a Converted/Won (COMPLETED) Lead
    or created directly for repeat billing and dealings history tracking.
    """
    source_lead = models.OneToOneField(
        Lead,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='customer_profile',
    )
    branch = models.ForeignKey(
        Branch,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='customers',
    )
    account_manager = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='managed_customers',
    )
    name = models.CharField(max_length=255)
    business_name = models.CharField(max_length=255, blank=True, default='')
    phone = models.CharField(max_length=32, db_index=True)
    normalized_phone = models.CharField(max_length=32, blank=True, default='', db_index=True)
    secondary_phone = models.CharField(max_length=32, blank=True, default='')
    email = models.EmailField(blank=True, default='')
    address = models.TextField(blank=True, default='')
    city = models.CharField(max_length=100, blank=True, default='')
    state = models.CharField(max_length=100, blank=True, default='')
    gstin_trn = models.CharField(max_length=64, blank=True, default='')
    client_code = models.CharField(max_length=64, blank=True, default='')
    notes = models.TextField(blank=True, default='')
    is_active = models.BooleanField(default=True, db_index=True)
    converted_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-converted_at', '-created_at']

    def __str__(self):
        label = f"{self.business_name} - {self.name}" if self.business_name else self.name
        return f"{label} ({self.phone})"


class DailyWorkReport(TenantModel):
    """
    Daily work update / EOD report submitted by any employee.
    Can be linked to an assigned CallingTask OR logged as 'Other / General Work'
    when no task is assigned.
    """
    STATUS_CHOICES = [
        ('COMPLETED', 'Completed'),
        ('IN_PROGRESS', 'In Progress'),
        ('BLOCKED', 'Blocked / Pending'),
    ]

    employee = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='daily_work_reports',
        db_index=True,
    )
    task = models.ForeignKey(
        CallingTask,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name='work_reports',
    )
    work_date = models.DateField(db_index=True)
    work_title = models.CharField(max_length=255, blank=True, default='')
    summary = models.TextField()
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='COMPLETED', db_index=True)
    is_private = models.BooleanField(default=False, db_index=True)
    manager_note = models.TextField(blank=True, default='')

    class Meta:
        ordering = ['-work_date', '-created_at']

    def __str__(self):
        return f"{self.employee.email} - {self.work_date} ({self.work_title or 'General Work'})"
