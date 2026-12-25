from rest_framework import serializers
from apps.authentication.scope import ScopedRelations

from apps.authentication.models import User

from .models import AcademicYear, ClassSection, Department, Semester, Subject


class DepartmentSerializer(ScopedRelations, serializers.ModelSerializer):
    class Meta:
        model = Department
        fields = (
            "id", "name", "code", "description", "is_active", "created_at", "updated_at"
        )
        read_only_fields = ("id", "created_at", "updated_at")


class AcademicYearSerializer(ScopedRelations, serializers.ModelSerializer):
    name = serializers.CharField(max_length=20)

    def create(self, validated_data):
        return super().create(dict(validated_data, workspace_id=self.scope_id))

    def validate_name(self, value):
        matches = AcademicYear.objects.filter(workspace_id=self.scope_id, name=value)
        if matches.exclude(pk=getattr(self.instance, "pk", None)).exists():
            raise serializers.ValidationError("Academic year already exists.")
        return value

    class Meta:
        model = AcademicYear
        fields = (
            "id", "name", "start_date", "end_date", "is_current", "created_at", "updated_at"
        )
        read_only_fields = ("id", "created_at", "updated_at")

    def validate(self, attrs):
        start_date = attrs.get("start_date", getattr(self.instance, "start_date", None))
        end_date = attrs.get("end_date", getattr(self.instance, "end_date", None))
        if start_date and end_date and end_date <= start_date:
            raise serializers.ValidationError(
                {"end_date": "End date must be after start date."}
            )

        is_current = attrs.get("is_current", getattr(self.instance, "is_current", False))
        current_years = AcademicYear.objects.filter(is_current=True, workspace_id=self.scope_id)
        if self.instance:
            current_years = current_years.exclude(pk=self.instance.pk)
        if is_current and current_years.exists():
            raise serializers.ValidationError(
                {"is_current": "Another academic year is already marked current."}
            )
        return attrs


class SemesterSerializer(ScopedRelations, serializers.ModelSerializer):
    number = serializers.IntegerField(min_value=1)

    class Meta:
        model = Semester
        fields = (
            "id", "academic_year", "number", "name", "start_date", "end_date",
            "created_at", "updated_at"
        )
        read_only_fields = ("id", "created_at", "updated_at")

    def validate(self, attrs):
        academic_year = attrs.get(
            "academic_year", getattr(self.instance, "academic_year", None)
        )
        start_date = attrs.get("start_date", getattr(self.instance, "start_date", None))
        end_date = attrs.get("end_date", getattr(self.instance, "end_date", None))
        errors = {}
        if start_date and end_date and end_date <= start_date:
            errors["end_date"] = "End date must be after start date."
        if academic_year and start_date and start_date < academic_year.start_date:
            errors["start_date"] = "Semester must start within its academic year."
        if academic_year and end_date and end_date > academic_year.end_date:
            errors["end_date"] = "Semester must end within its academic year."
        if errors:
            raise serializers.ValidationError(errors)
        return attrs


class ClassSectionSerializer(ScopedRelations, serializers.ModelSerializer):
    capacity = serializers.IntegerField(
        min_value=1, max_value=32767, allow_null=True, required=False
    )

    class Meta:
        model = ClassSection
        fields = (
            "id", "department", "academic_year", "semester", "name", "section",
            "capacity", "is_active", "created_at", "updated_at"
        )
        read_only_fields = ("id", "created_at", "updated_at")

    def validate(self, attrs):
        department = attrs.get("department", getattr(self.instance, "department", None))
        academic_year = attrs.get(
            "academic_year", getattr(self.instance, "academic_year", None)
        )
        semester = attrs.get("semester", getattr(self.instance, "semester", None))
        errors = {}
        request = self.context.get("request")
        if (
            request
            and request.user.role == User.Role.HOD
            and department
            and department.pk != request.user.department_id
        ):
            errors["department"] = "You can manage classes only in your department."
        if semester and academic_year and semester.academic_year_id != academic_year.pk:
            errors["semester"] = "Semester must belong to the selected academic year."
        if all((department, academic_year, semester)):
            duplicate = ClassSection.objects.filter(
                department=department,
                academic_year=academic_year,
                semester=semester,
                name=attrs.get("name", getattr(self.instance, "name", None)),
                section=attrs.get("section", getattr(self.instance, "section", None)),
            )
            if self.instance:
                duplicate = duplicate.exclude(pk=self.instance.pk)
            if duplicate.exists():
                errors["section"] = "This class and section already exists for the selected term."
        if errors:
            raise serializers.ValidationError(errors)
        return attrs


class SubjectSerializer(ScopedRelations, serializers.ModelSerializer):
    credits = serializers.IntegerField(min_value=1, max_value=32767, required=False)

    class Meta:
        model = Subject
        fields = (
            "id", "department", "semester", "code", "name", "credits", "is_active",
            "created_at", "updated_at"
        )
        read_only_fields = ("id", "created_at", "updated_at")

    def validate(self, attrs):
        department = attrs.get("department", getattr(self.instance, "department", None))
        semester = attrs.get("semester", getattr(self.instance, "semester", None))
        code = attrs.get("code", getattr(self.instance, "code", None))
        name = attrs.get("name", getattr(self.instance, "name", None))
        errors = {}
        request = self.context.get("request")
        if (
            request
            and request.user.role == User.Role.HOD
            and department
            and department.pk != request.user.department_id
        ):
            errors["department"] = "You can manage subjects only in your department."
        if department and code:
            same_code = Subject.objects.filter(department=department, code=code)
            if self.instance:
                same_code = same_code.exclude(pk=self.instance.pk)
            if same_code.exists():
                errors["code"] = "This subject code is already used in the department."
        if department and semester and name:
            same_name = Subject.objects.filter(
                department=department, semester=semester, name=name
            )
            if self.instance:
                same_name = same_name.exclude(pk=self.instance.pk)
            if same_name.exists():
                errors["name"] = "This subject name is already used for the term."
        if errors:
            raise serializers.ValidationError(errors)
        return attrs
