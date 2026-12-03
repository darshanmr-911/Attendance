from rest_framework.exceptions import PermissionDenied
from rest_framework.viewsets import ModelViewSet

from apps.authentication.models import User
from apps.authentication.permissions import IsHODOrTeacher
from apps.assignments.models import TeachingAssignment
from .models import AttendanceRecord
from .serializers import AttendanceRecordSerializer


class AttendanceRecordViewSet(ModelViewSet):
    serializer_class = AttendanceRecordSerializer
    filterset_fields = ("assignment", "student", "date", "status")

    def _check_assignment_access(self, assignment_id):
        user = self.request.user
        if user.is_superuser or user.role == User.Role.HOD:
            return
        try:
            assignment = TeachingAssignment.objects.select_related("teacher__user").get(
                pk=assignment_id
            )
        except (TypeError, ValueError, TeachingAssignment.DoesNotExist):
            return
        if assignment.teacher.user_id != user.pk or not assignment.teacher.is_active:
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
        user = self.request.user
        queryset = AttendanceRecord.objects.select_related(
            "assignment__teacher__user", "assignment__class_section", "assignment__subject", "student"
        )
        if user.is_superuser or user.role == User.Role.HOD:
            return queryset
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
        if not (user.is_superuser or user.role == User.Role.HOD):
            if assignment.teacher.user_id != user.pk:
                raise PermissionDenied("Teachers can only mark attendance for their own assignments.")
            if not assignment.teacher.is_active:
                raise PermissionDenied("Inactive teachers cannot mark attendance.")
        serializer.save()

    def perform_update(self, serializer):
        user = self.request.user
        assignment = serializer.validated_data.get("assignment", serializer.instance.assignment)
        if not (user.is_superuser or user.role == User.Role.HOD) and assignment.teacher.user_id != user.pk:
            raise PermissionDenied("Teachers can only edit attendance for their own assignments.")
        serializer.save()
