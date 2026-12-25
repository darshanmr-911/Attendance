from datetime import timedelta

from django.utils import timezone
from rest_framework.test import APITestCase

from apps.academics.models import Department
from apps.people.models import TeacherProfile
from .devices import issue_code
from .models import TeacherDevice, User


class DeviceTests(APITestCase):
    def setUp(self):
        self.user = User.objects.create_user(email="demo@example.org", full_name="Teacher")
        self.profile = TeacherProfile.objects.create(
            user=self.user, employee_id="T01",
            department=Department.objects.create(name="Demo", code="D"),
        )

    def enroll(self, code):
        return self.client.post("/api/v1/auth/devices/enroll/", {"code": code}, format="json")

    def test_one_time_device_revocation_is_scoped(self):
        code = issue_code(self.user)
        response = self.enroll(code)
        self.assertEqual(response.status_code, 201)
        token = response.data["token"]
        device = TeacherDevice.objects.get()
        self.assertIsNone(device.code_digest)
        self.assertNotEqual(device.token_digest, token)
        self.assertEqual(self.enroll(code).status_code, 400)
        second = self.enroll(issue_code(self.user)).data["token"]
        self.client.credentials(HTTP_AUTHORIZATION="Device " + token)
        profile = "/api/v1/auth/profile/"
        self.assertEqual(self.client.get(profile).data["role"], "teacher")
        self.assertEqual(self.client.post("/api/v1/auth/devices/revoke/").status_code, 204)
        self.assertEqual(self.client.get(profile).status_code, 401)
        self.client.credentials(HTTP_AUTHORIZATION="Device " + second)
        self.assertEqual(self.client.get(profile).status_code, 200)
        self.profile.is_active = False
        self.profile.save()
        self.assertEqual(self.client.get(profile).status_code, 401)

    def test_expired_code_and_elevated_accounts_cannot_enroll(self):
        code = issue_code(self.user)
        TeacherDevice.objects.update(expires_at=timezone.now() - timedelta(seconds=1))
        self.assertEqual(self.enroll(code).status_code, 400)
        self.user.is_superuser = True
        with self.assertRaises(ValueError):
            issue_code(self.user)

    def test_admin_can_issue_a_non_cacheable_code(self):
        admin = User.objects.create_superuser(email="admin@example.org", full_name="Admin")
        self.client.force_login(admin)
        response = self.client.post("/admin/people/teacherprofile/", {
            "action": "enroll_device", "_selected_action": [self.profile.pk],
        }, format="multipart")
        self.assertEqual(response.status_code, 200)
        self.assertIn("no-store", response["Cache-Control"])
        self.assertEqual(self.enroll(response.context_data["code"]).status_code, 201)
