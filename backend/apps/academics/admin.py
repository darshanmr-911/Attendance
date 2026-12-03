from django.contrib import admin

from .models import AcademicYear, ClassSection, Department, Semester, Subject


@admin.register(Department)
class DepartmentAdmin(admin.ModelAdmin):
    list_display = ("code", "name", "is_active", "updated_at")
    list_filter = ("is_active",)
    search_fields = ("code", "name")


class SemesterInline(admin.TabularInline):
    model = Semester
    extra = 0


@admin.register(AcademicYear)
class AcademicYearAdmin(admin.ModelAdmin):
    list_display = ("name", "start_date", "end_date", "is_current")
    list_filter = ("is_current",)
    inlines = (SemesterInline,)


@admin.register(Semester)
class SemesterAdmin(admin.ModelAdmin):
    list_display = ("name", "number", "academic_year", "start_date", "end_date")
    list_filter = ("academic_year",)


@admin.register(ClassSection)
class ClassSectionAdmin(admin.ModelAdmin):
    list_display = ("name", "section", "department", "academic_year", "semester", "is_active")
    list_filter = ("department", "academic_year", "semester", "is_active")
    search_fields = ("name", "section", "department__name")


@admin.register(Subject)
class SubjectAdmin(admin.ModelAdmin):
    list_display = ("code", "name", "department", "semester", "credits", "is_active")
    list_filter = ("department", "semester", "is_active")
    search_fields = ("code", "name")
