from django.contrib import admin

from .models import AttendanceAuditEvent, AttendanceRecord


@admin.register(AttendanceRecord)
class AttendanceRecordAdmin(admin.ModelAdmin):
    list_display = ("date", "period", "student", "assignment", "status")
    list_filter = ("date", "period", "status", "assignment__class_section__department")
    search_fields = ("student__student_id", "student__full_name", "assignment__subject__name")


@admin.register(AttendanceAuditEvent)
class AttendanceAuditEventAdmin(admin.ModelAdmin):
    list_display = ("created_at", "action", "actor", "attendance_record", "assignment")
    list_filter = ("action", "created_at", "assignment__class_section__department")
    search_fields = (
        "actor__email",
        "assignment__subject__name",
        "assignment__class_section__name",
    )
    readonly_fields = (
        "attendance_record",
        "assignment",
        "actor",
        "action",
        "old_values",
        "new_values",
        "created_at",
    )
