import re

from django.contrib.auth.password_validation import validate_password
from django.db import transaction
from rest_framework import serializers

from apps.authentication.models import User
from apps.academics.models import ClassSection

from .models import Student, StudentSubjectEnrollment, TeacherProfile


class TeacherProfileSerializer(serializers.ModelSerializer):
    user_id = serializers.UUIDField(read_only=True)
    email = serializers.EmailField(write_only=True)
    full_name = serializers.CharField(max_length=255, write_only=True)
    password = serializers.CharField(write_only=True, required=False, trim_whitespace=False)

    class Meta:
        model = TeacherProfile
        fields = (
            "id", "user_id", "email", "full_name", "password", "department",
            "employee_id", "phone", "is_active", "created_at", "updated_at"
        )
        read_only_fields = ("id", "user_id", "created_at", "updated_at")

    def validate_email(self, value):
        value = value.strip().lower()
        existing_users = User.objects.filter(email__iexact=value)
        if self.instance:
            existing_users = existing_users.exclude(pk=self.instance.user_id)
        if existing_users.exists():
            raise serializers.ValidationError("An account with this email already exists.")
        return value

    def validate_password(self, value):
        validate_password(value)
        return value

    def validate(self, attrs):
        if not self.instance and not attrs.get("password"):
            raise serializers.ValidationError(
                {"password": "A password is required for a new teacher account."}
            )
        request = self.context.get("request")
        department = attrs.get("department", getattr(self.instance, "department", None))
        if (
            request
            and request.user.role == User.Role.HOD
            and department
            and department.pk != request.user.department_id
        ):
            raise serializers.ValidationError(
                {"department": "You can manage teachers only in your department."}
            )
        return attrs

    def to_representation(self, instance):
        data = super().to_representation(instance)
        data["email"] = instance.user.email
        data["full_name"] = instance.user.full_name
        data["role"] = instance.user.role
        return data

    @transaction.atomic
    def create(self, validated_data):
        user = User.objects.create_user(
            email=validated_data.pop("email"),
            full_name=validated_data.pop("full_name"),
            password=validated_data.pop("password"),
            role=User.Role.TEACHER,
        )
        return TeacherProfile.objects.create(user=user, **validated_data)

    @transaction.atomic
    def update(self, instance, validated_data):
        email = validated_data.pop("email", None)
        full_name = validated_data.pop("full_name", None)
        password = validated_data.pop("password", None)
        for field, value in validated_data.items():
            setattr(instance, field, value)
        if email is not None:
            instance.user.email = email
        if full_name is not None:
            instance.user.full_name = full_name
        if password:
            instance.user.set_password(password)
        if email is not None or full_name is not None or password:
            instance.user.save()
        instance.save()
        return instance


class StudentSerializer(serializers.ModelSerializer):
    class Meta:
        model = Student
        fields = (
            "id", "student_id", "class_section", "roll_number", "full_name", "email",
            "phone", "guardian_name", "guardian_phone", "additional_guardian_phone",
            "admission_date", "is_active", "created_at", "updated_at"
        )
        read_only_fields = ("id", "created_at", "updated_at")

    def validate_student_id(self, value):
        value = value.strip().upper()
        duplicates = Student.objects.filter(student_id__iexact=value)
        if self.instance:
            duplicates = duplicates.exclude(pk=self.instance.pk)
        if duplicates.exists():
            raise serializers.ValidationError("A student with this USN / register number already exists.")
        return value

    def validate_phone(self, value):
        return _normalize_student_phone(value)

    def validate_guardian_phone(self, value):
        return _normalize_student_phone(value)

    def validate_additional_guardian_phone(self, value):
        return _normalize_student_phone(value)

    def validate(self, attrs):
        if self.instance is None:
            missing = {
                field: "This field is required."
                for field in ("phone", "guardian_name", "guardian_phone")
                if not attrs.get(field)
            }
            if missing:
                raise serializers.ValidationError(missing)
        class_section = attrs.get(
            "class_section", getattr(self.instance, "class_section", None)
        )
        roll_number = attrs.get("roll_number", getattr(self.instance, "roll_number", None))
        if class_section and roll_number:
            duplicate = Student.objects.filter(
                class_section=class_section, roll_number=roll_number
            )
            if self.instance:
                duplicate = duplicate.exclude(pk=self.instance.pk)
            if duplicate.exists():
                raise serializers.ValidationError(
                    {"roll_number": "This roll number is already used in the class."}
                )
        request = self.context.get("request")
        if (
            request
            and request.user.role == User.Role.HOD
            and class_section
            and class_section.department_id != request.user.department_id
        ):
            raise serializers.ValidationError(
                {"class_section": "You can manage students only in your department."}
            )
        if (
            request
            and not getattr(request.user, "is_local_single_teacher", False)
            and request.user.role == User.Role.TEACHER
            and class_section
        ):
            from apps.assignments.models import TeachingAssignment

            if not TeachingAssignment.objects.filter(
                teacher__user=request.user,
                teacher__is_active=True,
                class_section=class_section,
                is_active=True,
            ).exists():
                raise serializers.ValidationError(
                    {"class_section": "You can manage students only in your assigned classes."}
                )
        return attrs


def _normalize_student_phone(value):
    value = re.sub(r"[\s().-]", "", value)
    if value and not re.fullmatch(r"\+[1-9]\d{7,14}", value):
        raise serializers.ValidationError(
            "Enter a valid phone number in international format, such as +919876543210."
        )
    return value


class TeacherStudentRosterSerializer(serializers.ModelSerializer):
    class Meta:
        model = Student
        fields = ("id", "student_id", "class_section", "roll_number", "full_name", "is_active")
        read_only_fields = fields


class StudentSubjectEnrollmentSerializer(serializers.ModelSerializer):
    class Meta:
        model = StudentSubjectEnrollment
        fields = ("id", "student", "subject", "enrolled_on", "is_active", "created_at", "updated_at")
        read_only_fields = ("id", "created_at", "updated_at")

    def validate(self, attrs):
        student = attrs.get("student", getattr(self.instance, "student", None))
        subject = attrs.get("subject", getattr(self.instance, "subject", None))
        is_active = attrs.get("is_active", getattr(self.instance, "is_active", True))
        errors = {}
        if student and subject:
            request = self.context.get("request")
            if (
                request
                and request.user.role == User.Role.HOD
                and student.class_section.department_id != request.user.department_id
            ):
                errors["student"] = "You can manage enrollments only in your department."
            if student.class_section.department_id != subject.department_id:
                errors["subject"] = "Student and subject must belong to the same department."
            elif student.class_section.semester_id != subject.semester_id:
                errors["subject"] = "Student and subject must belong to the same semester."
        if is_active and student and not student.is_active:
            errors["student"] = "An inactive student cannot have an active enrollment."
        if is_active and subject and not subject.is_active:
            errors["subject"] = "An inactive subject cannot have an active enrollment."
        if student and subject:
            duplicate = StudentSubjectEnrollment.objects.filter(student=student, subject=subject)
            if self.instance:
                duplicate = duplicate.exclude(pk=self.instance.pk)
            if duplicate.exists():
                errors["subject"] = "This student is already enrolled in the subject."
        if errors:
            raise serializers.ValidationError(errors)
        return attrs
