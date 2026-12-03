from rest_framework.viewsets import ModelViewSet

from apps.authentication.models import User
from apps.authentication.permissions import IsHOD, IsHODOrTeacher

from .models import Student, TeacherProfile
from .serializers import StudentSerializer, TeacherProfileSerializer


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
    permission_classes = (IsHOD,)
    filterset_fields = ("class_section", "class_section__department", "is_active")
