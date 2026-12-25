import secrets
from datetime import timedelta

from django.conf import settings
from django.contrib.auth.hashers import check_password, make_password
from django.contrib.auth.password_validation import validate_password
from django.db import IntegrityError, transaction
from django.shortcuts import render
from django.utils import timezone
from django.utils.crypto import salted_hmac
from django.views.decorators.cache import never_cache
from django.views.decorators.http import require_GET
from drf_spectacular.utils import extend_schema
from rest_framework import serializers
from rest_framework.exceptions import Throttled
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.throttling import BaseThrottle
from rest_framework.views import APIView

from apps.academics.models import Department
from apps.people.models import TeacherProfile

from .devices import digest
from .mailer import MailUnavailable, check_mail, deliver
from .models import EmailLink, MailBudget, TeacherWorkspace, User


@transaction.atomic
def spend(key, limit, seconds):
    now = timezone.now()
    row, _ = MailBudget.objects.select_for_update().get_or_create(
        key=salted_hmac("accounts", key, algorithm="sha256").hexdigest(),
        defaults={"started": now},
    )
    if row.started + timedelta(seconds=seconds) <= now:
        row.started, row.count = now, 0
    if row.count >= limit:
        raise Throttled()
    row.count += 1
    row.save()


class AccountThrottle(BaseThrottle):
    def allow_request(self, request, view):
        # Render appends the connecting address. Do not trust a client-supplied first hop.
        ip = request.META.get("REMOTE_ADDR", "")
        if settings.ACCOUNT_MAIL_LIVE:
            ip = request.META.get("HTTP_X_FORWARDED_FOR", ip).split(",")[-1].strip()
        spend(f"requests:{view.__class__.__name__}:{ip}", 20, 600)
        return True


class Address(serializers.Serializer):
    email = serializers.EmailField(max_length=254)

    def validate_email(self, value):
        return value.strip().lower()


class Registration(Address):
    full_name = serializers.CharField(max_length=150)
    institution = serializers.CharField(max_length=100)
    phone = serializers.RegexField(r"^\+[1-9][0-9]{7,14}$", max_length=16)
    password = serializers.CharField(write_only=True, trim_whitespace=False, max_length=128)
    confirm_password = serializers.CharField(write_only=True, trim_whitespace=False, max_length=128)

    def validate(self, data):
        if data["phone"].startswith("+91") and len(data["phone"]) != 13:
            raise serializers.ValidationError({"phone": "Enter 10 digits after +91."})
        if data.pop("confirm_password") != data["password"]:
            raise serializers.ValidationError({"confirm_password": "Passwords do not match."})
        validate_password(data["password"], User(email=data["email"], full_name=data["full_name"]))
        if User.objects.filter(email__iexact=data["email"]).exists():
            raise serializers.ValidationError({"email": "Email already registered. Sign in or reset your password."})
        return data


class LinkInput(serializers.Serializer):
    token = serializers.RegexField(r"^[A-Za-z0-9_-]{43}$", max_length=43, write_only=True)
    password = serializers.CharField(trim_whitespace=False, max_length=128, write_only=True)


class Detail(serializers.Serializer):
    detail = serializers.CharField()


class PublicAction(APIView):
    authentication_classes = ()
    permission_classes = (AllowAny,)
    throttle_classes = (AccountThrottle,)


def issue(email, purpose, details):
    spend("email:" + email, 3, 3600)
    spend("total-mail", 90, 86400)
    token = secrets.token_urlsafe(32)
    now = timezone.now()
    EmailLink.objects.filter(expires_at__lte=now).delete()
    EmailLink.objects.update_or_create(
        email=email, purpose=purpose, defaults={
            "digest": digest(token), "details": details,
            "expires_at": now + timedelta(minutes=20),
        },
    )
    deliver(email, purpose, token)


class Register(PublicAction):
    @extend_schema(request=Registration, responses={202: Detail})
    def post(self, request, version):
        if not settings.PUBLIC_REGISTRATION_ENABLED:
            raise MailUnavailable("Registration is not open yet.")
        check_mail()
        form = Registration(data=request.data)
        form.is_valid(raise_exception=True)
        data = dict(form.validated_data)
        email = data.pop("email")
        data["password"] = make_password(data["password"])
        issue(email, "verify", data)
        return Response({"detail": "Check your inbox and confirm your password to verify your email."}, status=202)


