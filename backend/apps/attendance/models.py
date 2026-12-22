from django.core.exceptions import ValidationError
from django.db import models

from apps.assignments.models import TeachingAssignment
from apps.authentication.models import User
from apps.people.models import Student


class AttendanceRecord(models.Model):
    MIN_PERIOD = 1
    MAX_PERIOD = 12

    class Status(models.TextChoices):
        PRESENT = "present", "Present"
        ABSENT = "absent", "Absent"
        LATE = "late", "Late"
        EXCUSED = "excused", "Excused"

    assignment = models.ForeignKey(
        TeachingAssignment, on_delete=models.PROTECT, related_name="attendance_records"
    )
    student = models.ForeignKey(
        Student, on_delete=models.PROTECT, related_name="attendance_records"
    )
    date = models.DateField()
    period = models.PositiveSmallIntegerField(default=1)
    status = models.CharField(max_length=12, choices=Status.choices)
    note = models.CharField(max_length=255, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = (
            "date",
            "period",
            "assignment__class_section__name",
            "student__roll_number",
        )
        constraints = [
            models.UniqueConstraint(
                fields=("assignment", "student", "date", "period"),
                name="unique_attendance_per_student_assignment_day_period",
            ),
            models.CheckConstraint(
                condition=models.Q(period__gte=1, period__lte=12),
                name="attendance_period_between_1_and_12",
            ),
        ]
        indexes = [
            models.Index(fields=("date", "status"), name="attendance_date_status_idx"),
            models.Index(
                fields=("assignment", "date", "period"),
                name="attendance_asg_date_period_idx",
            ),
        ]

    def clean(self):
        super().clean()
        if self.period is not None and not (
            self.MIN_PERIOD <= self.period <= self.MAX_PERIOD
        ):
            raise ValidationError(
                {
                    "period": (
                        f"Period must be between {self.MIN_PERIOD} and {self.MAX_PERIOD}."
                    )
                }
            )
        if self.assignment_id and self.student_id:
            if self.student.class_section_id != self.assignment.class_section_id:
                raise ValidationError({"student": "Student must belong to the assigned class."})
        if self.assignment_id and self.date:
            semester = self.assignment.class_section.semester
            if not semester.start_date <= self.date <= semester.end_date:
                raise ValidationError({"date": "Attendance date must be within the class semester."})

    def __str__(self):
        return f"{self.student} — {self.date} (P{self.period}) — {self.get_status_display()}"


class AttendanceAuditEvent(models.Model):
    class Action(models.TextChoices):
        CREATED = "created", "Created"
        UPDATED = "updated", "Updated"
        DELETED = "deleted", "Deleted"

    attendance_record = models.ForeignKey(
        AttendanceRecord,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="audit_events",
    )
    assignment = models.ForeignKey(
        TeachingAssignment,
        on_delete=models.PROTECT,
        related_name="attendance_audit_events",
    )
    actor = models.ForeignKey(
        User,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="attendance_audit_events",
    )
    action = models.CharField(max_length=12, choices=Action.choices)
    old_values = models.JSONField(default=dict, blank=True)
    new_values = models.JSONField(default=dict, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ("-created_at", "-pk")
        indexes = [
            models.Index(fields=("assignment", "created_at"), name="att_audit_asg_created_idx"),
            models.Index(fields=("actor", "created_at"), name="att_audit_actor_created_idx"),
        ]
