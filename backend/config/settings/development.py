import os

from .base import *

DEBUG = env_bool("DJANGO_DEBUG", True)
LOCAL_SINGLE_TEACHER_MODE = env_bool("LOCAL_SINGLE_TEACHER_MODE", True)
INTERNAL_IPS = ["127.0.0.1"]

if not CORS_ALLOWED_ORIGINS:
    CORS_ALLOWED_ORIGINS = ["http://localhost:3000", "http://127.0.0.1:3000"]
