from rest_framework.viewsets import ModelViewSet
from rest_framework.exceptions import PermissionDenied

from apps.authentication.models import User
from apps.authentication.permissions import IsHODOrTeacher
from .models import AttendanceRecord
from .serializers import AttendanceRecordSerializer


class AttendanceRecordViewSet(ModelViewSet):
    serializer_class = AttendanceRecordSerializer
    filterset_fields = ("assignment", "student", "date", "status")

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
