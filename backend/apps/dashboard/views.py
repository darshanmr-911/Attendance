from datetime import date, timedelta
from decimal import Decimal

from django.conf import settings
from django.db.models import Count, F, Q
from django.db.models.functions import ExtractMonth, ExtractYear
from django.utils import timezone
from rest_framework import serializers
from rest_framework.response import Response
from rest_framework.views import APIView
from drf_spectacular.utils import extend_schema, inline_serializer

from apps.academics.models import ClassSection, Department, Subject
from apps.assignments.models import TeachingAssignment
from apps.attendance.models import AttendanceRecord
from apps.authentication.models import User
from apps.authentication.permissions import IsHODOrTeacher, is_local_single_teacher
from apps.people.models import Student, StudentSubjectEnrollment, TeacherProfile


class DashboardSummaryView(APIView):
    permission_classes = (IsHODOrTeacher,)

    @extend_schema(
        responses=inline_serializer(
            name="DashboardSummaryResponse",
            fields={
                "role": serializers.ChoiceField(choices=("hod", "teacher")),
                "counts": inline_serializer(
                    name="DashboardEntityCounts",
                    fields={
                        name: serializers.IntegerField()
                        for name in (
                            "students",
                            "teachers",
                            "classes",
                            "subjects",
                            "departments",
                        )
                    },
                ),
                "today": inline_serializer(
                    name="DashboardTodayAttendance",
                    fields={
                        **{
                            name: serializers.IntegerField()
                            for name in ("present", "late", "absent", "excused")
                        },
                        "eligible_sessions": serializers.IntegerField(),
                        "attended_sessions": serializers.IntegerField(),
                        "attendance_percentage": serializers.CharField(allow_null=True),
                    },
                ),
                "shortage_count": serializers.IntegerField(),
                "recent_activity": serializers.ListField(
                    child=inline_serializer(
                        name="DashboardDailyAttendance",
                        fields={
                            "date": serializers.DateField(),
                            **{
                                name: serializers.IntegerField()
                                for name in ("present", "late", "absent", "excused")
                            },
                        },
                    )
                ),
                "monthly_activity": serializers.ListField(
                    child=inline_serializer(
                        name="DashboardMonthlyAttendance",
                        fields={
                            "month": serializers.CharField(),
                            **{
                                name: serializers.IntegerField()
                                for name in ("present", "late", "absent", "excused")
                            },
                            "eligible_sessions": serializers.IntegerField(),
                            "attended_sessions": serializers.IntegerField(),
                            "attendance_percentage": serializers.CharField(allow_null=True),
                        },
                    )
                ),
            },
        )
    )
    def get(self, request, *args, **kwargs):
        user = request.user
        is_hod = user.role == User.Role.HOD
        assignments = TeachingAssignment.objects.filter(
            is_active=True, class_section__is_active=True
        )
        if is_local_single_teacher(user):
            pass
        elif user.is_superuser:
            assignments = assignments.filter(teacher__is_active=True)
        elif user.role == User.Role.HOD:
            assignments = assignments.filter(teacher__is_active=True)
            assignments = assignments.filter(class_section__department_id=user.department_id)
        else:
            assignments = assignments.filter(
                teacher__user=user, teacher__is_active=True
            )

        if is_local_single_teacher(user) or user.is_superuser:
            student_count = Student.objects.filter(is_active=True).count()
            teacher_count = TeacherProfile.objects.filter(is_active=True).count()
            class_count = ClassSection.objects.filter(is_active=True).count()
            subject_count = Subject.objects.filter(is_active=True).count()
            department_count = Department.objects.filter(is_active=True).count()
        elif user.role == User.Role.HOD:
            student_count = Student.objects.filter(
                is_active=True, class_section__department_id=user.department_id
            ).count()
            teacher_count = TeacherProfile.objects.filter(
                is_active=True, department_id=user.department_id
            ).count()
            class_count = ClassSection.objects.filter(
                is_active=True, department_id=user.department_id
            ).count()
            subject_count = Subject.objects.filter(
                is_active=True, department_id=user.department_id
            ).count()
            department_count = Department.objects.filter(
                pk=user.department_id, is_active=True
            ).count()
        else:
            student_count = StudentSubjectEnrollment.objects.filter(
                is_active=True,
                student__is_active=True,
                subject__teaching_assignments__in=assignments,
            ).values("student_id").distinct().count()
            teacher_count = 1 if assignments.exists() else 0
            class_count = assignments.values("class_section_id").distinct().count()
            subject_count = assignments.values("subject_id").distinct().count()
            department_count = assignments.values("class_section__department_id").distinct().count()

        records = AttendanceRecord.objects.filter(assignment__in=assignments)
        today = timezone.localdate()
        today_records = records.filter(date=today)
        today_totals = today_records.aggregate(
            present=Count("id", filter=Q(status=AttendanceRecord.Status.PRESENT)),
            late=Count("id", filter=Q(status=AttendanceRecord.Status.LATE)),
            absent=Count("id", filter=Q(status=AttendanceRecord.Status.ABSENT)),
            excused=Count("id", filter=Q(status=AttendanceRecord.Status.EXCUSED)),
        )
        eligible_today = today_totals["present"] + today_totals["late"] + today_totals["absent"]
        attended_today = today_totals["present"] + today_totals["late"]

        activity_start = today - timedelta(days=6)
        activity = records.filter(date__gte=activity_start, date__lte=today).values("date").annotate(
            present=Count("id", filter=Q(status=AttendanceRecord.Status.PRESENT)),
            late=Count("id", filter=Q(status=AttendanceRecord.Status.LATE)),
            absent=Count("id", filter=Q(status=AttendanceRecord.Status.ABSENT)),
            excused=Count("id", filter=Q(status=AttendanceRecord.Status.EXCUSED)),
        ).order_by("date")

        first_month_index = today.year * 12 + today.month - 1 - 11
        monthly_start = date(first_month_index // 12, first_month_index % 12 + 1, 1)
        monthly_rows = records.filter(
            date__gte=monthly_start, date__lte=today
        ).annotate(
            year=ExtractYear("date"), month=ExtractMonth("date")
        ).values("year", "month").annotate(
            present=Count("id", filter=Q(status=AttendanceRecord.Status.PRESENT)),
            late=Count("id", filter=Q(status=AttendanceRecord.Status.LATE)),
            absent=Count("id", filter=Q(status=AttendanceRecord.Status.ABSENT)),
            excused=Count("id", filter=Q(status=AttendanceRecord.Status.EXCUSED)),
        )
        monthly_counts = {(row["year"], row["month"]): row for row in monthly_rows}
        monthly_activity = []
        for offset in range(12):
            month_index = first_month_index + offset
            year, month = divmod(month_index, 12)
            month += 1
            row = monthly_counts.get((year, month), {})
            counts = {
                key: row.get(key, 0)
                for key in ("present", "late", "absent", "excused")
            }
            eligible = counts["present"] + counts["late"] + counts["absent"]
            attended = counts["present"] + counts["late"]
            monthly_activity.append(
                {
                    "month": f"{year:04d}-{month:02d}",
                    **counts,
                    "eligible_sessions": eligible,
                    "attended_sessions": attended,
                    "attendance_percentage": (
                        str(
                            (Decimal(attended * 100) / eligible).quantize(
                                Decimal("0.01")
                            )
                        )
                        if eligible
                        else None
                    ),
                }
            )

        student_assignment_attendance = records.filter(
            student__is_active=True,
            student__subject_enrollments__is_active=True,
            student__subject_enrollments__subject_id=F("assignment__subject_id"),
        ).values("assignment_id", "student_id").annotate(
            eligible=Count("id", filter=Q(status__in=(
                AttendanceRecord.Status.PRESENT,
                AttendanceRecord.Status.LATE,
                AttendanceRecord.Status.ABSENT,
            ))),
            attended=Count("id", filter=Q(status__in=(
                AttendanceRecord.Status.PRESENT, AttendanceRecord.Status.LATE
            ))),
        )
        shortage_count = sum(
            row["eligible"] > 0
            and Decimal(row["attended"] * 100) / row["eligible"] < Decimal(str(settings.ATTENDANCE_SHORTAGE_THRESHOLD))
            for row in student_assignment_attendance
        )

        return Response({
            "role": "hod" if is_hod else "teacher",
            "counts": {
                "students": student_count,
                "teachers": teacher_count,
                "classes": class_count,
                "subjects": subject_count,
                "departments": department_count,
            },
            "today": {
                **today_totals,
                "eligible_sessions": eligible_today,
                "attended_sessions": attended_today,
                "attendance_percentage": (
                    str((Decimal(attended_today * 100) / eligible_today).quantize(Decimal("0.01")))
                    if eligible_today else None
                ),
            },
            "shortage_count": shortage_count,
            "recent_activity": [
                {"date": row["date"].isoformat(), **{key: row[key] for key in ("present", "late", "absent", "excused")}}
                for row in activity
            ],
            "monthly_activity": monthly_activity,
        })
