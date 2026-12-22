import csv

from django.db.models import Count, F, Q
from django.db.models.functions import ExtractMonth, ExtractYear
from django.http import HttpResponse, StreamingHttpResponse
from django.utils.dateparse import parse_date
from rest_framework import serializers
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
from apps.attendance.models import AttendanceRecord

from .exporters import pdf_bytes, xlsx_bytes


class _CsvEcho:
    def write(self, value):
        return value


class AttendanceReportView(APIView):
    permission_classes = (IsHODOrTeacher,)
    csv_header = (
        "date",
        "period",
        "student_id",
        "student_name",
        "roll_number",
        "department",
        "class_name",
        "section",
        "subject_code",
        "subject_name",
        "status",
        "note",
    )

    @extend_schema(
        parameters=[
            OpenApiParameter(name, OpenApiTypes.INT, OpenApiParameter.QUERY)
            for name in (
                "assignment",
                "class_section",
                "department",
                "subject",
                "student",
                "period",
            )
        ] + [
            OpenApiParameter(name, OpenApiTypes.DATE, OpenApiParameter.QUERY)
            for name in ("date", "date_from", "date_to")
        ] + [
            OpenApiParameter(
                "status", OpenApiTypes.STR, OpenApiParameter.QUERY,
                enum=("present", "absent", "late", "excused"),
            ),
            OpenApiParameter(
                "export", OpenApiTypes.STR, OpenApiParameter.QUERY,
                enum=("json", "csv", "xlsx", "pdf"),
            ),
        ],
        responses={
            (200, "application/json"): inline_serializer(
                name="AttendanceReportResponse",
                fields={
                    "count": serializers.IntegerField(),
                    "summary": serializers.DictField(child=serializers.IntegerField()),
                    "results": serializers.ListField(child=serializers.DictField()),
                },
            ),
            (200, "text/csv"): OpenApiTypes.BINARY,
            (
                200,
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            ): OpenApiTypes.BINARY,
            (200, "application/pdf"): OpenApiTypes.BINARY,
        },
    )
    def get(self, request, *args, **kwargs):
        queryset = AttendanceRecord.objects.select_related(
            "student",
            "assignment__class_section__department",
            "assignment__subject",
            "assignment__teacher__user",
        )
        user = request.user
        if is_local_single_teacher(user) or user.is_superuser:
            pass
        elif user.role == User.Role.HOD:
            queryset = queryset.filter(
                assignment__class_section__department_id=user.department_id
            )
        else:
            queryset = queryset.filter(
                assignment__teacher__user=user,
                assignment__teacher__is_active=True,
                assignment__is_active=True,
            )

        integer_filters = {
            "assignment": "assignment_id",
            "class_section": "assignment__class_section_id",
            "department": "assignment__class_section__department_id",
            "subject": "assignment__subject_id",
            "student": "student_id",
        }
        for parameter, lookup in integer_filters.items():
            value = request.query_params.get(parameter)
            if value is None:
                continue
            if not value.isdigit():
                raise ValidationError({parameter: "Enter a valid integer ID."})
            queryset = queryset.filter(**{lookup: value})

        period_value = request.query_params.get("period")
        if period_value is not None:
            if not period_value.isdigit() or not (
                AttendanceRecord.MIN_PERIOD
                <= int(period_value)
                <= AttendanceRecord.MAX_PERIOD
            ):
                raise ValidationError({"period": "Period must be between 1 and 12."})
            queryset = queryset.filter(period=int(period_value))

        start_date = self._date_filter(request.query_params.get("date_from"), "date_from")
        end_date = self._date_filter(request.query_params.get("date_to"), "date_to")
        exact_date = self._date_filter(request.query_params.get("date"), "date")
        if start_date and end_date and end_date < start_date:
            raise ValidationError({"date_to": "Must be on or after date_from."})
        if start_date:
            queryset = queryset.filter(date__gte=start_date)
        if end_date:
            queryset = queryset.filter(date__lte=end_date)
        if exact_date:
            queryset = queryset.filter(date=exact_date)

        attendance_status = request.query_params.get("status")
        if attendance_status:
            if attendance_status not in AttendanceRecord.Status.values:
                raise ValidationError({"status": "Choose present, absent, late, or excused."})
            queryset = queryset.filter(status=attendance_status)

        queryset = queryset.order_by(
            "date", "period", "assignment__class_section__name", "student__roll_number"
        )
        export = request.query_params.get("export", "json").lower()
        if export not in {"json", "csv", "xlsx", "pdf"}:
            raise ValidationError({"export": "Choose json, csv, xlsx, or pdf."})
        if export == "csv":
            return self._csv_response(queryset)
        if export in {"xlsx", "pdf"}:
            rows = self._export_rows(queryset)
            if export == "xlsx":
                response = HttpResponse(
                    xlsx_bytes(self.csv_header, rows),
                    content_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                )
                response["Content-Disposition"] = (
                    'attachment; filename="attendalert-attendance.xlsx"'
                )
                return response
            response = HttpResponse(
                pdf_bytes(
                    self.csv_header,
                    rows,
                    filters=self._pdf_filters(request.query_params),
                ),
                content_type="application/pdf",
            )
            response["Content-Disposition"] = (
                'attachment; filename="attendalert-attendance.pdf"'
            )
            return response

        records = [self._row(record) for record in queryset]
        counts = {value: 0 for value in AttendanceRecord.Status.values}
        for record in records:
            counts[record["status"]] += 1
        return Response({"count": len(records), "summary": counts, "results": records})

    def _date_filter(self, value, field):
        if value is None:
            return None
        parsed = parse_date(value)
        if parsed is None:
            raise ValidationError({field: "Use an ISO date in YYYY-MM-DD format."})
        return parsed

    def _row(self, record):
        section = record.assignment.class_section
        subject = record.assignment.subject
        return {
            "date": record.date.isoformat(),
            "period": record.period,
            "student_id": record.student.student_id,
            "student_name": record.student.full_name,
            "roll_number": record.student.roll_number,
            "department": section.department.code,
            "class_name": section.name,
            "section": section.section,
            "subject_code": subject.code,
            "subject_name": subject.name,
            "status": record.status,
            "note": record.note,
        }

    def _export_rows(self, queryset):
        for record in queryset.iterator(chunk_size=1000):
            values = self._row(record)
            yield [values[field] for field in self.csv_header]

    def _pdf_filters(self, query_params):
        labels = (
            ("assignment", "assignment"),
            ("class_section", "class"),
            ("department", "department"),
            ("subject", "subject"),
            ("student", "student"),
            ("period", "period"),
            ("date", "date"),
            ("date_from", "date from"),
            ("date_to", "date to"),
            ("status", "status"),
        )
        applied = [
            f"{label}: {query_params[key]}"
            for key, label in labels
            if query_params.get(key)
        ]
        return ("Applied filters: " + ", ".join(applied),) if applied else (
            "Applied filters: all available records",
        )

    def _csv_response(self, queryset):
        writer = csv.writer(_CsvEcho())

        def rows():
            yield writer.writerow(self.csv_header)
            for record in queryset.iterator(chunk_size=1000):
                values = self._row(record)
                yield writer.writerow(
                    [self._safe_csv_value(values[field]) for field in self.csv_header]
                )

        response = StreamingHttpResponse(rows(), content_type="text/csv; charset=utf-8")
        response["Content-Disposition"] = 'attachment; filename="attendalert-attendance.csv"'
        return response

    def _safe_csv_value(self, value):
        if isinstance(value, str) and value.lstrip(" \t\r\n")[:1] in {"=", "+", "-", "@"}:
            return f"'{value}"
        return value