def consume(data, purpose):
    link = EmailLink.objects.select_for_update().filter(
        digest=digest(data["token"]), expires_at__gt=timezone.now(), purpose=purpose,
    ).first()
    if not link:
        raise serializers.ValidationError({"detail": "This link is invalid or expired. Request another email."})
    return link


class Verify(PublicAction):
    @extend_schema(request=LinkInput, responses={201: Detail})
    @transaction.atomic
    def post(self, request, version):
        if not settings.PUBLIC_REGISTRATION_ENABLED:
            raise MailUnavailable("Registration is not open yet.")
        form = LinkInput(data=request.data)
        form.is_valid(raise_exception=True)
        link = consume(form.validated_data, "verify")
        info = link.details
        if not check_password(form.validated_data["password"], info["password"]):
            raise serializers.ValidationError({"detail": "Use the password you entered at registration."})
        if User.objects.filter(email__iexact=link.email).exists():
            raise serializers.ValidationError({"email": "Already registered."})
        try:
            with transaction.atomic():
                user = User.objects.create(email=link.email, full_name=info["full_name"],
                                           password=info["password"], role=User.Role.TEACHER)
                code = user.pk.hex[:16]
                dept = Department.objects.create(name=f"{info['institution']} · {code}", code=code)
                TeacherProfile.objects.create(user=user, department=dept, phone=info["phone"], employee_id=user.pk.hex)
                TeacherWorkspace.objects.create(user=user, department=dept, institution=info["institution"])
        except IntegrityError:
            raise serializers.ValidationError({"detail": "Account already exists or could not be created."}) from None
        link.delete()
        return Response({"detail": "Email verified. Return to AttendAlert and sign in."}, status=201)


@never_cache
@require_GET
def account_page(request, purpose):
    nonce = secrets.token_hex(16)
    response = render(request, "accounts/confirm.html", {"purpose": purpose, "nonce": nonce})
    response["Content-Security-Policy"] = (
        f"default-src 'none'; script-src 'nonce-{nonce}'; connect-src 'self'; "
        "form-action 'none'; frame-ancestors 'none'; base-uri 'none'"
    )
    response["Referrer-Policy"] = "no-referrer"
    return response


class ForgotPassword(PublicAction):
    @extend_schema(request=Address, responses={202: Detail})
    def post(self, request, version):
        check_mail()
        form = Address(data=request.data)
        form.is_valid(raise_exception=True)
        email = form.validated_data["email"]
        user = User.objects.filter(email__iexact=email, is_active=True,
                                   is_staff=False, is_superuser=False, role=User.Role.TEACHER).first()
        if user:
            issue(email, "reset", {"user": str(user.pk), "version": user.session_version})
        else:
            spend("email:" + email, 3, 3600)
        return Response({"detail": "If this is an active teacher account, a reset link will arrive shortly."}, status=202)


class ResetInput(LinkInput):
    confirm_password = serializers.CharField(trim_whitespace=False, max_length=128, write_only=True)


class ResetPassword(PublicAction):
    @extend_schema(request=ResetInput, responses={200: Detail})
    @transaction.atomic
    def post(self, request, version):
        from rest_framework_simplejwt.token_blacklist.models import BlacklistedToken, OutstandingToken
        form = ResetInput(data=request.data)
        form.is_valid(raise_exception=True)
        data = form.validated_data
        link = consume(data, "reset")
        user = User.objects.select_for_update().filter(
            pk=link.details["user"], email__iexact=link.email, session_version=link.details["version"],
            is_active=True, is_staff=False, is_superuser=False, role=User.Role.TEACHER,
        ).first()
        if not user:
            raise serializers.ValidationError({"detail": "Request a fresh password reset link."})
        if data["password"] != data["confirm_password"]:
            raise serializers.ValidationError({"detail": "Passwords do not match."})
        from django.core.exceptions import ValidationError
        try:
            validate_password(data["password"], user)
        except ValidationError as exc:
            raise serializers.ValidationError({"password": exc.messages}) from None
        user.set_password(data["password"])
        user.session_version += 1
        user.save(update_fields=["password", "session_version", "updated_at"])
        user.devices.filter(revoked_at=None).update(
            revoked_at=timezone.now(), token_digest=None, code_digest=None,
        )
        BlacklistedToken.objects.bulk_create([
            BlacklistedToken(token=item)
            for item in OutstandingToken.objects.filter(user=user, expires_at__gt=timezone.now())
        ], ignore_conflicts=True)
        link.delete()
        return Response({"detail": "Password reset. Return to AttendAlert and sign in."})
