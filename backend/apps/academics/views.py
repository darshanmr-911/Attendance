from rest_framework.exceptions import ValidationError
from rest_framework.viewsets import ModelViewSet

from apps.authentication.permissions import IsHOD, IsHODOrTeacher

from .models import AcademicYear, Department, Semester
from .serializers import AcademicYearSerializer, DepartmentSerializer, SemesterSerializer


class HODManagedViewSet(ModelViewSet):
    def get_permissions(self):
        if self.action in {"create", "update", "partial_update", "destroy"}:
            permission_classes = (IsHOD,)
        else:
            permission_classes = (IsHODOrTeacher,)
        return [permission() for permission in permission_classes]


class DepartmentViewSet(HODManagedViewSet):
    queryset = Department.objects.all()
    serializer_class = DepartmentSerializer


class AcademicYearViewSet(HODManagedViewSet):
    queryset = AcademicYear.objects.all()
    serializer_class = AcademicYearSerializer

    def perform_destroy(self, instance):
        if instance.semesters.exists():
            raise ValidationError(
                {"detail": "Delete this academic year's semesters before deleting the year."}
            )
        instance.delete()


class SemesterViewSet(HODManagedViewSet):
    queryset = Semester.objects.select_related("academic_year").all()
    serializer_class = SemesterSerializer
