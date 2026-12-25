import uuid

from django.contrib.auth.base_user import AbstractBaseUser
from django.contrib.auth.models import PermissionsMixin
from django.db import models

from .managers import UserManager


class User(AbstractBaseUser, PermissionsMixin):
    class Role(models.TextChoices):
        HOD = "hod", "Head of Department"
        TEACHER = "teacher", "Teacher"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    email = models.EmailField(unique=True)
    full_name = models.CharField(max_length=255)
    role = models.CharField(max_length=16, choices=Role.choices, default=Role.TEACHER)
    department = models.ForeignKey(
        "academics.Department",
        on_delete=models.PROTECT,
        null=True,
        blank=True,
        related_name="hod_users",
    )
    is_active = models.BooleanField(default=True)
    session_version = models.PositiveIntegerField(default=0)
    is_staff = models.BooleanField(default=False)
    date_joined = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    USERNAME_FIELD = "email"
    REQUIRED_FIELDS = ["full_name"]

    objects = UserManager()

    def __str__(self):
        return self.email


class TeacherDevice(models.Model):
    user = models.ForeignKey(User, on_delete=models.PROTECT, related_name="devices")
    code_digest = models.CharField(max_length=64, unique=True, null=True, editable=False)
    token_digest = models.CharField(max_length=64, unique=True, null=True, editable=False)
    issued_at = models.DateTimeField(auto_now_add=True)
    expires_at = models.DateTimeField()
    enrolled_at = models.DateTimeField(null=True, editable=False)
    revoked_at = models.DateTimeField(null=True, editable=False)

    def __str__(self):
        return f"Teacher device {self.pk}"


class TeacherWorkspace(models.Model):
    user = models.OneToOneField(User, on_delete=models.PROTECT, related_name="workspace")
    department = models.OneToOneField(
        "academics.Department", on_delete=models.PROTECT, related_name="workspace"
    )
    institution = models.CharField(max_length=100)
    verified_at = models.DateTimeField(auto_now_add=True)
    sms_daily_limit = models.PositiveSmallIntegerField(default=0)
    sms_day = models.DateField(null=True, editable=False)
    sms_used = models.PositiveIntegerField(default=0, editable=False)


class EmailLink(models.Model):
    email = models.EmailField()
    purpose = models.CharField(max_length=10)
    digest = models.CharField(max_length=64, unique=True)
    expires_at = models.DateTimeField()
    details = models.JSONField(default=dict)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["email", "purpose"], name="one_current_email_link")
        ]


class MailBudget(models.Model):
    key = models.CharField(max_length=64, primary_key=True)
    started = models.DateTimeField()
    count = models.PositiveIntegerField(default=0)
