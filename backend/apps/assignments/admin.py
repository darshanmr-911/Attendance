from django.contrib import admin

from .models import TeachingAssignment


@admin.register(TeachingAssignment)
class TeachingAssignmentAdmin(admin.ModelAdmin):
    list_display = ("teacher", "class_section", "subject", "is_active")
    list_filter = ("class_section__department", "class_section__academic_year", "is_active")
    search_fields = ("teacher__user__full_name", "subject__name", "class_section__name")
