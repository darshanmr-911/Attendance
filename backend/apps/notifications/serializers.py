from rest_framework import serializers
from drf_spectacular.utils import extend_schema_field

from apps.authentication.models import User
from apps.authentication.permissions import is_local_single_teacher

from .models import SmsNotification


class SmsNotificationSerializer(serializers.ModelSerializer):
    student_id = serializers.CharField(source="student.student_id", read_only=True)
    student_name = serializers.CharField(source="student.full_name", read_only=True)
    subject_name = serializers.CharField(source="assignment.subject.name", read_only=True)
    recipient = serializers.SerializerMethodField()
    body = serializers.SerializerMethodField()
    provider_response = serializers.SerializerMethodField()

    class Meta:
        model = SmsNotification
        fields = (
            "id",
            "notification_type",
            "status",
            "provider_status",
            "student",
            "student_id",
            "student_name",
            "assignment",
            "subject_name",
            "attendance_record",
            "attendance_date",
            "period",
            "attendance_status",
            "recipient",
            "body",
            "attempt_count",
            "provider_message_id",
            "provider_response",
            "last_error",
            "next_retry_at",
            "sent_at",
            "delivered_at",
            "created_at",
            "updated_at",
        )
        read_only_fields = fields

    def _is_restricted_teacher(self):
        request = self.context.get("request")
        if not request:
            return False
        user = request.user
        return (
            not is_local_single_teacher(user)
            and not user.is_superuser
            and user.role == User.Role.TEACHER
        )

    @extend_schema_field(serializers.CharField())
    def get_recipient(self, notification):
        if self._is_restricted_teacher():
            return (
                f"••••{notification.recipient[-4:]}"
                if notification.recipient
                else ""
            )
        return notification.recipient

    @extend_schema_field(serializers.CharField())
    def get_body(self, notification):
        if self._is_restricted_teacher():
            return ""
        return notification.body

    @extend_schema_field(serializers.JSONField())
    def get_provider_response(self, notification):
        response = notification.provider_response
        if self._is_restricted_teacher():
            return {
                key: value
                for key, value in response.items()
                if key in {"status", "error_code", "error_message"}
            }
        return response
