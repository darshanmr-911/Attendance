from django.db import transaction
from django.db.models import F
from drf_spectacular.utils import (
    OpenApiParameter,
    OpenApiTypes,
    extend_schema,
    extend_schema_view,
)
from rest_framework.exceptions import ValidationError
from rest_framework.viewsets import ModelViewSet

from apps.authentication.models import User
from apps.authentication.permissions import IsHOD, IsHODOrTeacher

from .models import Student, StudentSubjectEnrollment, TeacherProfile
from .serializers import (
    StudentSerializer,
    StudentSubjectEnrollmentSerializer,
    TeacherProfileSerializer,
    TeacherStudentRosterSerializer,
)


class TeacherProfileViewSet(ModelViewSet):
    serializer_class = TeacherProfileSerializer

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return TeacherProfile.objects.none()
        user = self.request.user
        queryset = TeacherProfile.objects.select_related("user", "department")
        if user.is_superuser:
            return queryset.all()
        if user.role == User.Role.HOD:
            return queryset.filter(department_id=user.department_id)
        return queryset.filter(user=user)

    def get_permissions(self):
        permission_class = (
            IsHOD
            if self.action in {"create", "update", "partial_update", "destroy"}
            else IsHODOrTeacher
        )
        return [permission_class()]


@extend_schema_view(
    list=extend_schema(
        parameters=[
            OpenApiParameter("subject", OpenApiTypes.INT, OpenApiParameter.QUERY)
        ]
    )
)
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
        if getattr(self, "swagger_fake_view", False):
            return self.queryset.none()
        user = self.request.user
        if user.is_superuser:
            queryset = self.queryset
        elif user.role == User.Role.HOD:
            queryset = self.queryset.filter(
                class_section__department_id=user.department_id
            )
        elif user.role == User.Role.TEACHER:
            queryset = self.queryset.filter(
                class_section__teaching_assignments__teacher__user=user,
                class_section__teaching_assignments__teacher__is_active=True,
                class_section__teaching_assignments__is_active=True,
            ).distinct()
        else:
            return self.queryset.none()
        subject_id = self.request.query_params.get("subject")
        if subject_id:
            if not subject_id.isdecimal() or int(subject_id) < 1:
                raise ValidationError({"subject": "Must be a valid subject ID."})
            queryset = queryset.filter(
                subject_enrollments__subject_id=subject_id,
                subject_enrollments__is_active=True,
            )
            if not user.is_superuser and user.role == User.Role.TEACHER:
                queryset = queryset.filter(
                    class_section__teaching_assignments__teacher__user=user,
                    class_section__teaching_assignments__subject_id=subject_id,
                    class_section__teaching_assignments__teacher__is_active=True,
                    class_section__teaching_assignments__is_active=True,
                )
        return queryset

    @transaction.atomic
    def perform_destroy(self, instance):
        instance.is_active = False
        instance.save(update_fields=("is_active", "updated_at"))
        instance.subject_enrollments.filter(is_active=True).update(is_active=False)

    def get_serializer_class(self):
        if getattr(self, "swagger_fake_view", False):
            return StudentSerializer
        user = self.request.user
        if user.is_superuser or user.role == User.Role.HOD:
            return StudentSerializer
        return TeacherStudentRosterSerializer


class StudentSubjectEnrollmentViewSet(ModelViewSet):
    serializer_class = StudentSubjectEnrollmentSerializer
    filterset_fields = ("student", "subject", "is_active")

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return StudentSubjectEnrollment.objects.none()
        user = self.request.user
        queryset = StudentSubjectEnrollment.objects.select_related("student__class_section", "subject")
        if user.is_superuser:
            return queryset
        if user.role == User.Role.HOD:
            return queryset.filter(
                student__class_section__department_id=user.department_id
            )
        if user.role == User.Role.TEACHER:
            return queryset.filter(
                is_active=True, student__is_active=True,
                subject__teaching_assignments__teacher__user=user,
                subject__teaching_assignments__class_section=F("student__class_section"),
                subject__teaching_assignments__teacher__is_active=True,
                subject__teaching_assignments__is_active=True,
            ).distinct()
        return queryset.none()

    def get_permissions(self):
        permission_class = IsHOD if self.action in {"create", "update", "partial_update", "destroy"} else IsHODOrTeacher
        return [permission_class()]
