from rest_framework import serializers
from apps.authentication.scope import ScopedRelations

from apps.academics.models import ClassSection, Subject
from apps.assignments.models import TeachingAssignment
from apps.people.models import Student, StudentSubjectEnrollment

from .models import AttendanceRecord


class AttendanceBatchItemSerializer(ScopedRelations, serializers.Serializer):
    student = serializers.PrimaryKeyRelatedField(queryset=Student.objects.all())
    status = serializers.ChoiceField(choices=AttendanceRecord.Status.choices)
    note = serializers.CharField(max_length=255, allow_blank=True, required=False)


class AttendanceBatchSerializer(ScopedRelations, serializers.Serializer):
    assignment = serializers.PrimaryKeyRelatedField(
        queryset=TeachingAssignment.objects.all(),
        required=False,
    )
    subject = serializers.PrimaryKeyRelatedField(
        queryset=Subject.objects.all(),
        required=False,
        write_only=True,
    )
    class_section = serializers.PrimaryKeyRelatedField(
        queryset=ClassSection.objects.all(),
        required=False,
        write_only=True,
    )
    date = serializers.DateField()
    period = serializers.IntegerField(
        min_value=AttendanceRecord.MIN_PERIOD,
        max_value=AttendanceRecord.MAX_PERIOD,
        required=False,
        default=1,
    )
    records = AttendanceBatchItemSerializer(many=True, allow_empty=False)

    def validate(self, attrs):
        assignment = attrs.get("assignment")
        subject = attrs.pop("subject", None)
        class_section = attrs.pop("class_section", None)
        attendance_date = attrs["date"]
        attendance_period = attrs.get("period", 1)
        records = attrs["records"]
        errors = {}
        record_errors = {}

        if assignment is None:
            if subject is None:
                errors["assignment"] = "Provide either assignment or subject."
                raise serializers.ValidationError(errors)
            inferred_class_id = (
                class_section.pk
                if class_section is not None
                else records[0]["student"].class_section_id
            )
            assignment = TeachingAssignment.objects.filter(
                class_section_id=inferred_class_id,
                subject=subject,
                is_active=True,
            ).first()
            if assignment is None:
                errors["subject"] = (
                    "No active class-subject offering exists for the selected subject and class."
                )
                raise serializers.ValidationError(errors)
            attrs["assignment"] = assignment
        elif subject is not None and assignment.subject_id != subject.pk:
            errors["subject"] = "Selected subject does not match the assignment."
            raise serializers.ValidationError(errors)

        if not assignment.is_active:
            errors["assignment"] = "Attendance can only be recorded for an active assignment."
        if not assignment.class_section.is_active:
            errors["assignment"] = "Attendance can only be recorded for an active class."
        if assignment.teacher_id and not assignment.teacher.is_active:
            errors["assignment"] = "Attendance can only be recorded for an active teacher."
        semester = assignment.class_section.semester
        if not semester.start_date <= attendance_date <= semester.end_date:
            errors["date"] = "Attendance date must be within the class semester."

        student_ids = [item["student"].pk for item in records]
        if len(student_ids) != len(set(student_ids)):
            record_errors["non_field_errors"] = ["Each student can appear only once in a batch."]
        for index, item in enumerate(records):
            student = item["student"]
            if not student.is_active:
                record_errors[index] = {
                    "student": "Attendance cannot be recorded for an inactive student."
                }
            elif student.class_section_id != assignment.class_section_id:
                record_errors[index] = {
                    "student": "Student must belong to the assigned class."
                }
            elif not StudentSubjectEnrollment.objects.filter(
                student=student, subject=assignment.subject, is_active=True
            ).exists():
                record_errors[index] = {
                    "student": "Student must have an active enrollment in the assigned subject."
                }

        already_recorded = AttendanceRecord.objects.filter(
            assignment=assignment,
            date=attendance_date,
            period=attendance_period,
            student_id__in=student_ids,
        ).exists()
        if already_recorded:
            record_errors["non_field_errors"] = [
                "Attendance already exists for one or more students on this date and period."
            ]
        if record_errors:
            errors["records"] = record_errors
        if errors:
            raise serializers.ValidationError(errors)
        return attrs
