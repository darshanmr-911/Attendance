from django.db import transaction
from rest_framework.exceptions import PermissionDenied
from rest_framework.response import Response
from rest_framework.views import APIView
from drf_spectacular.utils import extend_schema

from apps.authentication.models import User
from apps.authentication.permissions import IsHODOrTeacher
from apps.assignments.models import TeachingAssignment
from apps.notifications.services import queue_absence_notification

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
        if not user.is_superuser:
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
                assignment.teacher.user_id != user.pk or not assignment.teacher.is_active
            ):
                raise PermissionDenied(
                    "Teachers can only mark attendance for their own active assignments."
                )

        serializer = AttendanceBatchSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        assignment = serializer.validated_data["assignment"]
        if user.role == User.Role.HOD and assignment.class_section.department_id != user.department_id:
            raise PermissionDenied("HODs can mark attendance only in their department.")
        if user.role == User.Role.TEACHER:
            if assignment.teacher.user_id != user.pk or not assignment.teacher.is_active:
                raise PermissionDenied("Teachers can only mark attendance for their own active assignments.")

        batch = serializer.validated_data
        with transaction.atomic():
            records = AttendanceRecord.objects.bulk_create(
                [
                    AttendanceRecord(
                        assignment=assignment,
                        student=item["student"],
                        date=batch["date"],
                        status=item["status"],
                        note=item.get("note", ""),
                    )
                    for item in batch["records"]
                ]
            )
            AttendanceAuditEvent.objects.bulk_create(
                [
                    AttendanceAuditEvent(
                        attendance_record=record,
                        assignment=assignment,
                        actor=user,
                        action=AttendanceAuditEvent.Action.CREATED,
                        new_values=attendance_snapshot(record),
                    )
                    for record in records
                ]
            )
            for record in records:
                queue_absence_notification(record)
        return Response(
            AttendanceRecordSerializer(records, many=True).data,
            status=201,
        )
