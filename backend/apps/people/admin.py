from django.contrib import admin

from .models import Student, TeacherProfile


@admin.register(TeacherProfile)
class TeacherProfileAdmin(admin.ModelAdmin):
    list_display = ("employee_id", "user", "department", "is_active")
    list_filter = ("department", "is_active")
    search_fields = ("employee_id", "user__email", "user__full_name")


@admin.register(Student)
class StudentAdmin(admin.ModelAdmin):
    list_display = ("student_id", "full_name", "class_section", "roll_number", "is_active")
    list_filter = ("class_section__department", "class_section__academic_year", "is_active")
    search_fields = ("student_id", "full_name", "roll_number", "email")
