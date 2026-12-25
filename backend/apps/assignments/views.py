from django.db import transaction
from django.db.models import ProtectedError
from rest_framework.viewsets import ModelViewSet

from apps.authentication.scope import private_department
from apps.authentication.models import User
from apps.authentication.permissions import (
    IsHODOrLocalSingleTeacher,
    IsHODOrTeacher,
    is_local_single_teacher,
)
from apps.people.models import Student, StudentSubjectEnrollment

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
        if private_department(self.request.user):
            return [IsHODOrTeacher()]
        if self.action in {"create", "update", "partial_update", "destroy"}:
            permission_class = IsHODOrLocalSingleTeacher
        else:
            permission_class = IsHODOrTeacher
        return [permission_class()]

    @transaction.atomic
    def perform_create(self, serializer):
        assignment = serializer.save()
        self._sync_class_student_enrollments(assignment)

    @transaction.atomic
    def perform_update(self, serializer):
        assignment = serializer.save()
        self._sync_class_student_enrollments(assignment)

    def _sync_class_student_enrollments(self, assignment):
        if (
            not assignment.is_active
            or not assignment.class_section.is_active
            or not assignment.subject.is_active
        ):
            return
        active_student_ids = list(
            Student.objects.filter(
                class_section=assignment.class_section, is_active=True
            ).values_list("id", flat=True)
        )
        if not active_student_ids:
            return
        StudentSubjectEnrollment.objects.bulk_create(
            [
                StudentSubjectEnrollment(
                    student_id=student_id,
                    subject_id=assignment.subject_id,
                )
                for student_id in active_student_ids
            ],
            ignore_conflicts=True,
        )

    @transaction.atomic
    def perform_destroy(self, instance):
        try:
            instance.delete()
        except ProtectedError:
            instance.is_active = False
            instance.save(update_fields=("is_active", "updated_at"))
