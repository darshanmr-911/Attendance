from ipaddress import ip_address
from urllib.parse import urlsplit
from uuid import UUID

from django.conf import settings
from django.utils import timezone
from drf_spectacular.extensions import OpenApiAuthenticationExtension
from rest_framework.authentication import BaseAuthentication

from .models import User


class LocalSingleTeacherAuthentication(BaseAuthentication):
    _principal_id = UUID("00000000-0000-0000-0000-000000000001")
    _allowed_hosts = {"127.0.0.1", "::1", "localhost"}

    def authenticate(self, request):
        if not settings.DEBUG or not getattr(
            settings, "LOCAL_SINGLE_TEACHER_MODE", False
        ):
            return None

        try:
            remote_address = ip_address(request.META.get("REMOTE_ADDR", ""))
            host = urlsplit(f"//{request.get_host()}").hostname
        except (TypeError, ValueError):
            return None

        forwarded_headers = (
            "HTTP_FORWARDED",
            "HTTP_X_FORWARDED_FOR",
            "HTTP_X_FORWARDED_HOST",
            "HTTP_X_REAL_IP",
        )
        if (
            not remote_address.is_loopback
            or host not in self._allowed_hosts
            or any(request.META.get(header) for header in forwarded_headers)
        ):
            return None

        user = User(
            id=self._principal_id,
            email="local-teacher@attendalert.local",
            full_name="Local teacher",
            role=User.Role.TEACHER,
            date_joined=timezone.now(),
        )
        user.is_local_single_teacher = True
        return user, None

    def authenticate_header(self, request):
        return "Bearer"


class LocalSingleTeacherAuthenticationScheme(OpenApiAuthenticationExtension):
    target_class = LocalSingleTeacherAuthentication
    name = "localSingleTeacherLoopback"

    def get_security_definition(self, auto_schema):
        return {
            "type": "apiKey",
            "in": "header",
            "name": "Host",
            "description": (
                "Development-only loopback single-teacher principal "
                "(requires DEBUG=True and loopback client/Host)."
            ),
        }
