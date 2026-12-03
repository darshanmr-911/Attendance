from django.conf import settings
from django.core.exceptions import ValidationError
from django.db import models
from django.utils import timezone

from apps.authentication.models import User
from apps.academics.models import ClassSection, Department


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
    student_id = models.CharField(max_length=32, unique=True)
    class_section = models.ForeignKey(
        ClassSection, on_delete=models.PROTECT, related_name="students"
    )
    roll_number = models.CharField(max_length=20)
    full_name = models.CharField(max_length=255)
    email = models.EmailField(blank=True)
    phone = models.CharField(max_length=32, blank=True)
    guardian_name = models.CharField(max_length=255, blank=True)
    guardian_phone = models.CharField(max_length=32, blank=True)
    admission_date = models.DateField(default=timezone.localdate)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("class_section__name", "roll_number")
        constraints = [
            models.UniqueConstraint(
                fields=("class_section", "roll_number"),
                name="unique_student_roll_number_per_class",
            ),
        ]

    def __str__(self):
        return f"{self.student_id} — {self.full_name}"
