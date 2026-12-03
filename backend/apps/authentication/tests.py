from django.contrib.auth import get_user_model
from rest_framework import status
from rest_framework.test import APITestCase
from rest_framework_simplejwt.tokens import RefreshToken

User = get_user_model()


class UserModelTests(APITestCase):
    def test_user_has_uuid_and_hashed_password(self):
        user = User.objects.create_user(
            email="  Person@Example.com ",
            full_name="  Example Person ",
            password="Correct-Horse-Battery-42",
        )

        self.assertIsNotNone(user.pk)
        self.assertEqual(user.email, "person@example.com")
        self.assertEqual(user.full_name, "Example Person")
        self.assertNotEqual(user.password, "Correct-Horse-Battery-42")
        self.assertTrue(user.check_password("Correct-Horse-Battery-42"))


class AuthenticationApiTests(APITestCase):
    def setUp(self):
        self.password = "Strong-Password-123!"
        self.user = User.objects.create_user(
            email="teacher@example.com",
            full_name="A Teacher",
            password=self.password,
        )

    def test_login_returns_access_and_refresh_tokens(self):
        response = self.client.post(
            "/api/v1/auth/login/",
            {"email": self.user.email, "password": self.password},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertIn("access", response.data)
        self.assertIn("refresh", response.data)

    def test_login_normalizes_email_case_and_whitespace(self):
        response = self.client.post(
            "/api/v1/auth/login/",
            {"email": f" {self.user.email.upper()} ", "password": self.password},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)

    def test_login_rejects_invalid_credentials(self):
        response = self.client.post(
            "/api/v1/auth/login/",
            {"email": self.user.email, "password": "incorrect"},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)

    def test_login_rejects_nonexistent_email(self):
        response = self.client.post(
            "/api/v1/auth/login/",
            {"email": "missing@example.com", "password": self.password},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)

    def test_login_rejects_inactive_user(self):
        self.user.is_active = False
        self.user.save(update_fields=["is_active"])

        response = self.client.post(
            "/api/v1/auth/login/",
            {"email": self.user.email, "password": self.password},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)

    def test_login_requires_email_and_password(self):
        missing_email = self.client.post(
            "/api/v1/auth/login/",
            {"password": self.password},
            format="json",
        )
        missing_password = self.client.post(
            "/api/v1/auth/login/",
            {"email": self.user.email},
            format="json",
        )

        self.assertEqual(missing_email.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("email", missing_email.data)
        self.assertEqual(missing_password.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("password", missing_password.data)

    def test_refresh_returns_a_new_access_token(self):
        refresh = RefreshToken.for_user(self.user)

        response = self.client.post(
            "/api/v1/auth/refresh/",
            {"refresh": str(refresh)},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertIn("access", response.data)
        self.assertIn("refresh", response.data)

    def test_profile_requires_authentication_and_returns_safe_user_fields(self):
        unauthenticated = self.client.get("/api/v1/auth/profile/")
        self.assertEqual(unauthenticated.status_code, status.HTTP_401_UNAUTHORIZED)

        self.client.force_authenticate(user=self.user)
        response = self.client.get("/api/v1/auth/profile/")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["email"], self.user.email)
        self.assertEqual(response.data["full_name"], self.user.full_name)
        self.assertNotIn("password", response.data)

    def test_logout_blacklists_the_current_users_refresh_token(self):
        refresh = RefreshToken.for_user(self.user)
        self.client.force_authenticate(user=self.user)

        response = self.client.post(
            "/api/v1/auth/logout/",
            {"refresh": str(refresh)},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_205_RESET_CONTENT)
        refresh_response = self.client.post(
            "/api/v1/auth/refresh/",
            {"refresh": str(refresh)},
            format="json",
        )
        self.assertEqual(refresh_response.status_code, status.HTTP_401_UNAUTHORIZED)

    def test_logout_rejects_unauthenticated_requests(self):
        response = self.client.post(
            "/api/v1/auth/logout/",
            {"refresh": "not-a-token"},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)


class AdminAccessTests(APITestCase):
    def test_admin_user_management_redirects_anonymous_users_to_login(self):
        response = self.client.get("/admin/authentication/user/")

        self.assertEqual(response.status_code, status.HTTP_302_FOUND)
        self.assertIn("/admin/login/", response["Location"])
