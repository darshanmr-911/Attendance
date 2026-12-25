import secrets

from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import serializers
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.throttling import AnonRateThrottle
from rest_framework.views import APIView

from .devices import DeviceAuthentication, digest, eligible_devices
from .models import TeacherDevice


class EnrollmentThrottle(AnonRateThrottle):
    rate = "12/min"


class CodeSerializer(serializers.Serializer):
    code = serializers.RegexField(r"^[a-f0-9]{32}$", max_length=32)


class DeviceSerializer(serializers.Serializer):
    token = serializers.CharField()


class EnrollDevice(APIView):
    authentication_classes = ()
    permission_classes = (AllowAny,)
    throttle_classes = (EnrollmentThrottle,)

    @extend_schema(request=CodeSerializer, responses={201: DeviceSerializer})
    def post(self, request, version):
        form = CodeSerializer(data=request.data)
        form.is_valid(raise_exception=True)
        token = secrets.token_urlsafe(32)
        now = timezone.now()
        # One conditional UPDATE lets only one competing redemption succeed.
        count = eligible_devices().filter(
            code_digest=digest(form.validated_data["code"]), expires_at__gt=now,
            enrolled_at=None, token_digest=None,
        ).update(code_digest=None, enrolled_at=now, token_digest=digest(token))
        if not count:
            raise serializers.ValidationError({"detail": "Invalid or expired enrollment code."})
        return Response({"token": token}, status=201, headers={"Cache-Control": "no-store"})


class RevokeDevice(APIView):
    authentication_classes = (DeviceAuthentication,)

    @extend_schema(request=None, responses={204: None})
    def post(self, request, version):
        TeacherDevice.objects.filter(pk=request.auth.pk).update(
            revoked_at=timezone.now(), token_digest=None
        )
        return Response(status=204)
