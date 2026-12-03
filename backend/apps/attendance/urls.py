from django.urls import path
from rest_framework.routers import DefaultRouter

from .analytics import AttendanceShortageView
from .views import AttendanceRecordViewSet

router = DefaultRouter()
router.register("records", AttendanceRecordViewSet, basename="attendance-record")

urlpatterns = [
    path(
        "analytics/shortages/",
        AttendanceShortageView.as_view(),
        name="attendance-shortages",
    ),
] + router.urls
