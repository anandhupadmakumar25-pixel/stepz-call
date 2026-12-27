from django.urls import path
from apps.notifications.views import (
    NotificationListView,
    NotificationMarkReadView,
    NotificationMarkUnreadView,
    NotificationDeleteView,
    NotificationClearReadView,
    PushTokenRegisterView,
)

urlpatterns = [
    path('', NotificationListView.as_view(), name='notification_list'),
    path('mark-read/', NotificationMarkReadView.as_view(), name='notification_mark_all_read'),
    path('clear-read/', NotificationClearReadView.as_view(), name='notification_clear_read'),
    path('<uuid:pk>/', NotificationDeleteView.as_view(), name='notification_delete'),
    path('<uuid:pk>/mark-read/', NotificationMarkReadView.as_view(), name='notification_mark_read'),
    path('<uuid:pk>/mark-unread/', NotificationMarkUnreadView.as_view(), name='notification_mark_unread'),
    path('register-token/', PushTokenRegisterView.as_view(), name='push_token_register'),
]
