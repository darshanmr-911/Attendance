from django.contrib import admin

from .models import Student, StudentGuardian, StudentSubjectEnrollment, TeacherProfile


@admin.register(TeacherProfile)
class TeacherProfileAdmin(admin.ModelAdmin):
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
