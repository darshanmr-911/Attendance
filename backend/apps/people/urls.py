from rest_framework.routers import DefaultRouter

from .views import StudentSubjectEnrollmentViewSet, StudentViewSet, TeacherProfileViewSet

router = DefaultRouter()
router.register("teachers", TeacherProfileViewSet, basename="teacher")
router.register("students", StudentViewSet, basename="student")
router.register("enrollments", StudentSubjectEnrollmentViewSet, basename="student-enrollment")

urlpatterns = router.urls
