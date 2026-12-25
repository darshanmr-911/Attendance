import os
from datetime import timedelta
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlparse

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parents[2]
load_dotenv(BASE_DIR / ".env", override=False)


def env_bool(name, default=False):
    value = os.getenv(name)
    if value is None:
        return default
    return value.strip().lower() in {"1", "true", "yes", "on"}


def env_list(name, default=""):
    return [value.strip() for value in os.getenv(name, default).split(",") if value.strip()]


SECRET_KEY = os.getenv("DJANGO_SECRET_KEY", "development-only-insecure-secret-change-me")
DEBUG = False
LOCAL_SINGLE_TEACHER_MODE = False
ALLOWED_HOSTS = env_list(
    "DJANGO_ALLOWED_HOSTS",
    "localhost,127.0.0.1,::1,testserver",
)

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    "rest_framework",
    "rest_framework_simplejwt.token_blacklist",
    "django_filters",
    "corsheaders",
    "drf_spectacular",
    "apps.authentication.apps.AuthenticationConfig",
    "apps.health.apps.HealthConfig",
    "apps.academics.apps.AcademicsConfig",
    "apps.people.apps.PeopleConfig",
    "apps.assignments.apps.AssignmentsConfig",
    "apps.attendance.apps.AttendanceConfig",
    "apps.reports.apps.ReportsConfig",
    "apps.dashboard.apps.DashboardConfig",
    "apps.notifications.apps.NotificationsConfig",
]

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "corsheaders.middleware.CorsMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"
TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "DIRS": [],
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
            ],
        },
    },
]
WSGI_APPLICATION = "config.wsgi.application"
ASGI_APPLICATION = "config.asgi.application"

def parse_database_url(database_url, conn_max_age=60):
    parsed = urlparse(database_url.strip())
    if parsed.scheme not in {"postgres", "postgresql"}:
        raise ValueError(
            "DATABASE_URL must use the 'postgres://' or 'postgresql://' scheme."
        )
    db_name = unquote(parsed.path.lstrip("/"))
    if not db_name or not parsed.hostname:
        raise ValueError("DATABASE_URL must include a hostname and database name.")
    options = {"connect_timeout": 5}
    query_params = parse_qs(parsed.query)
    if "sslmode" in query_params and query_params["sslmode"]:
        options["sslmode"] = query_params["sslmode"][-1]
    return {
        "ENGINE": "django.db.backends.postgresql",
        "NAME": db_name,
        "USER": unquote(parsed.username or ""),
        "PASSWORD": unquote(parsed.password or ""),
        "HOST": parsed.hostname,
        "PORT": str(parsed.port or 5432),
        "CONN_MAX_AGE": conn_max_age,
        "OPTIONS": options,
    }


DATABASE_URL = os.getenv("DATABASE_URL", "").strip()
DB_CONN_MAX_AGE = int(os.getenv("DB_CONN_MAX_AGE", "60"))
DB_ENGINE = os.getenv("DB_ENGINE", "sqlite").strip().lower()
if DATABASE_URL:
    DB_ENGINE = "postgresql"
    DATABASES = {
        "default": parse_database_url(DATABASE_URL, conn_max_age=DB_CONN_MAX_AGE),
    }
elif DB_ENGINE == "postgresql":
    DATABASES = {
        "default": {
            "ENGINE": "django.db.backends.postgresql",
            "NAME": os.getenv("DB_NAME", "attendalert"),
            "USER": os.getenv("DB_USER", "attendalert_user"),
            "PASSWORD": os.getenv("DB_PASSWORD", ""),
            "HOST": os.getenv("DB_HOST", "127.0.0.1"),
            "PORT": os.getenv("DB_PORT", "5432"),
            "CONN_MAX_AGE": DB_CONN_MAX_AGE,
            "OPTIONS": {"connect_timeout": 5},
        }
    }
