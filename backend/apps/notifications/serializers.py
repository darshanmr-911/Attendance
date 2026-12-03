from rest_framework import serializers
from drf_spectacular.utils import extend_schema_field

from apps.authentication.models import User

from .models import SmsNotification


class SmsNotificationSerializer(serializers.ModelSerializer):
    student_id = serializers.CharField(source="student.student_id", read_only=True)
    student_name = serializers.CharField(source="student.full_name", read_only=True)
    recipient = serializers.SerializerMethodField()
    provider_response = serializers.SerializerMethodField()

    class Meta:
        model = SmsNotification
        fields = (
            "id", "notification_type", "status", "student_id", "student_name",
            "assignment", "recipient", "attempt_count", "provider_message_id",
            "provider_response", "last_error", "next_retry_at", "created_at",
        )

    @extend_schema_field(serializers.CharField())
    def get_recipient(self, notification):
        request = self.context.get("request")
        if request and request.user.role == User.Role.TEACHER:
            return f"••••{notification.recipient[-4:]}"
        return notification.recipient

    @extend_schema_field(serializers.JSONField())
    def get_provider_response(self, notification):
        response = notification.provider_response
        request = self.context.get("request")
        if request and request.user.role == User.Role.TEACHER:
            return {
                key: value
                for key, value in response.items()
                if key in {"status", "error_code", "error_message"}
            }
        return response
