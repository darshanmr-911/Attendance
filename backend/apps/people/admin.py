from django.contrib import admin
from django.core.exceptions import PermissionDenied
from django.template.response import TemplateResponse
from django.utils.cache import add_never_cache_headers

from apps.authentication.devices import issue_code

from .models import Student, StudentGuardian, StudentSubjectEnrollment, TeacherProfile


@admin.register(TeacherProfile)
class TeacherProfileAdmin(admin.ModelAdmin):
    actions = ("enroll_device",)

    @admin.action(description="Issue one-time device code", permissions=["change"])
    def enroll_device(self, request, queryset):
        if not request.user.is_superuser:
            raise PermissionDenied
        if queryset.count() != 1:
            self.message_user(request, "Select one teacher.", level="error")
            return
        try:
            code = issue_code(queryset.get().user)
        except ValueError as error:
            self.message_user(request, str(error), level="error")
            return
        response = TemplateResponse(request, "admin/enrollment.html", {
            **self.admin_site.each_context(request), "code": code,
            "title": "Enroll a teacher device",
        })
        add_never_cache_headers(response)
        return response

    list_display = ("employee_id", "user", "department", "is_active")
    list_filter = ("department", "is_active")
    search_fields = ("employee_id", "user__email", "user__full_name")


class StudentGuardianInline(admin.TabularInline):
    model = StudentGuardian
    extra = 0


@admin.register(Student)
class StudentAdmin(admin.ModelAdmin):
    list_display = ("student_id", "full_name", "class_section", "roll_number", "is_active")
    list_filter = ("class_section__department", "class_section__academic_year", "is_active")
    search_fields = ("student_id", "full_name", "roll_number", "email")
    inlines = (StudentGuardianInline,)


@admin.register(StudentGuardian)
class StudentGuardianAdmin(admin.ModelAdmin):
    list_display = ("name", "relationship", "phone", "student", "is_primary")
    list_filter = ("is_primary",)
    search_fields = ("name", "phone", "student__student_id", "student__full_name")


@admin.register(StudentSubjectEnrollment)
class StudentSubjectEnrollmentAdmin(admin.ModelAdmin):
    list_display = ("student", "subject", "enrolled_on", "is_active")
    list_filter = ("subject__department", "subject__semester", "is_active")
    search_fields = ("student__student_id", "student__full_name", "subject__code", "subject__name")
