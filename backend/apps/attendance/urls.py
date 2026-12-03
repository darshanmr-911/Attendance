from django.urls import path
from rest_framework.routers import DefaultRouter

from .analytics import AttendanceShortageView
from .bulk_views import AttendanceBatchView
from .views import AttendanceAuditView, AttendanceRecordViewSet

router = DefaultRouter()
router.register("records", AttendanceRecordViewSet, basename="attendance-record")

urlpatterns = [
    path("records/batch/", AttendanceBatchView.as_view(), name="attendance-batch"),
    path("audit/", AttendanceAuditView.as_view(), name="attendance-audit"),
    path(
        "analytics/shortages/",
        AttendanceShortageView.as_view(),
        name="attendance-shortages",
    ),
] + router.urls