class AttendanceSummaryReportView(APIView):
    """Grouped attendance totals with the same HOD and teacher visibility rules."""

    permission_classes = (IsHODOrTeacher,)
    groupings = {
        "day": ("day",),
        "period": ("period_number",),
        "month": ("month_year", "month_number"),
        "student": ("student_pk", "student_identifier", "student_name"),
        "subject": ("subject_id", "subject_code", "subject_name"),
        "class": ("class_id", "class_name", "section", "department_code"),
        "department": ("department_id", "department_code", "department_name"),
    }

    @extend_schema(
        parameters=[
            OpenApiParameter(
                "group_by", OpenApiTypes.STR, OpenApiParameter.QUERY,
                enum=("day", "period", "month", "student", "subject", "class", "department"),
            ),
            *[
                OpenApiParameter(name, OpenApiTypes.INT, OpenApiParameter.QUERY)
                for name in (
                    "assignment",
                    "class_section",
                    "department",
                    "subject",
                    "student",
                    "period",
                )
            ],
            OpenApiParameter("date_from", OpenApiTypes.DATE, OpenApiParameter.QUERY),
            OpenApiParameter("date_to", OpenApiTypes.DATE, OpenApiParameter.QUERY),
        ],
        responses=inline_serializer(
            name="AttendanceSummaryReportResponse",
            fields={
                "group_by": serializers.CharField(),
                "count": serializers.IntegerField(),
                "results": serializers.ListField(child=serializers.DictField()),
            },
        ),
    )
    def get(self, request, *args, **kwargs):
        group_by = request.query_params.get("group_by", "day")
        if group_by not in self.groupings:
            raise ValidationError(
                {
                    "group_by": (
                        "Choose day, period, month, student, subject, class, or department."
                    )
                }
            )

        queryset = AttendanceRecord.objects.select_related(
            "student",
            "assignment__subject",
            "assignment__class_section__department",
            "assignment__teacher__user",
        )
        user = request.user
        if is_local_single_teacher(user) or user.is_superuser:
            pass
        elif user.role == User.Role.HOD:
            queryset = queryset.filter(
                assignment__class_section__department_id=user.department_id
            )
        else:
            queryset = queryset.filter(
                assignment__teacher__user=user,
                assignment__teacher__is_active=True,
                assignment__is_active=True,
            )

        filters = {
            "assignment": "assignment_id",
            "class_section": "assignment__class_section_id",
            "department": "assignment__class_section__department_id",
            "subject": "assignment__subject_id",
            "student": "student_id",
        }
        for parameter, lookup in filters.items():
            value = request.query_params.get(parameter)
            if value is not None:
                if not value.isdigit():
                    raise ValidationError({parameter: "Enter a valid integer ID."})
                queryset = queryset.filter(**{lookup: value})

        period_value = request.query_params.get("period")
        if period_value is not None:
            if not period_value.isdigit() or not (
                AttendanceRecord.MIN_PERIOD
                <= int(period_value)
                <= AttendanceRecord.MAX_PERIOD
            ):
                raise ValidationError({"period": "Period must be between 1 and 12."})
            queryset = queryset.filter(period=int(period_value))

        start = self._parse_date(request.query_params.get("date_from"), "date_from")
        end = self._parse_date(request.query_params.get("date_to"), "date_to")
        if start and end and end < start:
            raise ValidationError({"date_to": "Must be on or after date_from."})
        if start:
            queryset = queryset.filter(date__gte=start)
        if end:
            queryset = queryset.filter(date__lte=end)

        keys = self.groupings[group_by]
        expressions = {
            "day": F("date"),
            "period_number": "period",
            "month_year": ExtractYear("date"),
            "month_number": ExtractMonth("date"),
            "student_pk": "student_id",
            "student_identifier": "student__student_id",
            "student_name": "student__full_name",
            "subject_id": "assignment__subject_id",
            "subject_code": "assignment__subject__code",
            "subject_name": "assignment__subject__name",
            "class_id": "assignment__class_section_id",
            "class_name": "assignment__class_section__name",
            "section": "assignment__class_section__section",
            "department_code": "assignment__class_section__department__code",
            "department_id": "assignment__class_section__department_id",
            "department_name": "assignment__class_section__department__name",
        }
        groups = queryset.values(
            **{
                key: expressions[key]
                if key in {"day", "month_year", "month_number"}
                else F(expressions[key])
                for key in keys
            }
        ).annotate(
            total=Count("id"),
            present=Count("id", filter=Q(status=AttendanceRecord.Status.PRESENT)),
            absent=Count("id", filter=Q(status=AttendanceRecord.Status.ABSENT)),
            late=Count("id", filter=Q(status=AttendanceRecord.Status.LATE)),
            excused=Count("id", filter=Q(status=AttendanceRecord.Status.EXCUSED)),
            eligible=Count(
                "id",
                filter=Q(
                    status__in=(
                        AttendanceRecord.Status.PRESENT,
                        AttendanceRecord.Status.LATE,
                        AttendanceRecord.Status.ABSENT,
                    )
                ),
            ),
        ).order_by(*keys)

        results = []
        for group in groups:
            eligible = group.pop("eligible")
            if "month_year" in group:
                year = group.pop("month_year")
                month = group.pop("month_number")
                group["month"] = f"{year:04d}-{month:02d}-01"
            if "period_number" in group:
                group["period"] = group.pop("period_number")
            if "student_identifier" in group:
                group["student_id"] = group.pop("student_identifier")
            group["attendance_percentage"] = (
                round((group["present"] + group["late"]) * 100 / eligible, 2)
                if eligible
                else 0.0
            )
            results.append(group)
        return Response({"group_by": group_by, "count": len(results), "results": results})

    @staticmethod
    def _parse_date(value, field):
        if value is None:
            return None
        parsed = parse_date(value)
        if parsed is None:
            raise ValidationError({field: "Use an ISO date in YYYY-MM-DD format."})
        return parsed
