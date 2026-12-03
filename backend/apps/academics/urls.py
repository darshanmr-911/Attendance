from rest_framework.routers import DefaultRouter

from .views import (
    AcademicYearViewSet,
    ClassSectionViewSet,
    DepartmentViewSet,
    SemesterViewSet,
    SubjectViewSet,
)

router = DefaultRouter()
router.register("departments", DepartmentViewSet, basename="department")
router.register("academic-years", AcademicYearViewSet, basename="academic-year")
router.register("semesters", SemesterViewSet, basename="semester")
router.register("classes", ClassSectionViewSet, basename="class-section")
router.register("subjects", SubjectViewSet, basename="subject")

urlpatterns = router.urls
