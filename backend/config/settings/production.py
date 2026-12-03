from django.core.exceptions import ImproperlyConfigured

from .base import *

DEBUG = False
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

if SECRET_KEY == "development-only-insecure-secret-change-me" or len(SECRET_KEY) < 50:
    raise ImproperlyConfigured("Set DJANGO_SECRET_KEY to a strong secret of at least 50 characters.")
if DB_ENGINE != "postgresql":
    raise ImproperlyConfigured("Production requires DB_ENGINE=postgresql.")
if not env_list("DJANGO_ALLOWED_HOSTS"):
    raise ImproperlyConfigured("Set DJANGO_ALLOWED_HOSTS to the production host names.")
if "*" in ALLOWED_HOSTS:
    raise ImproperlyConfigured("Production DJANGO_ALLOWED_HOSTS must not contain '*'.")
for variable in ("DB_NAME", "DB_USER", "DB_PASSWORD", "DB_HOST"):
    if not os.getenv(variable):
        raise ImproperlyConfigured(f"Set {variable} for the production database connection.")

CORS_ALLOWED_ORIGINS = env_list("CORS_ALLOWED_ORIGINS")
CSRF_TRUSTED_ORIGINS = env_list("CSRF_TRUSTED_ORIGINS")
if any(
    not origin.startswith("https://")
    for origin in CORS_ALLOWED_ORIGINS + CSRF_TRUSTED_ORIGINS
):
    raise ImproperlyConfigured("Production CORS and CSRF trusted origins must use HTTPS.")