elif DB_ENGINE == "sqlite":
    DATABASES = {
        "default": {
            "ENGINE": "django.db.backends.sqlite3",
            "NAME": BASE_DIR / "db.sqlite3",
        }
    }
else:
    raise ValueError("DB_ENGINE must be either 'postgresql' or 'sqlite'.")

AUTH_USER_MODEL = "authentication.User"
AUTHENTICATION_BACKENDS = ["django.contrib.auth.backends.ModelBackend"]

AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.UserAttributeSimilarityValidator"},
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator"},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.NumericPasswordValidator"},
]

LANGUAGE_CODE = "en-us"
TIME_ZONE = "UTC"
USE_I18N = True
USE_TZ = True

STATIC_URL = "static/"
STATIC_ROOT = BASE_DIR / "staticfiles"
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": [
        "apps.authentication.sessions.SessionAuthentication",
        "apps.authentication.devices.DeviceAuthentication",
        "apps.authentication.local_single_teacher.LocalSingleTeacherAuthentication",
    ],
    "DEFAULT_PERMISSION_CLASSES": [
        "rest_framework.permissions.IsAuthenticated",
    ],
    "DEFAULT_FILTER_BACKENDS": ["django_filters.rest_framework.DjangoFilterBackend"],
    "DEFAULT_VERSIONING_CLASS": "rest_framework.versioning.URLPathVersioning",
    "DEFAULT_VERSION": "v1",
    "ALLOWED_VERSIONS": ["v1"],
    "VERSION_PARAM": "version",
    "DEFAULT_SCHEMA_CLASS": "drf_spectacular.openapi.AutoSchema",
    "DEFAULT_RENDERER_CLASSES": ["rest_framework.renderers.JSONRenderer"],
    "DEFAULT_PARSER_CLASSES": ["rest_framework.parsers.JSONParser"],
}

SIMPLE_JWT = {
    "ACCESS_TOKEN_LIFETIME": timedelta(minutes=15),
    "REFRESH_TOKEN_LIFETIME": timedelta(days=30),
    "TOKEN_REFRESH_SERIALIZER": "apps.authentication.sessions.SessionRefreshSerializer",
    "ROTATE_REFRESH_TOKENS": True,
    "BLACKLIST_AFTER_ROTATION": True,
    "AUTH_HEADER_TYPES": ("Bearer",),
    "USER_ID_FIELD": "id",
    "USER_ID_CLAIM": "user_id",
}

CORS_ALLOWED_ORIGINS = env_list("CORS_ALLOWED_ORIGINS")
CORS_ALLOW_CREDENTIALS = False
CSRF_TRUSTED_ORIGINS = env_list("CSRF_TRUSTED_ORIGINS")

SECURE_CONTENT_TYPE_NOSNIFF = True
X_FRAME_OPTIONS = "DENY"
SESSION_COOKIE_HTTPONLY = True
CSRF_COOKIE_HTTPONLY = True
SECURE_REFERRER_POLICY = "same-origin"

ATTENDANCE_SHORTAGE_THRESHOLD = int(os.getenv("ATTENDANCE_SHORTAGE_THRESHOLD", "75"))
if not 0 <= ATTENDANCE_SHORTAGE_THRESHOLD <= 100:
    raise ValueError("ATTENDANCE_SHORTAGE_THRESHOLD must be between 0 and 100.")

