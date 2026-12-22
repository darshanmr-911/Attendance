from decimal import Decimal, InvalidOperation

from django.conf import settings
from django.db.models import Count, Q
from django.utils.dateparse import parse_date
from rest_framework import serializers, status
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView
from drf_spectacular.utils import (
    OpenApiParameter,
    OpenApiTypes,
    extend_schema,
    inline_serializer,
)

from apps.authentication.models import User
from apps.authentication.permissions import IsHODOrTeacher, is_local_single_teacher

from .models import AttendanceRecord


def _optional_date(params, name):
    value = params.get(name)
    if value is None:
        return None
    parsed = parse_date(value)
    if parsed is None:
        raise ValidationError({name: "Use an ISO date in YYYY-MM-DD format."})
    return parsed


class AttendanceShortageView(APIView):
    permission_classes = (IsHODOrTeacher,)

    @extend_schema(
        parameters=[
            OpenApiParameter("threshold", OpenApiTypes.STR, OpenApiParameter.QUERY),
            OpenApiParameter("date_from", OpenApiTypes.DATE, OpenApiParameter.QUERY),
            OpenApiParameter("date_to", OpenApiTypes.DATE, OpenApiParameter.QUERY),
            OpenApiParameter("assignment", OpenApiTypes.INT, OpenApiParameter.QUERY),
            OpenApiParameter("class_section", OpenApiTypes.INT, OpenApiParameter.QUERY),
            OpenApiParameter("subject", OpenApiTypes.INT, OpenApiParameter.QUERY),
            OpenApiParameter("period", OpenApiTypes.INT, OpenApiParameter.QUERY),
        ],
        responses=inline_serializer(
            name="AttendanceShortageResponse",
            fields={
                "threshold": serializers.CharField(),
                "shortages": serializers.ListField(
                    child=inline_serializer(
                        name="AttendanceShortage",
                        fields={
                            "assignment": serializers.IntegerField(),
                            "class_section": inline_serializer(
                                name="AttendanceShortageClass",
                                fields={
                                    "id": serializers.IntegerField(),
                                    "name": serializers.CharField(),
                                    "section": serializers.CharField(),
                                },
                            ),
                            "subject": inline_serializer(
                                name="AttendanceShortageSubject",
                                fields={
                                    "id": serializers.IntegerField(),
                                    "code": serializers.CharField(),
                                    "name": serializers.CharField(),
                                },
                            ),
                            "student": inline_serializer(
                                name="AttendanceShortageStudent",
                                fields={
                                    "id": serializers.IntegerField(),
                                    "student_id": serializers.CharField(),
                                    "full_name": serializers.CharField(),
                                    "roll_number": serializers.CharField(),
                                },
                            ),
                            "attended_sessions": serializers.IntegerField(),
                            "eligible_sessions": serializers.IntegerField(),
                            "attendance_percentage": serializers.CharField(),
                            "threshold": serializers.CharField(),
                        },
                    )
                ),
            },
        )
    )
    def get(self, request, *args, **kwargs):
        threshold_value = request.query_params.get(
            "threshold", settings.ATTENDANCE_SHORTAGE_THRESHOLD
        )
        try:
            threshold = Decimal(threshold_value)
        except (InvalidOperation, TypeError):
            raise ValidationError({"threshold": "Enter a number between 0 and 100."})
        if not threshold.is_finite() or not Decimal("0") <= threshold <= Decimal("100"):
            raise ValidationError({"threshold": "Enter a number between 0 and 100."})

        start_date = _optional_date(request.query_params, "date_from")
        end_date = _optional_date(request.query_params, "date_to")
        if start_date and end_date and end_date < start_date:
            raise ValidationError({"date_to": "Must be on or after date_from."})

        user = request.user
        records = AttendanceRecord.objects.filter(
            student__is_active=True,
            assignment__is_active=True,
            assignment__class_section__is_active=True,
        )
        if is_local_single_teacher(user) or user.is_superuser:
            pass
        elif user.role == User.Role.HOD:
            records = records.filter(
                assignment__class_section__department_id=user.department_id
            )
        else:
            records = records.filter(
                assignment__teacher__user=user, assignment__teacher__is_active=True
            )
        params = request.query_params
        for key, lookup in (
            ("assignment", "assignment_id"),
            ("class_section", "assignment__class_section_id"),
            ("subject", "assignment__subject_id"),
        ):
            value = params.get(key)
            if value:
                if not value.isdigit():
                    raise ValidationError({key: "Enter a valid integer ID."})
                records = records.filter(**{lookup: value})
        period_value = params.get("period")
        if period_value:
            if not period_value.isdigit() or not (
                AttendanceRecord.MIN_PERIOD
                <= int(period_value)
                <= AttendanceRecord.MAX_PERIOD
            ):
                raise ValidationError({"period": "Period must be between 1 and 12."})
            records = records.filter(period=int(period_value))
        if start_date:
            records = records.filter(date__gte=start_date)
        if end_date:
            records = records.filter(date__lte=end_date)

        rows = records.values(
            "assignment_id",
            "assignment__class_section_id",
            "assignment__class_section__name",
            "assignment__class_section__section",
            "assignment__subject_id",
            "assignment__subject__code",
            "assignment__subject__name",
            "student_id",
            "student__student_id",
            "student__full_name",
            "student__roll_number",
        ).annotate(
            eligible_sessions=Count(
                "id",
                filter=Q(
                    status__in=(
                        AttendanceRecord.Status.PRESENT,
                        AttendanceRecord.Status.ABSENT,
                        AttendanceRecord.Status.LATE,
                    )
                ),
            ),
            attended_sessions=Count(
                "id",
                filter=Q(
                    status__in=(AttendanceRecord.Status.PRESENT, AttendanceRecord.Status.LATE)
                ),
            ),
        ).order_by("assignment__class_section__name", "student__roll_number")

        results = []
        for row in rows:
            eligible = row["eligible_sessions"]
            if not eligible:
                continue
            attended = row["attended_sessions"]
            raw_percentage = Decimal(attended) * Decimal("100") / Decimal(eligible)
            if raw_percentage >= threshold:
                continue
            percentage = raw_percentage.quantize(Decimal("0.01"))
            results.append(
                {
                    "assignment": row["assignment_id"],
                    "class_section": {
                        "id": row["assignment__class_section_id"],
                        "name": row["assignment__class_section__name"],
                        "section": row["assignment__class_section__section"],
                    },
                    "subject": {
                        "id": row["assignment__subject_id"],
                        "code": row["assignment__subject__code"],
                        "name": row["assignment__subject__name"],
                    },
                    "student": {
                        "id": row["student_id"],
                        "student_id": row["student__student_id"],
                        "full_name": row["student__full_name"],
                        "roll_number": row["student__roll_number"],
                    },
                    "attended_sessions": attended,
                    "eligible_sessions": eligible,
                    "attendance_percentage": str(percentage),
                    "threshold": str(threshold),
                }
            )
        return Response(
            {"threshold": str(threshold), "shortages": results}, status=status.HTTP_200_OK
        )
