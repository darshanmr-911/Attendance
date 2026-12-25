from drf_spectacular.extensions import OpenApiAuthenticationExtension
from rest_framework_simplejwt.authentication import JWTAuthentication
from rest_framework_simplejwt.exceptions import AuthenticationFailed
from rest_framework_simplejwt.serializers import TokenRefreshSerializer

from .models import User


def check_version(user, token):
    # Existing accounts have version zero, including tokens from before migration.
    if not user or user.session_version != token.get("session_version", 0):
        raise AuthenticationFailed("Sign in again.")


class SessionAuthentication(JWTAuthentication):
    def get_user(self, validated_token):
        user = super().get_user(validated_token)
        check_version(user, validated_token)
        return user


class SessionScheme(OpenApiAuthenticationExtension):
    target_class = SessionAuthentication
    name = "jwtAuth"

    def get_security_definition(self, auto_schema):
        return {"type": "http", "scheme": "bearer", "bearerFormat": "JWT"}


class SessionRefreshSerializer(TokenRefreshSerializer):
    def validate(self, attrs):
        token = self.token_class(attrs["refresh"])
        check_version(User.objects.filter(pk=token.get("user_id")).first(), token)
        return super().validate(attrs)