SMS_PROVIDER = os.getenv("SMS_PROVIDER", "twilio").strip().lower()
SMS_ABSENCE_NOTIFICATIONS_ENABLED = env_bool("SMS_ABSENCE_NOTIFICATIONS_ENABLED")
SMS_ATTENDANCE_NOTIFICATIONS_ENABLED = env_bool(
    "SMS_ATTENDANCE_NOTIFICATIONS_ENABLED",
    SMS_ABSENCE_NOTIFICATIONS_ENABLED,
)
SMS_SHORTAGE_NOTIFICATIONS_ENABLED = env_bool("SMS_SHORTAGE_NOTIFICATIONS_ENABLED")
SMS_REQUEST_TIMEOUT = float(os.getenv("SMS_REQUEST_TIMEOUT", "5"))
SMS_MAX_ATTEMPTS = int(os.getenv("SMS_MAX_ATTEMPTS", "5"))
SMS_RETRY_INTERVAL_SECONDS = int(os.getenv("SMS_RETRY_INTERVAL_SECONDS", "300"))
TWILIO_ACCOUNT_SID = os.getenv("TWILIO_ACCOUNT_SID", "").strip()
TWILIO_AUTH_TOKEN = os.getenv("TWILIO_AUTH_TOKEN", "").strip()
TWILIO_FROM_NUMBER = (
    os.getenv("TWILIO_FROM_NUMBER") or os.getenv("TWILIO_PHONE_NUMBER") or ""
).strip()
TWILIO_PHONE_NUMBER = TWILIO_FROM_NUMBER
TWILIO_STATUS_CALLBACK_URL = os.getenv("TWILIO_STATUS_CALLBACK_URL", "").strip()
if SMS_REQUEST_TIMEOUT <= 0 or SMS_MAX_ATTEMPTS < 1 or SMS_RETRY_INTERVAL_SECONDS < 1:
    raise ValueError("SMS timeout, attempts, and retry interval must be positive.")
if (
    SMS_ATTENDANCE_NOTIFICATIONS_ENABLED
    or SMS_ABSENCE_NOTIFICATIONS_ENABLED
    or SMS_SHORTAGE_NOTIFICATIONS_ENABLED
):
    if SMS_PROVIDER != "twilio":
        raise ValueError("SMS_PROVIDER must be 'twilio' when SMS notifications are enabled.")
    if not (TWILIO_ACCOUNT_SID and TWILIO_AUTH_TOKEN and TWILIO_FROM_NUMBER):
        raise ValueError("Twilio credentials and sender number are required when SMS notifications are enabled.")

SPECTACULAR_SETTINGS = {
    "TITLE": "AttendAlert API",
    "DESCRIPTION": (
        "Version 1 API for role-scoped academic management, attendance, analytics, "
        "reporting, and parent notifications."
    ),
    "VERSION": "1.0.0",
    "SERVE_INCLUDE_SCHEMA": False,
    "ENUM_NAME_OVERRIDES": {
        "AttendanceStatusEnum": [
            ("present", "Present"),
            ("absent", "Absent"),
            ("late", "Late"),
            ("excused", "Excused"),
        ],
        "SmsNotificationStatusEnum": [
            ("pending", "Pending"),
            ("sent", "Accepted by provider"),
            ("delivered", "Delivered"),
            ("failed", "Failed"),
        ],
    },
}

LOG_LEVEL = os.getenv("DJANGO_LOG_LEVEL", "INFO").upper()
LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "formatters": {
        "standard": {
            "format": "%(asctime)s %(levelname)s %(name)s %(message)s",
        },
    },
    "handlers": {
        "console": {
            "class": "logging.StreamHandler",
            "formatter": "standard",
        },
    },
    "root": {"handlers": ["console"], "level": LOG_LEVEL},
    "loggers": {
        "django.security": {"handlers": ["console"], "level": "WARNING", "propagate": False},
    },
}

# Never infer the origin of an emailed link from a request Host header.
ACCOUNT_ORIGIN = os.getenv("ACCOUNT_ORIGIN", "http://localhost:8000").rstrip("/")
PUBLIC_REGISTRATION_ENABLED = env_bool("PUBLIC_REGISTRATION_ENABLED", False)
RESEND_API_KEY = os.getenv("RESEND_API_KEY", "").strip()
EMAIL_FROM = os.getenv("EMAIL_FROM", "").strip()
ACCOUNT_MAIL_LIVE = False
EMAIL_BACKEND = "django.core.mail.backends.locmem.EmailBackend"

SMS_REQUIRE_VERIFIED_ACCOUNT = False
