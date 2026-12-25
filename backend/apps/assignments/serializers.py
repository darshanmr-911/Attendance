from rest_framework import serializers
from apps.authentication.scope import ScopedRelations

from apps.authentication.models import User

from .models import TeachingAssignment


class TeachingAssignmentSerializer(ScopedRelations, serializers.ModelSerializer):
    class Meta:
        model = TeachingAssignment
        fields = (
            "id", "teacher", "class_section", "subject", "is_active", "created_at", "updated_at"
        )
        read_only_fields = ("id", "created_at", "updated_at")

    def validate(self, attrs):
        if self.scope_id:
            attrs["teacher"] = self.context["request"].user.teacher_profile
            if self.instance and any(
                key in attrs and attrs[key] != getattr(self.instance, key)
                for key in ("class_section", "subject")
            ):
                raise serializers.ValidationError("Create a new offering to change class or subject.")
        teacher = attrs.get("teacher", getattr(self.instance, "teacher", None))
        class_section = attrs.get(
            "class_section", getattr(self.instance, "class_section", None)
        )
        subject = attrs.get("subject", getattr(self.instance, "subject", None))
        errors = {}
        request = self.context.get("request")
        if request and request.user.role == User.Role.HOD:
            if class_section and class_section.department_id != request.user.department_id:
                errors["class_section"] = "You can manage assignments only in your department."
            if teacher and teacher.department_id != request.user.department_id:
                errors["teacher"] = "You can manage assignments only in your department."

        is_active = attrs.get("is_active", getattr(self.instance, "is_active", True))
        if teacher and is_active and not teacher.is_active:
            errors["teacher"] = "An inactive teacher cannot receive assignments."
        if class_section and not class_section.is_active:
            errors["class_section"] = "An inactive class cannot receive assignments."
        if subject and not subject.is_active:
            errors["subject"] = "An inactive subject cannot receive assignments."
        if teacher and class_section and teacher.department_id != class_section.department_id:
            errors["teacher"] = "Teacher and class must belong to the same department."
        if class_section and subject:
            if class_section.department_id != subject.department_id:
                errors["subject"] = "Subject and class must belong to the same department."
            elif class_section.semester_id != subject.semester_id:
                errors["subject"] = "Subject and class must belong to the same semester."

        if class_section and subject and is_active:
            duplicate = TeachingAssignment.objects.filter(
                class_section=class_section, subject=subject, is_active=True
            )
            if self.instance:
                duplicate = duplicate.exclude(pk=self.instance.pk)
            if duplicate.exists():
                errors["subject"] = "This class and subject already have an active offering."

        if errors:
            raise serializers.ValidationError(errors)
        return attrs
