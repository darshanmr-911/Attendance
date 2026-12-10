from rest_framework.viewsets import ModelViewSet

from apps.authentication.models import User
from apps.authentication.permissions import (
    IsHOD,
    IsHODOrTeacher,
    is_local_single_teacher,
)

from .models import TeachingAssignment
from .serializers import TeachingAssignmentSerializer


class TeachingAssignmentViewSet(ModelViewSet):
    serializer_class = TeachingAssignmentSerializer
    filterset_fields = ("teacher", "class_section", "subject", "is_active")

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return TeachingAssignment.objects.none()
        user = self.request.user
        queryset = TeachingAssignment.objects.select_related(
            "teacher__user", "teacher__department", "class_section", "subject"
        )
        if is_local_single_teacher(user):
            return queryset.all()
        if user.is_superuser:
            return queryset.all()
        if user.role == User.Role.HOD:
            return queryset.filter(class_section__department_id=user.department_id)
        return queryset.filter(
            teacher__user=user, teacher__is_active=True, is_active=True
        )

    def get_permissions(self):
        if self.action in {"create", "update", "partial_update", "destroy"}:
            permission_class = IsHOD
        else:
            permission_class = IsHODOrTeacher
        return [permission_class()]
