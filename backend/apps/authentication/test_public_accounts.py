import io
import re
import secrets
from unittest.mock import patch

from django.core import mail
from django.test import override_settings
from django.utils import timezone
from rest_framework.test import APITestCase

from apps.notifications.models import GuardianSmsConsent, SmsNotification
from .models import EmailLink, User


@override_settings(PUBLIC_REGISTRATION_ENABLED=True, LOCAL_SINGLE_TEACHER_MODE=False,
                   ACCOUNT_MAIL_LIVE=False, SMS_REQUIRE_VERIFIED_ACCOUNT=True,
                   EMAIL_BACKEND="django.core.mail.backends.locmem.EmailBackend")
class PublicAccounts(APITestCase):
    base = "/api/v1/"

    def setUp(self):
        self.password = secrets.token_urlsafe(22)
        self.data = dict(full_name="Teacher One", email="one@example.org", institution="College",
                         phone="+919876543210", password=self.password, confirm_password=self.password)

    def post(self, path, data, expected=201):
        response = self.client.post(self.base + path + "/", data, format="json")
        self.assertEqual(response.status_code, expected, path)
        return response.data

    def token(self):
        return re.search(r"#([\w-]{43})", mail.outbox[-1].body)[1]

    def teacher(self, email="one@example.org"):
        self.client.credentials()
        self.post("auth/register", dict(self.data, email=email, role="hod", is_superuser=True), 202)
        self.assertFalse(User.objects.filter(email=email).exists())
        proof = dict(token=self.token(), password=self.password)
        self.post("auth/verify", proof)
        self.post("auth/verify", proof, 400)
        user = User.objects.get(email=email)
        self.assertEqual(user.role, User.Role.TEACHER)
        self.assertFalse(user.is_staff or user.is_superuser)
        self.assertTrue(user.check_password(self.password))
        pair = self.post("auth/login", dict(email=email, password=self.password), 200)
        self.client.credentials(HTTP_AUTHORIZATION="Bearer " + pair["access"])
        return user, pair

    def test_registration_and_reset(self):
        for changes in [dict(email="bad"), dict(phone="123"), dict(confirm_password="oops"),
                        dict(password="123", confirm_password="123")]:
            self.post("auth/register", dict(self.data, **changes), 400)
        user, pair = self.teacher()
        self.post("auth/register", dict(self.data, email=user.email.upper()), 400)
        self.post("academics/departments", {}, 403)
        self.post("people/teachers", {}, 403)
        self.post("auth/login", dict(email=user.email, password="incorrect"), 401)
        self.post("auth/forgot-password", dict(email=user.email), 202)
        new = secrets.token_urlsafe(24)
        reset = dict(token=self.token(), password=new, confirm_password=new)
        self.post("auth/reset", reset, 200)
        self.post("auth/reset", reset, 400)
        self.assertEqual(self.client.get(self.base + "auth/profile/").status_code, 401)
        self.client.credentials()
        self.post("auth/refresh", dict(refresh=pair["refresh"]), 401)
        self.post("auth/login", dict(email=user.email, password=self.password), 401)
        self.post("auth/login", dict(email=user.email, password=new), 200)

    def test_expiry_and_limits(self):
        for _ in range(3):
            self.post("auth/register", self.data, 202)
        self.post("auth/register", self.data, 429)
        EmailLink.objects.update(expires_at=timezone.now())
        self.post("auth/verify", dict(token=self.token(), password=self.password), 400)

    @override_settings(ACCOUNT_MAIL_LIVE=True, ACCOUNT_ORIGIN="https://example.org",
                       ALLOWED_HOSTS=["testserver", "example.org"], RESEND_API_KEY="",
                       EMAIL_FROM="test@example.org")
    @patch("apps.authentication.mailer.urlopen")
    def test_mail_gate(self, send):
        self.post("auth/register", self.data, 503)
        send.assert_not_called()
        with self.settings(RESEND_API_KEY=secrets.token_hex()):
            send.return_value = io.BytesIO(b'{"id":"accepted"}')
            self.post("auth/register", self.data, 202)
            self.assertEqual(send.call_args.args[0].full_url, "https://api.resend.com/emails")

    def setup_class(self, user):
        dept = user.workspace.department_id
        today = timezone.localdate()
        dates = dict(start_date=str(today - timezone.timedelta(days=7)),
                     end_date=str(today + timezone.timedelta(days=7)))
        year = self.post("academics/academic-years", dict(name="Term", is_current=True, **dates))["id"]
        term = self.post("academics/semesters", dict(academic_year=year, name="First", number=1, **dates))["id"]
        common = dict(department=dept, semester=term)
        group = self.post("academics/classes", dict(name="CS", section="A", academic_year=year, **common))["id"]
        subject = self.post("academics/subjects", dict(code="CS1", name="Computing", **common))["id"]
        offering = self.post("assignments/teaching", dict(class_section=group, subject=subject))["id"]
        learner = self.post("people/students", dict(student_id="ABC123", roll_number="1", full_name="Student",
                            class_section=group, phone="+919876543210", guardian_name="Parent",
                            guardian_phone="+919876543211", additional_guardian_phone="+919876543212"))["id"]
        return group, subject, offering, learner

    @override_settings(SMS_ATTENDANCE_NOTIFICATIONS_ENABLED=True)
    @patch("apps.notifications.services.get_sms_provider")
    def test_private_workspaces_and_notifications(self, provider):
        provider.return_value.send.return_value = ("mocked", {"status": "queued"})
        first, _ = self.teacher()
        group, subject, offering, student = self.setup_class(first)
        batch = dict(assignment=offering, date=str(timezone.localdate()))
        for period, state in enumerate(["present", "absent", "present", "absent"], 1):
            if period == 2:
                first.workspace.sms_daily_limit = 3
                first.workspace.save()
                GuardianSmsConsent.objects.create(student_id=student, phone="+919876543211", evidence_reference="mock")
            if period == 3:
                GuardianSmsConsent.objects.create(student_id=student, phone="+919876543212", evidence_reference="mock")
            batch.update(period=period, records=[dict(student=student, status=state)])
            with self.captureOnCommitCallbacks(execute=True):
                self.post("attendance/records/batch", batch)
            self.assertEqual(provider.return_value.send.call_count, [0, 1, 3, 3][period - 1])
        self.post("attendance/records/batch", batch, 400)
        self.assertEqual(SmsNotification.objects.count(), 8)
        second, _ = self.teacher("two@example.org")
        for path in ["people/students", "academics/classes", "academics/subjects", "academics/academic-years",
                     "academics/semesters", "attendance/records", "notifications/sms", "assignments/teaching"]:
            data = self.client.get(self.base + path + "/").data
            self.assertFalse(data.get("results") if isinstance(data, dict) else data, path)
        self.setup_class(second)
        self.post("attendance/records/batch", batch, 403)
        self.post("assignments/teaching", dict(class_section=group, subject=subject), 400)
        self.assertEqual(self.client.delete(f"{self.base}people/students/{student}/").status_code, 404)
