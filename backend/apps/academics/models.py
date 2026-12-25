from django.db import models
from django.db.models import Q


class TimeStampedModel(models.Model):
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        abstract = True


class Department(TimeStampedModel):
    name = models.CharField(max_length=120, unique=True)
    code = models.CharField(max_length=20, unique=True)
    description = models.TextField(blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("name",)

    def __str__(self):
        return f"{self.code} — {self.name}"


class AcademicYear(TimeStampedModel):
    workspace = models.ForeignKey(Department, null=True, on_delete=models.PROTECT, related_name="+")
    name = models.CharField(max_length=20)
    start_date = models.DateField()
    end_date = models.DateField()
    is_current = models.BooleanField(default=False)

    class Meta:
        ordering = ("-start_date",)
        constraints = [
            models.UniqueConstraint(fields=["name"], condition=models.Q(workspace__isnull=True),
                                    name="legacy_academics_unique"),
            models.UniqueConstraint(fields=["workspace", "name"], name="private_academics_unique"),
            models.CheckConstraint(
                condition=Q(end_date__gt=models.F("start_date")),
                name="academic_year_end_after_start",
            ),
            models.UniqueConstraint(
                fields=("workspace",),
                condition=Q(is_current=True, workspace__isnull=False),
                name="private_current_year",
            ),
            models.UniqueConstraint(
                fields=("is_current",),
                condition=Q(is_current=True, workspace__isnull=True),
                name="one_current_academic_year",
            ),
        ]

    def __str__(self):
        return self.name


class Semester(TimeStampedModel):
    academic_year = models.ForeignKey(
        AcademicYear, on_delete=models.PROTECT, related_name="semesters"
    )
    number = models.PositiveSmallIntegerField()
    name = models.CharField(max_length=40)
    start_date = models.DateField()
    end_date = models.DateField()

    class Meta:
        ordering = ("academic_year__start_date", "number")
        constraints = [
            models.UniqueConstraint(
                fields=("academic_year", "number"),
                name="unique_semester_number_per_year",
            ),
            models.CheckConstraint(
                condition=Q(number__gte=1), name="semester_number_positive"
            ),
            models.CheckConstraint(
                condition=Q(end_date__gt=models.F("start_date")),
                name="semester_end_after_start",
            ),
        ]

    def __str__(self):
        return f"{self.academic_year} — {self.name}"


class ClassSection(TimeStampedModel):
    department = models.ForeignKey(
        Department, on_delete=models.PROTECT, related_name="class_sections"
    )
    academic_year = models.ForeignKey(
        AcademicYear, on_delete=models.PROTECT, related_name="class_sections"
    )
    semester = models.ForeignKey(
        Semester, on_delete=models.PROTECT, related_name="class_sections"
    )
    name = models.CharField(max_length=80)
    section = models.CharField(max_length=12)
    capacity = models.PositiveSmallIntegerField(null=True, blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("department__name", "name", "section")
        constraints = [
            models.UniqueConstraint(
                fields=("department", "academic_year", "semester", "name", "section"),
                name="unique_class_section_per_term",
            ),
            models.CheckConstraint(
                condition=Q(capacity__isnull=True) | Q(capacity__gte=1),
                name="class_section_capacity_positive",
            ),
        ]

    def __str__(self):
        return f"{self.department.code} — {self.name} {self.section}"


class Subject(TimeStampedModel):
    department = models.ForeignKey(
        Department, on_delete=models.PROTECT, related_name="subjects"
    )
    semester = models.ForeignKey(
        Semester, on_delete=models.PROTECT, related_name="subjects"
    )
    code = models.CharField(max_length=24)
    name = models.CharField(max_length=120)
    credits = models.PositiveSmallIntegerField(default=3)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("department__name", "semester__number", "name")
        constraints = [
            models.UniqueConstraint(
                fields=("department", "code"), name="unique_subject_code_per_department"
            ),
            models.UniqueConstraint(
                fields=("department", "semester", "name"),
                name="unique_subject_name_per_term",
            ),
            models.CheckConstraint(
                condition=Q(credits__gte=1), name="subject_credits_positive"
            ),
        ]

    def __str__(self):
        return f"{self.code} — {self.name}"
