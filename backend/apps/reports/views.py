import csv

from django.http import HttpResponse, StreamingHttpResponse
from django.utils.dateparse import parse_date
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.authentication.models import User
from apps.authentication.permissions import IsHODOrTeacher
from apps.attendance.models import AttendanceRecord

from .exporters import pdf_bytes, xlsx_bytes


class _CsvEcho:
    def write(self, value):
        return value


class AttendanceReportView(APIView):
    permission_classes = (IsHODOrTeacher,)
    csv_header = (
        "date",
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

    def get(self, request, *args, **kwargs):
        queryset = AttendanceRecord.objects.select_related(
            "student",
            "assignment__class_section__department",
            "assignment__subject",
            "assignment__teacher__user",
        )
        user = request.user
        if user.is_superuser:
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
            "date", "assignment__class_section__name", "student__roll_number"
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
