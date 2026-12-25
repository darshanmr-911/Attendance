from django.core.validators import RegexValidator
from django.db import models

from apps.assignments.models import TeachingAssignment
from apps.attendance.models import AttendanceRecord
from apps.people.models import Student


class SmsNotification(models.Model):
    class Type(models.TextChoices):
        ATTENDANCE = "attendance", "Attendance"
        ABSENCE = "absence", "Absence"
        SHORTAGE = "shortage", "Attendance shortage"

    class Status(models.TextChoices):
        PENDING = "pending", "Pending"
        SENT = "sent", "Accepted by provider"
        DELIVERED = "delivered", "Delivered"
        FAILED = "failed", "Failed"

    student = models.ForeignKey(
        Student, on_delete=models.PROTECT, related_name="sms_notifications"
    )
    assignment = models.ForeignKey(
        TeachingAssignment, on_delete=models.PROTECT, related_name="sms_notifications"
    )
    attendance_record = models.ForeignKey(
        AttendanceRecord,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="sms_notifications",
    )
    attendance_date = models.DateField(null=True, blank=True)
    period = models.PositiveSmallIntegerField(null=True, blank=True)
    attendance_status = models.CharField(max_length=12, blank=True)
    notification_type = models.CharField(max_length=16, choices=Type.choices)
    recipient = models.CharField(max_length=32)
    body = models.CharField(max_length=1600)
    idempotency_key = models.CharField(max_length=160, unique=True)
    status = models.CharField(
        max_length=12, choices=Status.choices, default=Status.PENDING
    )
    provider_status = models.CharField(max_length=32, blank=True)
    attempt_count = models.PositiveSmallIntegerField(default=0)
    provider_message_id = models.CharField(max_length=80, blank=True)
    provider_response = models.JSONField(default=dict, blank=True)
    last_error = models.CharField(max_length=500, blank=True)
    next_retry_at = models.DateTimeField(null=True, blank=True)
    sent_at = models.DateTimeField(null=True, blank=True)
    delivered_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ("-created_at", "-pk")
        indexes = [models.Index(fields=("status", "next_retry_at"), name="sms_retry_due_idx")]

    def __str__(self):
        return f"{self.notification_type} SMS for {self.student_id}: {self.status}"


class GuardianSmsConsent(models.Model):
    student = models.ForeignKey(Student, on_delete=models.PROTECT)
    phone = models.CharField(max_length=16, validators=[
        RegexValidator(r"^\+[1-9][0-9]{7,14}$", "Use E.164 format.")
    ])
    evidence_reference = models.CharField(max_length=180)
    recorded_at = models.DateTimeField(auto_now_add=True)
    revoked = models.BooleanField(default=False)

    class Meta:
        constraints = [models.UniqueConstraint(
            fields=("student", "phone"), name="one_consent_per_student_phone"
        )]
