from django.contrib import admin

from .models import AttendanceRecord


@admin.register(AttendanceRecord)
class AttendanceRecordAdmin(admin.ModelAdmin):
    list_display = ("date", "student", "assignment", "status")
    list_filter = ("date", "status", "assignment__class_section__department")
    search_fields = ("student__student_id", "student__full_name", "assignment__subject__name")
