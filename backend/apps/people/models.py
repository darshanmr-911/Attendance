from django.conf import settings
from django.core.exceptions import ValidationError
from django.db import models
from django.utils import timezone

from apps.authentication.models import User
from apps.academics.models import ClassSection, Department, Subject


class TimeStampedModel(models.Model):
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        abstract = True


class TeacherProfile(TimeStampedModel):
    user = models.OneToOneField(
        settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="teacher_profile"
    )
    department = models.ForeignKey(
        Department, on_delete=models.PROTECT, related_name="teachers"
    )
    employee_id = models.CharField(max_length=32, unique=True)
    phone = models.CharField(max_length=32, blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("user__full_name",)

    def clean(self):
        super().clean()
        if self.user_id and self.user.role != User.Role.TEACHER:
            raise ValidationError({"user": "A teacher profile requires a teacher account."})

    def __str__(self):
        return f"{self.employee_id} — {self.user.full_name}"


class Student(TimeStampedModel):
    workspace = models.ForeignKey(Department, null=True, on_delete=models.PROTECT, related_name="+")
    student_id = models.CharField(max_length=32)
    class_section = models.ForeignKey(
        ClassSection, on_delete=models.PROTECT, related_name="students"
    )
    roll_number = models.CharField(max_length=20)
    full_name = models.CharField(max_length=255)
    email = models.EmailField(blank=True)
    phone = models.CharField(max_length=32, blank=True)
    guardian_name = models.CharField(max_length=255, blank=True)
    guardian_phone = models.CharField(max_length=32, blank=True)
    additional_guardian_phone = models.CharField(max_length=32, blank=True)
    admission_date = models.DateField(default=timezone.localdate)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("class_section__name", "roll_number")
        constraints = [
            models.UniqueConstraint(fields=["student_id"], condition=models.Q(workspace__isnull=True),
                                    name="legacy_people_unique"),
            models.UniqueConstraint(fields=["workspace", "student_id"], name="private_people_unique"),
            models.UniqueConstraint(
                fields=("class_section", "roll_number"),
                name="unique_student_roll_number_per_class",
            ),
        ]

    def get_guardian_phones(self):
        """Return distinct non-empty guardian phone numbers in priority order."""
        candidates = [guardian.phone for guardian in self.guardians.all()]
        candidates.extend([self.guardian_phone, self.additional_guardian_phone])
        return list(
            dict.fromkeys(
                phone.strip() for phone in candidates if phone and phone.strip()
            )
        )

    def __str__(self):
        return f"{self.student_id} — {self.full_name}"


class StudentGuardian(TimeStampedModel):
    student = models.ForeignKey(
        Student, on_delete=models.CASCADE, related_name="guardians"
    )
    name = models.CharField(max_length=255)
    relationship = models.CharField(max_length=64, blank=True)
    phone = models.CharField(max_length=32)
    is_primary = models.BooleanField(default=False)

    class Meta:
        ordering = ("-is_primary", "id")
        constraints = [
            models.UniqueConstraint(
                fields=("student", "phone"),
                name="unique_guardian_phone_per_student",
            ),
        ]

    def __str__(self):
        return f"{self.name} ({self.phone}) — {self.student}"


class StudentSubjectEnrollment(TimeStampedModel):
    student = models.ForeignKey(Student, on_delete=models.PROTECT, related_name="subject_enrollments")
    subject = models.ForeignKey(Subject, on_delete=models.PROTECT, related_name="student_enrollments")
    enrolled_on = models.DateField(default=timezone.localdate)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("student__class_section__name", "student__roll_number", "subject__name")
        constraints = [models.UniqueConstraint(fields=("student", "subject"), name="unique_student_subject_enrollment")]

    def clean(self):
        super().clean()
        if not self.student_id or not self.subject_id:
            return
        class_section = self.student.class_section
        errors = {}
        if class_section.department_id != self.subject.department_id:
            errors["subject"] = "Student and subject must belong to the same department."
        elif class_section.semester_id != self.subject.semester_id:
            errors["subject"] = "Student and subject must belong to the same semester."
        if self.is_active and not self.student.is_active:
            errors["student"] = "An inactive student cannot have an active enrollment."
        if self.is_active and not self.subject.is_active:
            errors["subject"] = "An inactive subject cannot have an active enrollment."
        if errors:
            raise ValidationError(errors)

    def __str__(self):
        return f"{self.student} — {self.subject}"
