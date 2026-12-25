from django.contrib import admin
from django.contrib.auth.admin import UserAdmin as DjangoUserAdmin

from django.core.exceptions import PermissionDenied
from django.utils import timezone

from .models import TeacherDevice, User


@admin.register(User)
class UserAdmin(DjangoUserAdmin):
    ordering = ("email",)
    list_display = ("email", "full_name", "role", "is_staff", "is_active")
    search_fields = ("email", "full_name")
    fieldsets = (
        (None, {"fields": ("email", "password")}),
        ("Personal info", {"fields": ("full_name", "role", "department")}),
        ("Permissions", {"fields": ("is_active", "is_staff", "is_superuser", "groups", "user_permissions")}),
        ("Important dates", {"fields": ("last_login", "date_joined", "updated_at")}),
    )
    add_fieldsets = (
        (
            None,
            {
                "classes": ("wide",),
                "fields": ("email", "full_name", "role", "department", "password1", "password2", "is_staff", "is_active"),
            },
        ),
    )
    readonly_fields = ("date_joined", "updated_at")


@admin.register(TeacherDevice)
class DeviceAdmin(admin.ModelAdmin):
    list_display = ("id", "user", "issued_at", "enrolled_at", "revoked_at")
    fields = readonly_fields = ("user", "issued_at", "expires_at", "enrolled_at", "revoked_at")
    actions = ("revoke",)

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False

    @admin.action(description="Revoke selected devices or unused codes", permissions=["change"])
    def revoke(self, request, queryset):
        if not request.user.is_superuser:
            raise PermissionDenied
        queryset.filter(revoked_at=None).update(
            revoked_at=timezone.now(), code_digest=None, token_digest=None
        )


from .models import TeacherWorkspace


@admin.register(TeacherWorkspace)
class TeacherWorkspaceAdmin(admin.ModelAdmin):
    list_display = ("user", "institution", "sms_daily_limit", "sms_day", "sms_used")
    readonly_fields = ("user", "institution", "department", "verified_at", "sms_day", "sms_used")

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False
