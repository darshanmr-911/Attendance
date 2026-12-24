from unittest.mock import patch

from django.db import OperationalError
from django.test import SimpleTestCase
from rest_framework import status
from rest_framework.test import APITestCase

from config.settings.base import parse_database_url


class HealthCheckTests(APITestCase):
    def test_database_failure_returns_generic_unavailable(self):
        with patch("apps.health.views.connection.cursor", side_effect=OperationalError("private")):
            response = self.client.get("/api/v1/health/")
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json(), {"status": "unavailable"})

    def test_health_check_is_public_and_returns_expected_payload(self):
        response = self.client.get("/api/v1/health/")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            response.json(),
            {"status": "healthy", "application": "AttendAlert"},
        )


class DatabaseUrlParsingTests(SimpleTestCase):
    def test_parses_render_postgres_url_with_sslmode_and_encoded_password(self):
        cfg = parse_database_url(
            "postgres://attendalert_user:p%40ss%3Aword@dpg-example.render.com:5432/attendalert_prod?sslmode=require",
            conn_max_age=120,
        )

        self.assertEqual(cfg["ENGINE"], "django.db.backends.postgresql")
        self.assertEqual(cfg["NAME"], "attendalert_prod")
        self.assertEqual(cfg["USER"], "attendalert_user")
        self.assertEqual(cfg["PASSWORD"], "p@ss:word")
        self.assertEqual(cfg["HOST"], "dpg-example.render.com")
        self.assertEqual(cfg["PORT"], "5432")
        self.assertEqual(cfg["CONN_MAX_AGE"], 120)
        self.assertEqual(
            cfg["OPTIONS"],
            {"connect_timeout": 5, "sslmode": "require"},
        )

    def test_rejects_unsupported_database_url_scheme(self):
        with self.assertRaises(ValueError):
            parse_database_url("mysql://user:pass@localhost:3306/db")
