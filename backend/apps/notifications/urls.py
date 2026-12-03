from rest_framework.routers import DefaultRouter

from .views import SmsNotificationViewSet

router = DefaultRouter()
router.register("sms", SmsNotificationViewSet, basename="sms-notification")

urlpatterns = router.urls
