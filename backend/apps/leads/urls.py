from django.urls import path
from apps.leads.views import (
    LeadListCreateView,
    LeadDetailView,
    BranchListCreateView,
    BranchDetailView,
    LeadCategoryListCreateView,
    LeadCategoryDetailView,
    LeadImportUploadView,
    LeadImportConfirmView,
    ImportBatchListView,
    LeadBulkAssignView,
    LeadReassignView,
    PermanentRegistryListView,
    CallingTaskListCreateView,
    CallingTaskDetailView,
    CustomerListCreateView,
    CustomerDetailView,
)
from apps.leads.views_work_reports import (
    DailyWorkReportListCreateView,
    DailyWorkReportDetailView,
)

urlpatterns = [
    path('', LeadListCreateView.as_view(), name='lead_list_create'),
    path('<uuid:pk>/', LeadDetailView.as_view(), name='lead_detail'),
    path('branches/', BranchListCreateView.as_view(), name='branch_list_create'),
    path('branches/<uuid:pk>/', BranchDetailView.as_view(), name='branch_detail'),
    path('categories/', LeadCategoryListCreateView.as_view(), name='category_list_create'),
    path('categories/<uuid:pk>/', LeadCategoryDetailView.as_view(), name='category_detail'),
    path('tasks/', CallingTaskListCreateView.as_view(), name='calling_task_list_create'),
    path('tasks/<uuid:pk>/', CallingTaskDetailView.as_view(), name='calling_task_detail'),
    path('daily-work-reports/', DailyWorkReportListCreateView.as_view(), name='daily_work_report_list_create'),
    path('daily-work-reports/<uuid:pk>/', DailyWorkReportDetailView.as_view(), name='daily_work_report_detail'),
    path('import/upload/', LeadImportUploadView.as_view(), name='lead_import_upload'),
    path('import/confirm/<uuid:pk>/', LeadImportConfirmView.as_view(), name='lead_import_confirm'),
    path('import/batches/', ImportBatchListView.as_view(), name='import_batch_list'),
    path('bulk-assign/', LeadBulkAssignView.as_view(), name='lead_bulk_assign'),
    path('reassign/', LeadReassignView.as_view(), name='lead_reassign'),
    path('permanent-registry/', PermanentRegistryListView.as_view(), name='permanent_registry_list'),
    path('customers/', CustomerListCreateView.as_view(), name='customer_list_create'),
    path('customers/<uuid:pk>/', CustomerDetailView.as_view(), name='customer_detail'),
]
