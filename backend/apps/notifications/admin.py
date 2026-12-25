from django.contrib import admin

from .models import GuardianSmsConsent, SmsNotification


@admin.register(SmsNotification)
class SmsNotificationAdmin(admin.ModelAdmin):
    list_display = (
        "id", "notification_type", "status", "provider_status", "student",
        "assignment", "attendance_date", "period", "attempt_count",
        "provider_message_id", "created_at",
    )
    list_filter = ("notification_type", "status", "provider_status", "created_at")
    search_fields = ("student__student_id", "student__full_name", "recipient", "provider_message_id")
    readonly_fields = (
        "student", "assignment", "attendance_record", "attendance_date", "period",
        "attendance_status", "notification_type", "recipient", "body",
        "idempotency_key", "status", "provider_status", "attempt_count",
        "provider_message_id", "provider_response", "last_error", "next_retry_at",
        "sent_at", "delivered_at", "created_at", "updated_at",
    )

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False


@admin.register(GuardianSmsConsent)
class ConsentAdmin(admin.ModelAdmin):
    list_display = ("student", "phone", "recorded_at", "revoked")
    list_filter = ("revoked",)
    search_fields = ("student__student_id", "phone")

    def has_delete_permission(self, request, obj=None):
        return False
