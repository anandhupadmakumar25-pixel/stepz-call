from django.urls import path
from apps.core.views_cleanup import DataCleanupPreviewView, DataCleanupDeleteView

urlpatterns = [
    path('cleanup/', DataCleanupPreviewView.as_view(), name='data_cleanup_preview'),
    path('cleanup/delete/', DataCleanupDeleteView.as_view(), name='data_cleanup_delete'),
]
