from apps.authentication.accounts import account_page
from django.contrib import admin
from django.urls import include, path
from drf_spectacular.views import (
    SpectacularAPIView,
    SpectacularRedocView,
    SpectacularSwaggerView,
)

urlpatterns = [
    path("account/reset/", account_page, {"purpose": "reset"}),
    path("account/verify/", account_page, {"purpose": "verify"}),
    path("admin/", admin.site.urls),
    path("api/<str:version>/health/", include("apps.health.urls")),
    path("api/<str:version>/auth/", include("apps.authentication.urls")),
    path("api/<str:version>/academics/", include("apps.academics.urls")),
    path("api/<str:version>/people/", include("apps.people.urls")),
    path("api/<str:version>/assignments/", include("apps.assignments.urls")),
    path("api/<str:version>/attendance/", include("apps.attendance.urls")),
    path("api/<str:version>/reports/", include("apps.reports.urls")),
    path("api/<str:version>/dashboard/", include("apps.dashboard.urls")),
    path("api/<str:version>/notifications/", include("apps.notifications.urls")),
    path("api/<str:version>/schema/", SpectacularAPIView.as_view(), name="schema"),
    path("api/<str:version>/docs/", SpectacularSwaggerView.as_view(url_name="schema"), name="swagger-ui"),
    path("api/<str:version>/redoc/", SpectacularRedocView.as_view(url_name="schema"), name="redoc"),
]
