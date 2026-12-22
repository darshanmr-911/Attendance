from types import SimpleNamespace
from django.contrib.auth import get_user_model
from django.test import override_settings
from rest_framework import status
from rest_framework.test import APITestCase
from rest_framework_simplejwt.tokens import RefreshToken

from apps.academics.models import Department

from .permissions import IsHOD, IsHODOrTeacher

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
        self.assertEqual(user.role, User.Role.TEACHER)


class RolePermissionTests(APITestCase):
    def test_hod_permission_rejects_teachers_and_accepts_hods(self):
        permission = IsHOD()
        teacher = User.objects.create_user(
            email="teacher@example.com", full_name="Teacher", password="Secure-Password-1!"
        )
        department = Department.objects.create(name="Computer Science", code="CSE")
        hod = User.objects.create_user(
            email="hod@example.com", full_name="HOD", password="Secure-Password-1!",
            role=User.Role.HOD, department=department,
        )

        self.assertFalse(permission.has_permission(SimpleNamespace(user=teacher), None))
        self.assertTrue(permission.has_permission(SimpleNamespace(user=hod), None))

    def test_hod_or_teacher_permission_accepts_both_roles(self):
        permission = IsHODOrTeacher()
        department = Department.objects.create(name="Computer Science", code="CSE")
        for role in User.Role.values:
            with self.subTest(role=role):
                user = User.objects.create_user(
                    email=f"{role}@example.com",
                    full_name=role,
                    password="Secure-Password-1!",
                    role=role,
                    department=department if role == User.Role.HOD else None,
                )
                self.assertTrue(permission.has_permission(SimpleNamespace(user=user), None))

    def test_unassigned_hod_is_denied_until_a_department_is_configured(self):
        permission = IsHODOrTeacher()
        hod = User.objects.create_user(
            email="unassigned-hod@example.com", full_name="Unassigned HOD",
            password="Secure-Password-1!", role=User.Role.HOD,
        )

        self.assertFalse(permission.has_permission(SimpleNamespace(user=hod), None))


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
        self.assertEqual(response.data["role"], User.Role.TEACHER)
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

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_local_teacher_can_use_student_api_without_an_account(self):
        response = self.client.get(
            "/api/v1/people/students/",
            REMOTE_ADDR="127.0.0.1",
            HTTP_HOST="127.0.0.1",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data, [])

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_local_teacher_profile_uses_a_synthetic_identity(self):
        response = self.client.get(
            "/api/v1/auth/profile/",
            REMOTE_ADDR="127.0.0.1",
            HTTP_HOST="localhost",
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["role"], User.Role.TEACHER)
        self.assertEqual(response.data["email"], "local-teacher@attendalert.local")
        self.assertFalse(User.objects.filter(email=response.data["email"]).exists())

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_jwt_bearer_token_takes_precedence_over_local_teacher_mode(self):
        login = self.client.post(
            "/api/v1/auth/login/",
            {"email": self.user.email, "password": self.password},
            format="json",
            REMOTE_ADDR="127.0.0.1",
            HTTP_HOST="127.0.0.1",
        )
        self.assertEqual(login.status_code, status.HTTP_200_OK)

        headers = {
            "REMOTE_ADDR": "127.0.0.1",
            "HTTP_HOST": "127.0.0.1",
            "HTTP_AUTHORIZATION": f"Bearer {login.data['access']}",
        }
        profile = self.client.get("/api/v1/auth/profile/", **headers)
        self.assertEqual(profile.status_code, status.HTTP_200_OK)
        self.assertEqual(profile.data["email"], self.user.email)

        logout = self.client.post(
            "/api/v1/auth/logout/",
            {"refresh": login.data["refresh"]},
            format="json",
            **headers,
        )
        self.assertEqual(logout.status_code, status.HTTP_205_RESET_CONTENT)

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_local_teacher_api_rejects_non_loopback_clients(self):
        response = self.client.get(
            "/api/v1/people/students/",
            REMOTE_ADDR="192.0.2.10",
            HTTP_HOST="127.0.0.1",
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_local_teacher_api_rejects_forwarded_requests(self):
        response = self.client.get(
            "/api/v1/people/students/",
            REMOTE_ADDR="127.0.0.1",
            HTTP_HOST="127.0.0.1",
            HTTP_X_FORWARDED_FOR="192.0.2.10",
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)

    @override_settings(DEBUG=False, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_local_teacher_api_is_disabled_when_debug_is_off(self):
        response = self.client.get(
            "/api/v1/people/students/",
            REMOTE_ADDR="127.0.0.1",
            HTTP_HOST="127.0.0.1",
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)


class AdminAccessTests(APITestCase):
    def test_admin_user_management_redirects_anonymous_users_to_login(self):
        response = self.client.get("/admin/authentication/user/")

        self.assertEqual(response.status_code, status.HTTP_302_FOUND)
        self.assertIn("/admin/login/", response["Location"])
