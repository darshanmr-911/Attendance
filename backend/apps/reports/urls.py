from django.urls import path

from .views import AttendanceReportView, AttendanceSummaryReportView

urlpatterns = [
    path("attendance/", AttendanceReportView.as_view(), name="attendance-report"),
    path(
        "attendance/summary/",
        AttendanceSummaryReportView.as_view(),
        name="attendance-summary-report",
    ),
]
