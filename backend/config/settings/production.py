import base64
import binascii
import os

from django.core.exceptions import ImproperlyConfigured

from .base import *

DEBUG = False
LOCAL_SINGLE_TEACHER_MODE = False
MIDDLEWARE.insert(1, "whitenoise.middleware.WhiteNoiseMiddleware")
STORAGES = {
    "default": {"BACKEND": "django.core.files.storage.FileSystemStorage"},
    "staticfiles": {
        "BACKEND": "whitenoise.storage.CompressedManifestStaticFilesStorage",
    },
}
SECURE_SSL_REDIRECT = True
SESSION_COOKIE_SECURE = True
CSRF_COOKIE_SECURE = True
SECURE_HSTS_SECONDS = int(os.getenv("SECURE_HSTS_SECONDS", "31536000"))
SECURE_HSTS_INCLUDE_SUBDOMAINS = env_bool("SECURE_HSTS_INCLUDE_SUBDOMAINS", False)
SECURE_HSTS_PRELOAD = env_bool("SECURE_HSTS_PRELOAD", False)
SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")

RENDER_EXTERNAL_HOSTNAME = os.getenv("RENDER_EXTERNAL_HOSTNAME", "").strip()
ALLOWED_HOSTS = env_list("DJANGO_ALLOWED_HOSTS")
if RENDER_EXTERNAL_HOSTNAME and RENDER_EXTERNAL_HOSTNAME not in ALLOWED_HOSTS:
    ALLOWED_HOSTS.append(RENDER_EXTERNAL_HOSTNAME)

# Render generateValue supplies 32 random bytes as padded or unpadded
# Base64. Hex preserves the same bytes and meets Django's length check.
if RENDER_EXTERNAL_HOSTNAME and len(SECRET_KEY) in (43, 44):
    try:
        _raw_key = base64.b64decode(
            SECRET_KEY.ljust(44, "="), altchars=b"-_", validate=True
        )
    except (ValueError, binascii.Error):
        _raw_key = b""
    if len(_raw_key) == 32 and len(set(_raw_key)) >= 16:
        SECRET_KEY = _raw_key.hex()
    del _raw_key

if SECRET_KEY == "development-only-insecure-secret-change-me" or len(SECRET_KEY) < 50:
    raise ImproperlyConfigured("Set DJANGO_SECRET_KEY to a strong secret of at least 50 characters.")
if DB_ENGINE != "postgresql":
    raise ImproperlyConfigured("Production requires PostgreSQL (set DATABASE_URL or DB_ENGINE=postgresql).")
if not ALLOWED_HOSTS:
    raise ImproperlyConfigured("Set DJANGO_ALLOWED_HOSTS (or RENDER_EXTERNAL_HOSTNAME) to the production host names.")
if "*" in ALLOWED_HOSTS:
    raise ImproperlyConfigured("Production DJANGO_ALLOWED_HOSTS must not contain '*'.")

_default_db = DATABASES.get("default", {})
for _db_key, _env_label in (
    ("NAME", "DB_NAME"),
    ("USER", "DB_USER"),
    ("PASSWORD", "DB_PASSWORD"),
    ("HOST", "DB_HOST"),
):
    if not _default_db.get(_db_key):
        raise ImproperlyConfigured(
            f"Set {_env_label} (or a complete DATABASE_URL) for the production database connection."
        )

CORS_ALLOWED_ORIGINS = env_list("CORS_ALLOWED_ORIGINS")
CSRF_TRUSTED_ORIGINS = env_list("CSRF_TRUSTED_ORIGINS")
if RENDER_EXTERNAL_HOSTNAME:
    _render_origin = f"https://{RENDER_EXTERNAL_HOSTNAME}"
    if _render_origin not in CSRF_TRUSTED_ORIGINS:
        CSRF_TRUSTED_ORIGINS.append(_render_origin)

if any(
    not origin.startswith("https://")
    for origin in CORS_ALLOWED_ORIGINS + CSRF_TRUSTED_ORIGINS
):
    raise ImproperlyConfigured("Production CORS and CSRF trusted origins must use HTTPS.")

ACCOUNT_MAIL_LIVE = True
ACCOUNT_ORIGIN = os.getenv("ACCOUNT_ORIGIN", f"https://{RENDER_EXTERNAL_HOSTNAME}").rstrip("/")

SMS_REQUIRE_VERIFIED_ACCOUNT = True
