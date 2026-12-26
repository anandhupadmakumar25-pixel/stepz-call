import mimetypes
from pathlib import Path

from django.contrib import admin
from django.urls import path, include, re_path
from django.conf import settings
from django.conf.urls.static import static
from django.http import FileResponse, Http404
from drf_spectacular.views import SpectacularAPIView, SpectacularSwaggerView, SpectacularRedocView

mimetypes.add_type('application/javascript', '.js')
mimetypes.add_type('application/wasm', '.wasm')
mimetypes.add_type('application/json', '.json')


def serve_flutter_web(request, path=''):
    """Serve compiled Flutter Web assets and SPA index.html directly from Django."""
    clean_path = (path or '').lstrip('/')
    if clean_path.startswith(('api/', 'admin/', 'static/', 'media/')):
        raise Http404()

    web_root = (Path(settings.BASE_DIR) / 'frontend_web').resolve()
    if not web_root.is_dir():
        raise Http404('Frontend bundle not found.')

    if clean_path:
        target = (web_root / clean_path).resolve()
        if str(target).startswith(str(web_root)) and target.is_file():
            content_type, _ = mimetypes.guess_type(str(target))
            resp = FileResponse(open(target, 'rb'), content_type=content_type or 'application/octet-stream')
            if clean_path in ('flutter_bootstrap.js', 'flutter_service_worker.js', 'version.json'):
                resp['Cache-Control'] = 'no-cache'
            return resp

    index_file = web_root / 'index.html'
    if not index_file.is_file():
        raise Http404('index.html not found.')
    resp = FileResponse(open(index_file, 'rb'), content_type='text/html; charset=utf-8')
    resp['Cache-Control'] = 'no-cache'
    return resp

urlpatterns = [
    path('admin/', admin.site.urls),
    
    # OpenAPI Documentation
    path('api/schema/', SpectacularAPIView.as_view(), name='schema'),
    path('api/docs/', SpectacularSwaggerView.as_view(url_name='schema'), name='swagger-ui'),
    path('api/redoc/', SpectacularRedocView.as_view(url_name='schema'), name='redoc'),

    # API v1
    path('api/v1/accounts/', include('apps.accounts.urls')),
    path('api/v1/companies/', include('apps.companies.urls')),
    path('api/v1/leads/', include('apps.leads.urls')),
    path('api/v1/calls/', include('apps.calls.urls')),
    path('api/v1/callbacks/', include('apps.callbacks.urls')),
    path('api/v1/notifications/', include('apps.notifications.urls')),
    path('api/v1/analytics/', include('apps.analytics.urls')),
    path('api/v1/billing/', include('apps.billing.urls')),
    path('api/v1/core/', include('apps.core.urls')),
] + static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT) + [
    re_path(r'^(?P<path>.*)$', serve_flutter_web, name='flutter_web'),
]
