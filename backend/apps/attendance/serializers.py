from rest_framework import serializers
from apps.authentication.scope import ScopedRelations

from apps.academics.models import Subject
from apps.assignments.models import TeachingAssignment
from apps.people.models import StudentSubjectEnrollment

from .models import AttendanceRecord


class AttendanceRecordSerializer(ScopedRelations, serializers.ModelSerializer):
    assignment = serializers.PrimaryKeyRelatedField(
        queryset=TeachingAssignment.objects.all(),
        required=False,
    )
    subject = serializers.PrimaryKeyRelatedField(
        queryset=Subject.objects.all(),
        required=False,
        write_only=True,
    )
    subject_id = serializers.IntegerField(source="assignment.subject_id", read_only=True)
    subject_name = serializers.CharField(source="assignment.subject.name", read_only=True)
    period = serializers.IntegerField(
        min_value=AttendanceRecord.MIN_PERIOD,
        max_value=AttendanceRecord.MAX_PERIOD,
        required=False,
        default=1,
    )

    class Meta:
        model = AttendanceRecord
        fields = (
            "id",
            "assignment",
            "subject",
            "subject_id",
            "subject_name",
            "student",
            "date",
            "period",
            "status",
            "note",
            "created_at",
            "updated_at",
        )
        read_only_fields = ("id", "subject_id", "subject_name", "created_at", "updated_at")
        validators = []

    def validate(self, attrs):
        subject = attrs.pop("subject", None)
        assignment = attrs.get("assignment", getattr(self.instance, "assignment", None))
        student = attrs.get("student", getattr(self.instance, "student", None))
        date = attrs.get("date", getattr(self.instance, "date", None))
        period = attrs.get("period", getattr(self.instance, "period", 1))
        errors = {}

        if assignment is None and subject is not None and student is not None:
            assignment = TeachingAssignment.objects.filter(
                class_section=student.class_section,
                subject=subject,
                is_active=True,
            ).first()
            if assignment is None:
                errors["subject"] = (
                    "No active class-subject offering exists for this student and subject."
                )
            else:
                attrs["assignment"] = assignment
        elif assignment is None and self.instance is None and subject is None:
            errors["assignment"] = "This field is required."
        elif assignment is not None and subject is not None and assignment.subject_id != subject.pk:
            errors["subject"] = "Selected subject does not match the assignment."

        if assignment and not assignment.is_active:
            errors["assignment"] = "Attendance can only be recorded for an active assignment."
        if assignment and not assignment.class_section.is_active:
            errors["assignment"] = "Attendance can only be recorded for an active class."
        if assignment and assignment.teacher_id and not assignment.teacher.is_active:
            errors["assignment"] = "Attendance can only be recorded for an active teacher."
        if student and not student.is_active:
            errors["student"] = "Attendance cannot be recorded for an inactive student."
        if assignment and student and student.class_section_id != assignment.class_section_id:
            errors["student"] = "Student must belong to the assigned class."
        if assignment and student and not StudentSubjectEnrollment.objects.filter(
            student=student, subject=assignment.subject, is_active=True
        ).exists():
            errors["student"] = "Student must have an active enrollment in the assigned subject."
        if assignment and date:
            semester = assignment.class_section.semester
            if not semester.start_date <= date <= semester.end_date:
                errors["date"] = "Attendance date must be within the class semester."
        if assignment and student and date and period:
            duplicate = AttendanceRecord.objects.filter(
                assignment=assignment, student=student, date=date, period=period
            )
            if self.instance:
                duplicate = duplicate.exclude(pk=self.instance.pk)
            if duplicate.exists():
                errors["non_field_errors"] = [
                    "Attendance already exists for this student, subject, date, and period."
                ]
        if errors:
            raise serializers.ValidationError(errors)
        return attrs
