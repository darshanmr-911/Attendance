from rest_framework.viewsets import ReadOnlyModelViewSet

from apps.authentication.models import User
from apps.authentication.permissions import IsHODOrTeacher, is_local_single_teacher
from .models import SmsNotification
from .serializers import SmsNotificationSerializer


class SmsNotificationViewSet(ReadOnlyModelViewSet):
    serializer_class = SmsNotificationSerializer
    permission_classes = (IsHODOrTeacher,)
    filterset_fields = ("status", "notification_type", "assignment")

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return SmsNotification.objects.none()
        user = self.request.user
        queryset = SmsNotification.objects.select_related(
            "student", "assignment__class_section"
        )
        if is_local_single_teacher(user) or user.is_superuser:
            return queryset
        if user.role == User.Role.HOD:
            return queryset.filter(
                assignment__class_section__department_id=user.department_id
            )
        return queryset.filter(
            assignment__teacher__user=user,
            assignment__teacher__is_active=True,
            assignment__is_active=True,
        )
