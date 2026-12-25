from django.db import transaction
from django.db.models import F, ProtectedError
from django_filters.rest_framework import DjangoFilterBackend
from drf_spectacular.utils import (
    OpenApiParameter,
    OpenApiTypes,
    extend_schema,
    extend_schema_view,
)
from rest_framework.exceptions import ValidationError
from rest_framework.filters import SearchFilter
from rest_framework.viewsets import ModelViewSet

from apps.authentication.scope import private_department
from apps.authentication.models import User
from apps.authentication.permissions import (
    IsHOD,
    IsHODOrLocalSingleTeacher,
    IsHODOrTeacher,
    is_local_single_teacher,
)
from apps.assignments.models import TeachingAssignment

from .models import Student, StudentSubjectEnrollment, TeacherProfile
from .serializers import (
    StudentSerializer,
    StudentSubjectEnrollmentSerializer,
    TeacherProfileSerializer,
)


class TeacherProfileViewSet(ModelViewSet):
    serializer_class = TeacherProfileSerializer

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return TeacherProfile.objects.none()
        user = self.request.user
        queryset = TeacherProfile.objects.select_related("user", "department")
        if is_local_single_teacher(user):
            return queryset.none()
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

    @transaction.atomic
    def perform_destroy(self, instance):
        try:
            instance.delete()
        except ProtectedError:
            instance.is_active = False
            instance.save(update_fields=("is_active", "updated_at"))


@extend_schema_view(
    list=extend_schema(
        parameters=[
            OpenApiParameter("subject", OpenApiTypes.INT, OpenApiParameter.QUERY)
        ]
    )
)
class StudentViewSet(ModelViewSet):
    queryset = (
        Student.objects.select_related(
            "class_section", "class_section__department", "class_section__academic_year"
        )
        .prefetch_related("guardians")
        .all()
    )
    serializer_class = StudentSerializer
    filter_backends = (DjangoFilterBackend, SearchFilter)
    filterset_fields = ("class_section", "class_section__department", "is_active")
    search_fields = ("full_name", "student_id", "roll_number")

    def get_permissions(self):
        return [IsHODOrTeacher()]

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return self.queryset.none()
        user = self.request.user
        if is_local_single_teacher(user):
            queryset = self.queryset
        elif user.is_superuser:
            queryset = self.queryset
        elif user.role == User.Role.HOD:
            queryset = self.queryset.filter(
                class_section__department_id=user.department_id
            )
        elif private_department(user):
            scope = private_department(user)
            queryset = self.queryset.filter(workspace_id=scope, class_section__department_id=scope)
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
            if (
                not user.is_superuser
                and not is_local_single_teacher(user)
                and user.role == User.Role.TEACHER
            ):
                queryset = queryset.filter(
                    class_section__teaching_assignments__teacher__user=user,
                    class_section__teaching_assignments__subject_id=subject_id,
                    class_section__teaching_assignments__teacher__is_active=True,
                    class_section__teaching_assignments__is_active=True,
                )
        return queryset

    @transaction.atomic
    def perform_create(self, serializer):
        student = serializer.save()
        self._enroll_teacher_subjects(student)

    @transaction.atomic
    def perform_update(self, serializer):
        student = serializer.save()
        self._enroll_teacher_subjects(student)

    def _enroll_teacher_subjects(self, student):
        user = self.request.user
        if is_local_single_teacher(user):
            subject_ids = TeachingAssignment.objects.filter(
                class_section=student.class_section,
                is_active=True,
                subject__is_active=True,
            ).values_list("subject_id", flat=True)
            StudentSubjectEnrollment.objects.bulk_create(
                [
                    StudentSubjectEnrollment(student=student, subject_id=subject_id)
                    for subject_id in subject_ids
                ],
                ignore_conflicts=True,
            )
            return
        if user.role != User.Role.TEACHER:
            return
        subject_ids = TeachingAssignment.objects.filter(
            teacher__user=user,
            teacher__is_active=True,
            class_section=student.class_section,
            is_active=True,
            subject__is_active=True,
        ).values_list("subject_id", flat=True)
        StudentSubjectEnrollment.objects.bulk_create(
            [
                StudentSubjectEnrollment(student=student, subject_id=subject_id)
                for subject_id in subject_ids
            ],
            ignore_conflicts=True,
        )

    @transaction.atomic
    def perform_destroy(self, instance):
        instance.is_active = False
        instance.save(update_fields=("is_active", "updated_at"))
        instance.subject_enrollments.filter(is_active=True).update(is_active=False)

    def get_serializer_class(self):
        return StudentSerializer


class StudentSubjectEnrollmentViewSet(ModelViewSet):
    serializer_class = StudentSubjectEnrollmentSerializer
    filterset_fields = ("student", "subject", "is_active")

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return StudentSubjectEnrollment.objects.none()
        user = self.request.user
        queryset = StudentSubjectEnrollment.objects.select_related("student__class_section", "subject")
        if is_local_single_teacher(user):
            return queryset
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
        permission_class = (
            IsHODOrLocalSingleTeacher
            if self.action in {"create", "update", "partial_update", "destroy"}
            else IsHODOrTeacher
        )
        return [permission_class()]
