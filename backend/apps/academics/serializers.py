from rest_framework import serializers

from .models import AcademicYear, Department, Semester


class DepartmentSerializer(serializers.ModelSerializer):
    class Meta:
        model = Department
        fields = (
            "id", "name", "code", "description", "is_active", "created_at", "updated_at"
        )
        read_only_fields = ("id", "created_at", "updated_at")


class AcademicYearSerializer(serializers.ModelSerializer):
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
        current_years = AcademicYear.objects.filter(is_current=True)
        if self.instance:
            current_years = current_years.exclude(pk=self.instance.pk)
        if is_current and current_years.exists():
            raise serializers.ValidationError(
                {"is_current": "Another academic year is already marked current."}
            )
        return attrs


class SemesterSerializer(serializers.ModelSerializer):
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
