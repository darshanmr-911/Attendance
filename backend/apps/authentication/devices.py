import hashlib
import secrets
from datetime import timedelta

from django.utils import timezone
from drf_spectacular.extensions import OpenApiAuthenticationExtension
from rest_framework.authentication import BaseAuthentication, get_authorization_header
from rest_framework.exceptions import AuthenticationFailed

from .models import TeacherDevice, User


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def eligible_devices():
    return TeacherDevice.objects.filter(
        revoked_at=None, user__is_active=True, user__is_staff=False,
        user__is_superuser=False, user__role=User.Role.TEACHER,
        user__teacher_profile__is_active=True,
    )


def issue_code(user):
    if (not user.is_active or user.is_staff or user.is_superuser
            or user.role != User.Role.TEACHER or not user.teacher_profile.is_active):
        raise ValueError("Select an active non-admin teacher.")
    code = secrets.token_hex(16)
    TeacherDevice.objects.create(
        user=user, code_digest=digest(code),
        expires_at=timezone.now() + timedelta(minutes=10),
    )
    return code


class DeviceAuthentication(BaseAuthentication):
    def authenticate(self, request):
        parts = get_authorization_header(request).split()
        if not parts or parts[0].lower() != b"device":
            return None
        if len(parts) != 2 or len(parts[1]) != 43:
            raise AuthenticationFailed("Invalid device credential.")
        device = eligible_devices().select_related("user").filter(
            token_digest=hashlib.sha256(parts[1]).hexdigest()
        ).first()
        if device is None:
            raise AuthenticationFailed("Device access revoked.")
        return device.user, device


class DeviceScheme(OpenApiAuthenticationExtension):
    target_class = DeviceAuthentication
    name = "teacherDevice"

    def get_security_definition(self, auto_schema):
        return {"type": "apiKey", "in": "header", "name": "Authorization",
                "description": "Device followed by the enrolled credential"}
