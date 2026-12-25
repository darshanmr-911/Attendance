from django.db.models import ProtectedError
from rest_framework.exceptions import ValidationError
from rest_framework.viewsets import ModelViewSet

from apps.authentication.scope import private_department
from apps.authentication.models import User
from apps.authentication.permissions import (
    IsHODOrLocalSingleTeacher,
    IsHODOrTeacher,
    IsSuperUserOrLocalSingleTeacher,
    is_local_single_teacher,
)

from .models import AcademicYear, ClassSection, Department, Semester, Subject
from .serializers import (
    AcademicYearSerializer,
    ClassSectionSerializer,
    DepartmentSerializer,
    SemesterSerializer,
    SubjectSerializer,
)


class HODManagedViewSet(ModelViewSet):
    def get_permissions(self):
        if private_department(self.request.user):
            return [IsHODOrTeacher()]
        if self.action in {"create", "update", "partial_update", "destroy"}:
            permission_classes = (IsHODOrLocalSingleTeacher,)
        else:
            permission_classes = (IsHODOrTeacher,)
        return [permission() for permission in permission_classes]

    def perform_destroy(self, instance):
        try:
            instance.delete()
        except ProtectedError:
            if hasattr(instance, "is_active"):
                instance.is_active = False
                instance.save(update_fields=("is_active", "updated_at"))
                return
            raise ValidationError(
                {
                    "detail": (
                        "This record is referenced by existing classes or subjects "
                        "and cannot be deleted."
                    )
                }
            )


class DepartmentViewSet(HODManagedViewSet):
    queryset = Department.objects.all()
    serializer_class = DepartmentSerializer

    def get_permissions(self):
        if self.action == "create":
            permission_classes = (IsSuperUserOrLocalSingleTeacher,)
        elif self.action in {"update", "partial_update", "destroy"}:
            permission_classes = (IsHODOrLocalSingleTeacher,)
        else:
            permission_classes = (IsHODOrTeacher,)
        return [permission() for permission in permission_classes]

    def get_queryset(self):
        user = self.request.user
        scope = private_department(user)
        if scope:
            return self.queryset.filter(pk=scope)
        if is_local_single_teacher(user):
            return self.queryset
        if user.is_superuser:
            return self.queryset
        if user.role == User.Role.HOD:
            return self.queryset.filter(pk=user.department_id)
        if user.role == User.Role.TEACHER:
            return self.queryset.filter(teachers__user=user)
        return self.queryset.none()


class AcademicYearViewSet(HODManagedViewSet):
    queryset = AcademicYear.objects.all()
    serializer_class = AcademicYearSerializer

    def get_queryset(self):
        return self.queryset.filter(workspace_id=private_department(self.request.user))

    def perform_destroy(self, instance):
        if instance.semesters.exists():
            raise ValidationError(
                {"detail": "Delete this academic year's semesters before deleting the year."}
            )
        instance.delete()


class SemesterViewSet(HODManagedViewSet):
    queryset = Semester.objects.select_related("academic_year").all()
    serializer_class = SemesterSerializer

    def get_queryset(self):
        return self.queryset.filter(academic_year__workspace_id=private_department(self.request.user))


class ClassSectionViewSet(HODManagedViewSet):
    queryset = ClassSection.objects.select_related(
        "department", "academic_year", "semester"
    ).all()
    serializer_class = ClassSectionSerializer
    filterset_fields = ("department", "academic_year", "semester", "is_active")

    def get_queryset(self):
        user = self.request.user
        scope = private_department(user)
        if scope:
            return self.queryset.filter(department_id=scope)
        if is_local_single_teacher(user):
            return self.queryset
        if user.is_superuser:
            return self.queryset
        if user.role == User.Role.HOD:
            return self.queryset.filter(department_id=user.department_id)
        if user.role == User.Role.TEACHER:
            return self.queryset.filter(
                teaching_assignments__teacher__user=user,
                teaching_assignments__teacher__is_active=True,
                teaching_assignments__is_active=True,
            ).distinct()
        return self.queryset.none()


class SubjectViewSet(HODManagedViewSet):
    queryset = Subject.objects.select_related("department", "semester").all()
    serializer_class = SubjectSerializer
    filterset_fields = ("department", "semester", "is_active")

    def get_queryset(self):
        user = self.request.user
        scope = private_department(user)
        if scope:
            return self.queryset.filter(department_id=scope)
        if is_local_single_teacher(user):
            return self.queryset
        if user.is_superuser:
            return self.queryset
        if user.role == User.Role.HOD:
            return self.queryset.filter(department_id=user.department_id)
        if user.role == User.Role.TEACHER:
            return self.queryset.filter(
                teaching_assignments__teacher__user=user,
                teaching_assignments__teacher__is_active=True,
                teaching_assignments__is_active=True,
            ).distinct()
        return self.queryset.none()
