from django.conf import settings
from drf_spectacular.utils import extend_schema, inline_serializer
from rest_framework import serializers
from rest_framework.decorators import action
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response
from rest_framework.viewsets import ReadOnlyModelViewSet

from apps.authentication.models import User
from apps.authentication.permissions import IsHODOrTeacher, is_local_single_teacher

from .models import SmsNotification
from .serializers import SmsNotificationSerializer
from .services import (
    E164_PHONE_PATTERN,
    REVIEW_STATES,
    refresh_sms_delivery_status,
    retry_due_sms_notifications,
    retry_sms_notification,
)


class SmsNotificationViewSet(ReadOnlyModelViewSet):
    serializer_class = SmsNotificationSerializer
    permission_classes = (IsHODOrTeacher,)
    filterset_fields = (
        "status",
        "notification_type",
        "assignment",
        "student",
        "attendance_date",
        "period",
    )

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return SmsNotification.objects.none()
        user = self.request.user
        queryset = SmsNotification.objects.select_related(
            "student",
            "assignment__class_section",
            "assignment__subject",
            "attendance_record",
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

    @extend_schema(
        request=None,
        responses={200: SmsNotificationSerializer},
    )
    @action(detail=True, methods=["post"], url_path="retry")
    def retry(self, request, *args, **kwargs):
        notification = self.get_object()
        updated = retry_sms_notification(notification.pk)
        return Response(self.get_serializer(updated).data)

    @extend_schema(
        request=None,
        responses={
            200: inline_serializer(
                name="SmsBulkRetryResponse",
                fields={
                    "attempted": serializers.IntegerField(),
                    "sent": serializers.IntegerField(),
                    "failed": serializers.IntegerField(),
                },
            )
        },
    )
    @action(detail=False, methods=["post"], url_path="retry-failed")
    def retry_failed(self, request, *args, **kwargs):
        if not (
            settings.SMS_ATTENDANCE_NOTIFICATIONS_ENABLED
            or settings.SMS_ABSENCE_NOTIFICATIONS_ENABLED
            or settings.SMS_SHORTAGE_NOTIFICATIONS_ENABLED
        ):
            raise ValidationError(
                {
                    "detail": (
                        "SMS notifications are currently disabled in server settings."
                    )
                }
            )
        scoped_qs = self.get_queryset().exclude(provider_status__in=REVIEW_STATES).filter(
            status__in=(
                SmsNotification.Status.PENDING,
                SmsNotification.Status.FAILED,
            ),
            attempt_count__lt=settings.SMS_MAX_ATTEMPTS,
        )
        eligible_ids = [
            item.pk
            for item in scoped_qs
            if item.recipient and E164_PHONE_PATTERN.fullmatch(item.recipient)
        ]
        if not eligible_ids:
            return Response({"attempted": 0, "sent": 0, "failed": 0})
        eligible_qs = SmsNotification.objects.filter(pk__in=eligible_ids)
        attempted = eligible_qs.count()
        sent = retry_due_sms_notifications(
            queryset=eligible_qs, ignore_backoff=True
        )
        return Response(
            {
                "attempted": attempted,
                "sent": sent,
                "failed": max(attempted - sent, 0),
            }
        )

    @extend_schema(
        request=None,
        responses={200: SmsNotificationSerializer},
    )
    @action(detail=True, methods=["post"], url_path="refresh-status")
    def refresh_status(self, request, *args, **kwargs):
        notification = self.get_object()
        updated = refresh_sms_delivery_status(notification.pk)
        return Response(self.get_serializer(updated).data)
