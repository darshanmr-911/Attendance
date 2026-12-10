from django.db import transaction
from rest_framework import serializers
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.viewsets import ModelViewSet
from rest_framework.views import APIView
from rest_framework.pagination import PageNumberPagination
from rest_framework.response import Response
from drf_spectacular.utils import (
    OpenApiParameter,
    OpenApiTypes,
    extend_schema,
    inline_serializer,
)

from apps.authentication.models import User
from apps.authentication.permissions import IsHODOrTeacher, is_local_single_teacher
from apps.assignments.models import TeachingAssignment
from apps.notifications.services import queue_attendance_notification
from .audit import attendance_snapshot, record_attendance_event
from .models import AttendanceAuditEvent, AttendanceRecord
from .serializers import AttendanceRecordSerializer
from .audit_serializers import AttendanceAuditEventSerializer


class AttendanceRecordViewSet(ModelViewSet):
    serializer_class = AttendanceRecordSerializer
    filterset_fields = ("assignment", "student", "date", "status")

    def _check_assignment_access(self, assignment_id):
        user = self.request.user
        if is_local_single_teacher(user):
            return
        if user.is_superuser:
            return
        try:
            assignment = TeachingAssignment.objects.select_related("teacher__user").get(
                pk=assignment_id
            )
        except (TypeError, ValueError, TeachingAssignment.DoesNotExist):
            return
        if user.role == User.Role.HOD:
            if assignment.class_section.department_id != user.department_id:
                raise PermissionDenied("HODs can manage attendance only in their department.")
            return
        if (
            not assignment.teacher_id
            or assignment.teacher.user_id != user.pk
            or not assignment.teacher.is_active
        ):
            raise PermissionDenied(
                "Teachers can only manage attendance for their own active assignments."
            )

    def create(self, request, *args, **kwargs):
        self._check_assignment_access(request.data.get("assignment"))
        return super().create(request, *args, **kwargs)

    def update(self, request, *args, **kwargs):
        assignment_id = request.data.get("assignment")
        if assignment_id is not None:
            self._check_assignment_access(assignment_id)
        return super().update(request, *args, **kwargs)

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return AttendanceRecord.objects.none()
        user = self.request.user
        queryset = AttendanceRecord.objects.select_related(
            "assignment__teacher__user", "assignment__class_section", "assignment__subject", "student"
        )
        if is_local_single_teacher(user) or user.is_superuser:
            return queryset
        if user.role == User.Role.HOD:
            return queryset.filter(
                assignment__class_section__department_id=user.department_id
            )
        if user.role == User.Role.TEACHER:
            return queryset.filter(
                assignment__teacher__user=user,
                assignment__teacher__is_active=True,
                assignment__is_active=True,
            )
        return queryset.none()

    def perform_create(self, serializer):
        user = self.request.user
        assignment = serializer.validated_data["assignment"]
        if (
            not is_local_single_teacher(user)
            and not (user.is_superuser or user.role == User.Role.HOD)
        ):
            if not assignment.teacher_id or assignment.teacher.user_id != user.pk:
                raise PermissionDenied("Teachers can only mark attendance for their own assignments.")
            if not assignment.teacher.is_active:
                raise PermissionDenied("Inactive teachers cannot mark attendance.")
        with transaction.atomic():
            record = serializer.save()
            event = record_attendance_event(
                record=record,
                actor=user,
                action=AttendanceAuditEvent.Action.CREATED,
            )
            queue_attendance_notification(record, submission_id=event.pk)

    def perform_update(self, serializer):
        user = self.request.user
        assignment = serializer.validated_data.get("assignment", serializer.instance.assignment)
        if (
            not is_local_single_teacher(user)
            and not (user.is_superuser or user.role == User.Role.HOD)
            and (
                not assignment.teacher_id
                or assignment.teacher.user_id != user.pk
            )
        ):
            raise PermissionDenied("Teachers can only edit attendance for their own assignments.")
        with transaction.atomic():
            record = serializer.instance
            old_values = attendance_snapshot(record)
            record = serializer.save()
            event = record_attendance_event(
                record=record,
                actor=user,
                action=AttendanceAuditEvent.Action.UPDATED,
                old_values=old_values,
            )
            if (
                old_values["status"] != record.status
                or old_values["student"] != record.student_id
                or old_values["assignment"] != record.assignment_id
                or old_values["date"] != record.date.isoformat()
            ):
                queue_attendance_notification(record, submission_id=event.pk)

    def perform_destroy(self, instance):
        with transaction.atomic():
            record_attendance_event(
                record=instance,
                actor=(
                    None
                    if is_local_single_teacher(self.request.user)
                    else self.request.user
                ),
                action=AttendanceAuditEvent.Action.DELETED,
                old_values=attendance_snapshot(instance),
            )
            instance.delete()


class AttendanceAuditPagination(PageNumberPagination):
    page_size = 100
    page_size_query_param = "page_size"
    max_page_size = 500


class AttendanceAuditView(APIView):
    permission_classes = (IsHODOrTeacher,)
    pagination_class = AttendanceAuditPagination

    @extend_schema(
        parameters=[
            OpenApiParameter("assignment", OpenApiTypes.INT, OpenApiParameter.QUERY),
            OpenApiParameter(
                "action", OpenApiTypes.STR, OpenApiParameter.QUERY,
                enum=("created", "updated", "deleted"),
            ),
            OpenApiParameter("page", OpenApiTypes.INT, OpenApiParameter.QUERY),
            OpenApiParameter("page_size", OpenApiTypes.INT, OpenApiParameter.QUERY),
        ],
        responses=inline_serializer(
            name="AttendanceAuditPage",
            fields={
                "count": serializers.IntegerField(),
                "next": serializers.URLField(allow_null=True),
                "previous": serializers.URLField(allow_null=True),
                "results": AttendanceAuditEventSerializer(many=True),
            },
        ),
    )
    def get(self, request, *args, **kwargs):
        events = AttendanceAuditEvent.objects.select_related(
            "actor", "assignment__teacher__user", "assignment__class_section", "assignment__subject"
        )
        if is_local_single_teacher(request.user) or request.user.is_superuser:
            pass
        elif request.user.role == User.Role.HOD:
            events = events.filter(
                assignment__class_section__department_id=request.user.department_id
            )
        else:
            events = events.filter(actor=request.user)
        assignment_id = request.query_params.get("assignment")
        if assignment_id:
            if not assignment_id.isdigit() or int(assignment_id) < 1:
                raise ValidationError({"assignment": "Enter a valid integer ID."})
            events = events.filter(assignment_id=assignment_id)
        action = request.query_params.get("action")
        if action:
            valid_actions = {choice for choice, _label in AttendanceAuditEvent.Action.choices}
            if action not in valid_actions:
                raise ValidationError({"action": "Choose created, updated, or deleted."})
            events = events.filter(action=action)
        paginator = self.pagination_class()
        page = paginator.paginate_queryset(events, request, view=self)
        serializer = AttendanceAuditEventSerializer(page, many=True)
        return paginator.get_paginated_response(serializer.data)
