from rest_framework.routers import DefaultRouter

from .views import StudentViewSet, TeacherProfileViewSet

router = DefaultRouter()
router.register("teachers", TeacherProfileViewSet, basename="teacher")
router.register("students", StudentViewSet, basename="student")

urlpatterns = router.urls
