from rest_framework.routers import DefaultRouter

from .views import AcademicYearViewSet, DepartmentViewSet, SemesterViewSet

router = DefaultRouter()
router.register("departments", DepartmentViewSet, basename="department")
router.register("academic-years", AcademicYearViewSet, basename="academic-year")
router.register("semesters", SemesterViewSet, basename="semester")

urlpatterns = router.urls
