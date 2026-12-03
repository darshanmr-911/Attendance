from rest_framework.routers import DefaultRouter

from .views import TeachingAssignmentViewSet

router = DefaultRouter()
router.register("teaching", TeachingAssignmentViewSet, basename="teaching-assignment")

urlpatterns = router.urls
