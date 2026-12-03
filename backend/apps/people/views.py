from rest_framework.viewsets import ModelViewSet

from apps.authentication.models import User
from apps.authentication.permissions import IsHOD, IsHODOrTeacher

from .models import Student, TeacherProfile
from .serializers import (
    StudentSerializer,
    TeacherProfileSerializer,
    TeacherStudentRosterSerializer,
)


class TeacherProfileViewSet(ModelViewSet):
    serializer_class = TeacherProfileSerializer

    def get_queryset(self):
        user = self.request.user
        queryset = TeacherProfile.objects.select_related("user", "department")
        if user.is_superuser or user.role == User.Role.HOD:
            return queryset.all()
        return queryset.filter(user=user)

    def get_permissions(self):
        permission_class = (
            IsHOD
            if self.action in {"create", "update", "partial_update", "destroy"}
            else IsHODOrTeacher
        )
        return [permission_class()]


class StudentViewSet(ModelViewSet):
    queryset = Student.objects.select_related(
        "class_section", "class_section__department", "class_section__academic_year"
    ).all()
    serializer_class = StudentSerializer
    filterset_fields = ("class_section", "class_section__department", "is_active")

    def get_permissions(self):
        if self.action in {"create", "update", "partial_update", "destroy"}:
            permission_class = IsHOD
        else:
            permission_class = IsHODOrTeacher
        return [permission_class()]

    def get_queryset(self):
        user = self.request.user
        if user.is_superuser or user.role == User.Role.HOD:
            return self.queryset
        if user.role == User.Role.TEACHER:
            return self.queryset.filter(
                class_section__teaching_assignments__teacher__user=user,
                class_section__teaching_assignments__teacher__is_active=True,
                class_section__teaching_assignments__is_active=True,
            ).distinct()
        return self.queryset.none()

    def get_serializer_class(self):
        user = self.request.user
        if user.is_superuser or user.role == User.Role.HOD:
            return StudentSerializer
        return TeacherStudentRosterSerializer
