from rest_framework import serializers

from apps.people.models import StudentSubjectEnrollment

from .models import AttendanceRecord


class AttendanceRecordSerializer(serializers.ModelSerializer):
    class Meta:
        model = AttendanceRecord
        fields = (
            "id", "assignment", "student", "date", "status", "note", "created_at", "updated_at"
        )
        read_only_fields = ("id", "created_at", "updated_at")

    def validate(self, attrs):
        assignment = attrs.get("assignment", getattr(self.instance, "assignment", None))
        student = attrs.get("student", getattr(self.instance, "student", None))
        date = attrs.get("date", getattr(self.instance, "date", None))
        errors = {}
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
        if assignment and student and date:
            duplicate = AttendanceRecord.objects.filter(
                assignment=assignment, student=student, date=date
            )
            if self.instance:
                duplicate = duplicate.exclude(pk=self.instance.pk)
            if duplicate.exists():
                errors["date"] = "Attendance already exists for this student and assignment on this date."
        if errors:
            raise serializers.ValidationError(errors)
        return attrs
