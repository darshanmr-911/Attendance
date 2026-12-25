from django.db import IntegrityError, transaction
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView
from drf_spectacular.utils import extend_schema

from apps.authentication.models import User
from apps.authentication.permissions import IsHODOrTeacher, is_local_single_teacher
from apps.assignments.models import TeachingAssignment
from apps.notifications.services import queue_attendance_notification

from .audit import attendance_snapshot
from .bulk_serializers import AttendanceBatchSerializer
from .models import AttendanceAuditEvent, AttendanceRecord
from .serializers import AttendanceRecordSerializer


class AttendanceBatchView(APIView):
    permission_classes = (IsHODOrTeacher,)

    @extend_schema(
        request=AttendanceBatchSerializer,
        responses={201: AttendanceRecordSerializer(many=True)},
    )
    def post(self, request, *args, **kwargs):
        user = request.user
        if not is_local_single_teacher(user) and not user.is_superuser:
            assignment_id = request.data.get("assignment")
            try:
                assignment = TeachingAssignment.objects.select_related("teacher__user").get(
                    pk=assignment_id
                )
            except (TypeError, ValueError, TeachingAssignment.DoesNotExist):
                assignment = None
            if assignment and user.role == User.Role.HOD and (
                assignment.class_section.department_id != user.department_id
            ):
                raise PermissionDenied("HODs can mark attendance only in their department.")
            if assignment and user.role == User.Role.TEACHER and (
                not assignment.teacher_id
                or assignment.teacher.user_id != user.pk
                or not assignment.teacher.is_active
            ):
                raise PermissionDenied(
                    "Teachers can only mark attendance for their own active assignments."
                )

        serializer = AttendanceBatchSerializer(data=request.data, context={"request": request})
        serializer.is_valid(raise_exception=True)
        assignment = serializer.validated_data["assignment"]
        if user.role == User.Role.HOD and assignment.class_section.department_id != user.department_id:
            raise PermissionDenied("HODs can mark attendance only in their department.")
        if not is_local_single_teacher(user) and user.role == User.Role.TEACHER:
            if (
                not assignment.teacher_id
                or assignment.teacher.user_id != user.pk
                or not assignment.teacher.is_active
            ):
                raise PermissionDenied("Teachers can only mark attendance for their own active assignments.")

        batch = serializer.validated_data
        try:
            with transaction.atomic():
                records = AttendanceRecord.objects.bulk_create(
                    [
                        AttendanceRecord(
                            assignment=assignment,
                            student=item["student"],
                            date=batch["date"],
                            period=batch["period"],
                            status=item["status"],
                            note=item.get("note", ""),
                        )
                        for item in batch["records"]
                    ]
                )
                audit_events = AttendanceAuditEvent.objects.bulk_create(
                    [
                        AttendanceAuditEvent(
                            attendance_record=record,
                            assignment=assignment,
                            actor=None if is_local_single_teacher(user) else user,
                            action=AttendanceAuditEvent.Action.CREATED,
                            new_values=attendance_snapshot(record),
                        )
                        for record in records
                    ]
                )
                for record, audit_event in zip(records, audit_events):
                    queue_attendance_notification(record, submission_id=audit_event.pk)
        except IntegrityError as exc:
            raise ValidationError(
                {
                    "records": {
                        "non_field_errors": [
                            "Attendance already exists for one or more students on this date and period."
                        ]
                    }
                }
            ) from exc
        return Response(
            AttendanceRecordSerializer(records, many=True).data,
            status=201,
        )
