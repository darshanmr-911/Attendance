import json
from datetime import date, timedelta
from io import BytesIO
from unittest.mock import MagicMock, Mock, patch
from urllib.error import HTTPError
from urllib.parse import parse_qs

from django.contrib.auth import get_user_model
from django.test import TestCase, override_settings
from django.utils import timezone
from rest_framework import status
from rest_framework.test import APITestCase

from apps.academics.models import AcademicYear, ClassSection, Department, Semester, Subject
from apps.assignments.models import TeachingAssignment
from apps.attendance.models import AttendanceRecord
from apps.people.models import Student, StudentGuardian, StudentSubjectEnrollment, TeacherProfile

from .models import GuardianSmsConsent, SmsNotification
from .providers import SmsProviderError, TwilioSmsProvider
from .services import (
    queue_attendance_notification,
    queue_absence_notification,
    queue_attendance_shortage_notifications,
    retry_due_sms_notifications,
    send_sms_notification,
)

User = get_user_model()


def consent(student):
    for phone in student.get_guardian_phones():
        GuardianSmsConsent.objects.create(student=student, phone=phone, evidence_reference="fixture")


class TwilioProviderTests(TestCase):
    @override_settings(
        TWILIO_ACCOUNT_SID="AC123",
        TWILIO_AUTH_TOKEN="test-token",
        TWILIO_FROM_NUMBER="+15550001111",
        SMS_REQUEST_TIMEOUT=3,
    )
    @patch("apps.notifications.providers.urlopen")
    def test_twilio_provider_sends_form_and_requires_provider_message_id(
        self, mock_urlopen
    ):
        response = MagicMock(status=201)
        response.read.return_value = json.dumps(
            {"sid": "SM123", "status": "queued"}
        ).encode()
        response.__enter__.return_value = response
        mock_urlopen.return_value = response

        message_id, result = TwilioSmsProvider().send(
            "+919876543210", "Student was absent"
        )

        request = mock_urlopen.call_args.args[0]
        form = parse_qs(request.data.decode())
        self.assertEqual(message_id, "SM123")
        self.assertEqual(result["status"], "queued")
        self.assertEqual(form["To"], ["+919876543210"])
        self.assertEqual(form["From"], ["+15550001111"])
        self.assertEqual(form["Body"], ["Student was absent"])
        self.assertEqual(mock_urlopen.call_args.kwargs["timeout"], 3)

    @override_settings(
        TWILIO_ACCOUNT_SID="AC123",
        TWILIO_AUTH_TOKEN="test-token",
        TWILIO_FROM_NUMBER="+15550001111",
    )
    @patch("apps.notifications.providers.urlopen")
    def test_twilio_rejection_is_reported_as_provider_failure(self, mock_urlopen):
        mock_urlopen.side_effect = HTTPError(
            "https://api.twilio.com/messages", 400, "bad request", {},
            BytesIO(b'{"message":"Invalid To number"}'),
        )

        with self.assertRaises(SmsProviderError) as raised:
            TwilioSmsProvider().send("invalid", "body")

        self.assertEqual(raised.exception.response["message"], "Invalid To number")

    @override_settings(
        TWILIO_ACCOUNT_SID="AC123",
        TWILIO_AUTH_TOKEN="test-token",
        TWILIO_FROM_NUMBER="+15550001111",
    )
    @patch("apps.notifications.providers.urlopen")
    def test_twilio_response_without_message_id_is_not_accepted(self, mock_urlopen):
        response = MagicMock(status=201)
        response.read.return_value = b'{"status":"queued"}'
        response.__enter__.return_value = response
        mock_urlopen.return_value = response

        with self.assertRaises(SmsProviderError):
            TwilioSmsProvider().send("+919876543210", "Absent")

    @override_settings(
        TWILIO_ACCOUNT_SID="AC123",
        TWILIO_AUTH_TOKEN="test-token",
        TWILIO_FROM_NUMBER="+15550001111",
    )
    @patch("apps.notifications.providers.urlopen")
    def test_twilio_provider_fetches_live_message_status(self, mock_urlopen):
        response = MagicMock(status=200)
        response.read.return_value = json.dumps(
            {"sid": "SM999", "status": "delivered"}
        ).encode()
        response.__enter__.return_value = response
        mock_urlopen.return_value = response

        payload = TwilioSmsProvider().fetch_status("SM999")

        request = mock_urlopen.call_args.args[0]
        self.assertEqual(request.get_method(), "GET")
        self.assertIn("/Messages/SM999.json", request.full_url)
        self.assertEqual(payload["status"], "delivered")


class SmsNotificationServiceTests(TestCase):
    def setUp(self):
        self.department = Department.objects.create(name="Computer Science", code="CSE")
        self.year = AcademicYear.objects.create(
            name="2026-27", start_date=date(2026, 1, 1), end_date=date(2026, 12, 31)
        )
        today = timezone.localdate()
        self.semester = Semester.objects.create(
            academic_year=self.year,
            number=1,
            name="Semester 1",
            start_date=date(today.year, 1, 1),
            end_date=date(today.year, 12, 31),
        )
        self.class_section = ClassSection.objects.create(
            department=self.department,
            academic_year=self.year,
            semester=self.semester,
            name="BSc Computer Science",
            section="A",
        )
        self.subject = Subject.objects.create(
            department=self.department,
            semester=self.semester,
            code="CS101",
            name="Programming",
        )
        teacher_user = User.objects.create_user(
            email="teacher@example.com", full_name="Teacher", password="test-pass"
        )
        self.teacher = TeacherProfile.objects.create(
            user=teacher_user, department=self.department, employee_id="EMP-1"
        )
        self.assignment = TeachingAssignment.objects.create(
            teacher=self.teacher, class_section=self.class_section, subject=self.subject
        )
        self.student = Student.objects.create(
            student_id="STU-1",
            class_section=self.class_section,
            roll_number="01",
            full_name="Student One",
            guardian_phone="+919876543210",
        )
        StudentSubjectEnrollment.objects.create(
            student=self.student, subject=self.subject
        )
        self.absence = AttendanceRecord.objects.create(
            assignment=self.assignment,
            student=self.student,
            date=timezone.localdate(),
            status=AttendanceRecord.Status.ABSENT,
        )

    @override_settings(
        SMS_ABSENCE_NOTIFICATIONS_ENABLED=True,
        SMS_MAX_ATTEMPTS=3,
    )
    @patch("apps.notifications.services.get_sms_provider")
    def test_absence_notification_is_created_once_and_marked_sent_on_confirmation(
        self, get_provider
    ):
        provider = Mock()
        provider.send.return_value = ("SM-ABSENT", {"sid": "SM-ABSENT", "status": "queued"})
        get_provider.return_value = provider

        with self.captureOnCommitCallbacks(execute=True):
            notification = queue_absence_notification(self.absence)
            duplicate = queue_absence_notification(self.absence)

        notification.refresh_from_db()
        self.assertEqual(notification.status, SmsNotification.Status.SENT)
        self.assertEqual(notification.provider_message_id, "SM-ABSENT")
        self.assertEqual(notification.attempt_count, 1)
        self.assertEqual(duplicate.pk, notification.pk)
        self.assertEqual(SmsNotification.objects.count(), 1)
        provider.send.assert_called_once_with(
            "+919876543210", "AttendAlert: Student One was marked absent for Programming on "
            f"{self.absence.date:%d %b %Y}."
        )

    @override_settings(SMS_ABSENCE_NOTIFICATIONS_ENABLED=True)
    @patch("apps.notifications.services.get_sms_provider")
    def test_invalid_parent_number_is_recorded_without_attempting_delivery(self, get_provider):
        self.student.guardian_phone = "not-a-phone"
        self.student.save(update_fields=("guardian_phone",))

        notification = queue_absence_notification(self.absence)

        self.assertEqual(notification.status, SmsNotification.Status.FAILED)
        self.assertEqual(notification.attempt_count, 0)
        self.assertIsNone(notification.next_retry_at)
        get_provider.assert_not_called()

    @override_settings(SMS_ABSENCE_NOTIFICATIONS_ENABLED=True)
    @patch("apps.notifications.services.get_sms_provider")
    def test_missing_parent_number_is_recorded_without_delivery(self, get_provider):
        self.student.guardian_phone = ""
        self.student.save(update_fields=("guardian_phone",))

        notification = queue_absence_notification(self.absence)

        self.assertEqual(notification.status, SmsNotification.Status.FAILED)
        self.assertEqual(notification.last_error, "No guardian phone is recorded for this student.")
        self.assertEqual(notification.attempt_count, 0)
        get_provider.assert_not_called()

    @override_settings(
        SMS_ATTENDANCE_NOTIFICATIONS_ENABLED=True,
        SMS_MAX_ATTEMPTS=3,
    )
    @patch("apps.notifications.services.get_sms_provider")
    def test_attendance_submission_notifies_each_guardian_once_with_status(
        self, get_provider
    ):
        self.student.additional_guardian_phone = "+15551234567"
        self.student.save(update_fields=("additional_guardian_phone",))
        consent(self.student)
        provider = Mock()
        provider.send.side_effect = [
            ("SM-PARENT-1", {"sid": "SM-PARENT-1"}),
            ("SM-PARENT-2", {"sid": "SM-PARENT-2"}),
        ]
        get_provider.return_value = provider

        with self.captureOnCommitCallbacks(execute=True):
            notifications = queue_attendance_notification(
                self.absence, submission_id=42
            )
            duplicate = queue_attendance_notification(
                self.absence, submission_id=42
            )

        self.assertEqual(len(notifications), 2)
        self.assertEqual(len(duplicate), 2)
        self.assertEqual(
            SmsNotification.objects.filter(
                notification_type=SmsNotification.Type.ATTENDANCE
            ).count(),
            2,
        )
        self.assertEqual(
            set(
                SmsNotification.objects.filter(
                    notification_type=SmsNotification.Type.ATTENDANCE
                ).values_list("status", flat=True)
            ),
            {SmsNotification.Status.SENT},
        )
        self.assertEqual(provider.send.call_count, 2)
        for call in provider.send.call_args_list:
            body = call.args[1]
            self.assertIn("Student One", body)
            self.assertIn("Programming", body)
            self.assertEqual(body, f"Dear Parent, your ward Student One was ABSENT for Programming during period 1 on {self.absence.date:%d %b %Y}. — AttendAlert")
            self.assertIn(self.absence.date.strftime("%d %b %Y"), body)

    @override_settings(
        SMS_ABSENCE_NOTIFICATIONS_ENABLED=True,
        SMS_MAX_ATTEMPTS=2,
        SMS_RETRY_INTERVAL_SECONDS=1,
    )
    @patch("apps.notifications.services.get_sms_provider")
    def test_failed_send_is_not_marked_sent_and_due_retry_can_succeed(self, get_provider):
        notification = SmsNotification.objects.create(
            student=self.student,
            assignment=self.assignment,
            attendance_record=self.absence,
            notification_type=SmsNotification.Type.ABSENCE,
            recipient=self.student.guardian_phone,
            body="Absent",
            idempotency_key="retry-test",
        )
        failed_provider = Mock()
        failed_provider.send.side_effect = SmsProviderError(
            "Provider unavailable", response={"error_code": 20429}
        )
        get_provider.return_value = failed_provider

        first_attempt = send_sms_notification(notification.pk)
        self.assertEqual(first_attempt.status, SmsNotification.Status.FAILED)
        self.assertEqual(first_attempt.attempt_count, 1)
        self.assertEqual(first_attempt.provider_message_id, "")
        self.assertIsNotNone(first_attempt.next_retry_at)

        SmsNotification.objects.filter(pk=notification.pk).update(
            next_retry_at=timezone.now() - timedelta(seconds=1)
        )
        succeeding_provider = Mock()
        succeeding_provider.send.return_value = ("SM-RETRY", {"sid": "SM-RETRY"})
        get_provider.return_value = succeeding_provider

        self.assertEqual(retry_due_sms_notifications(), 1)
        notification.refresh_from_db()
        self.assertEqual(notification.status, SmsNotification.Status.SENT)
        self.assertEqual(notification.attempt_count, 2)
        self.assertEqual(notification.provider_message_id, "SM-RETRY")

    @override_settings(SMS_ABSENCE_NOTIFICATIONS_ENABLED=True)
    @patch("apps.notifications.services.get_sms_provider")
    def test_retry_command_recovers_a_pending_notification(self, get_provider):
        notification = SmsNotification.objects.create(
            student=self.student,
            assignment=self.assignment,
            notification_type=SmsNotification.Type.ABSENCE,
            recipient=self.student.guardian_phone,
            body="Absent",
            idempotency_key="pending-recovery",
        )
        provider = Mock()
        provider.send.return_value = ("SM-PENDING", {"sid": "SM-PENDING"})
        get_provider.return_value = provider

        self.assertEqual(retry_due_sms_notifications(), 1)
        notification.refresh_from_db()
        self.assertEqual(notification.status, SmsNotification.Status.SENT)
        self.assertEqual(notification.attempt_count, 1)

    @override_settings(
        SMS_SHORTAGE_NOTIFICATIONS_ENABLED=True,
        ATTENDANCE_SHORTAGE_THRESHOLD=75,
    )
    @patch("apps.notifications.services.get_sms_provider")
    def test_shortage_notification_is_idempotent_per_assignment_student_semester(
        self, get_provider
    ):
        today = timezone.localdate()
        AttendanceRecord.objects.create(
            assignment=self.assignment,
            student=self.student,
            date=today - timedelta(days=1),
            status=AttendanceRecord.Status.PRESENT,
        )
        provider = Mock()
        provider.send.return_value = ("SM-SHORT", {"sid": "SM-SHORT", "status": "queued"})
        get_provider.return_value = provider

        with self.captureOnCommitCallbacks(execute=True):
            first_count = queue_attendance_shortage_notifications()
            second_count = queue_attendance_shortage_notifications()

        self.assertEqual(first_count, 1)
        self.assertEqual(second_count, 0)
        self.assertEqual(
            SmsNotification.objects.filter(
                notification_type=SmsNotification.Type.SHORTAGE
            ).count(),
            1,
        )
        provider.send.assert_called_once()


    @override_settings(SMS_ATTENDANCE_NOTIFICATIONS_ENABLED=True)
    @patch("apps.notifications.services.get_sms_provider")
    def test_consent_and_uncertain_delivery_block_duplicate_sends(self, provider):
        with self.captureOnCommitCallbacks(execute=True):
            item = queue_attendance_notification(self.absence)[0]
        item.refresh_from_db()
        self.assertEqual(item.provider_status, "blocked")
        provider.assert_not_called()
        consent(self.student)
        provider.return_value.send.side_effect = SmsProviderError("timeout", uncertain=True)
        send_sms_notification(item.pk, ignore_backoff=True)
        item.refresh_from_db()
        self.assertEqual(item.provider_status, "unknown")
        self.assertIsNone(item.next_retry_at)
        send_sms_notification(item.pk, ignore_backoff=True)
        provider.return_value.send.assert_called_once()


class SmsNotificationHistoryApiTests(APITestCase):
    def test_teacher_history_is_limited_and_masks_parent_contact(self):
        department = Department.objects.create(name="Computer Science", code="CSE")
        year = AcademicYear.objects.create(
            name="2026-27", start_date=date(2026, 1, 1), end_date=date(2026, 12, 31)
        )
        semester = Semester.objects.create(
            academic_year=year, number=1, name="Semester 1",
            start_date=date(2026, 1, 1), end_date=date(2026, 12, 31),
        )
        class_section = ClassSection.objects.create(
            department=department, academic_year=year, semester=semester,
            name="BSc Computing", section="A",
        )
        subject = Subject.objects.create(
            department=department, semester=semester, code="CS101", name="Programming"
        )
        teacher_user = User.objects.create_user(
            email="teacher@example.com", full_name="Teacher", password="test-pass"
        )
        teacher = TeacherProfile.objects.create(
            user=teacher_user, department=department, employee_id="EMP-1"
        )
        assignment = TeachingAssignment.objects.create(
            teacher=teacher, class_section=class_section, subject=subject
        )
        student = Student.objects.create(
            student_id="STU-1", class_section=class_section, roll_number="01",
            full_name="Student One", guardian_phone="+919876543210",
        )
        SmsNotification.objects.create(
            student=student, assignment=assignment,
            notification_type=SmsNotification.Type.ABSENCE,
            recipient=student.guardian_phone, body="Private message",
            provider_response={"status": "queued", "to": student.guardian_phone},
            idempotency_key="history-own",
        )
        self.client.force_authenticate(teacher_user)

        response = self.client.get("/api/v1/notifications/sms/")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(len(response.data), 1)
        self.assertEqual(response.data[0]["recipient"], "••••3210")
        self.assertEqual(response.data[0]["provider_response"], {"status": "queued"})
        self.assertNotIn("Private message", str(response.data))

    @override_settings(
        DEBUG=True,
        LOCAL_SINGLE_TEACHER_MODE=True,
        SMS_ATTENDANCE_NOTIFICATIONS_ENABLED=True,
        SMS_MAX_ATTEMPTS=3,
        SMS_RETRY_INTERVAL_SECONDS=300,
    )
    @patch("apps.notifications.services.get_sms_provider")
    def test_present_and_absent_alerts_fan_out_to_all_guardians_with_period_and_logical_idempotency(
        self, get_provider
    ):
        department = Department.objects.create(name="Electronics", code="ECE")
        year = AcademicYear.objects.create(
            name="2026-27", start_date=date(2026, 1, 1), end_date=date(2026, 12, 31)
        )
        semester = Semester.objects.create(
            academic_year=year,
            number=1,
            name="Semester 1",
            start_date=date(2026, 1, 1),
            end_date=date(2026, 12, 31),
        )
        class_section = ClassSection.objects.create(
            department=department,
            academic_year=year,
            semester=semester,
            name="BE Electronics",
            section="A",
        )
        subject = Subject.objects.create(
            department=department,
            semester=semester,
            code="EC101",
            name="Digital Circuits",
        )
        assignment = TeachingAssignment.objects.create(
            class_section=class_section, subject=subject
        )
        student = Student.objects.create(
            student_id="1RV26EC001",
            class_section=class_section,
            roll_number="01",
            full_name="Kavya Rao",
            phone="+919876500001",
            guardian_name="Mother Rao",
            guardian_phone="+919876500011",
            additional_guardian_phone="+919876500012",
        )
        StudentGuardian.objects.bulk_create(
            [
                StudentGuardian(
                    student=student,
                    name="Mother Rao",
                    relationship="Mother",
                    phone="+919876500011",
                    is_primary=True,
                ),
                StudentGuardian(
                    student=student,
                    name="Father Rao",
                    relationship="Father",
                    phone="+919876500012",
                ),
                StudentGuardian(
                    student=student,
                    name="Aunt Rao",
                    relationship="Guardian",
                    phone="+919876500013",
                ),
            ]
        )
        StudentSubjectEnrollment.objects.create(student=student, subject=subject)

        provider = Mock()
        provider.send.side_effect = [
            (f"SM-INIT-{idx}", {"sid": f"SM-INIT-{idx}", "status": "queued"})
            for idx in range(1, 10)
        ]
        get_provider.return_value = provider
        meta = {"REMOTE_ADDR": "127.0.0.1", "HTTP_HOST": "127.0.0.1"}

        consent(student)
        # 1. Mark PRESENT for Period 2 -> 3 SMS sent (one per guardian)
        with self.captureOnCommitCallbacks(execute=True):
            created_present = self.client.post(
                "/api/v1/attendance/records/",
                {
                    "subject": subject.pk,
                    "student": student.pk,
                    "date": "2026-09-15",
                    "period": 2,
                    "status": "present",
                },
                format="json",
                **meta,
            )
        self.assertEqual(created_present.status_code, status.HTTP_201_CREATED)
        self.assertEqual(provider.send.call_count, 3)
        recipients_sent = [call.args[0] for call in provider.send.call_args_list]
        self.assertEqual(
            recipients_sent,
            ["+919876500011", "+919876500012", "+919876500013"],
        )
        first_body = provider.send.call_args_list[0].args[1]
        self.assertIn("Kavya Rao", first_body)
        self.assertIn("PRESENT", first_body)
        self.assertIn("Digital Circuits", first_body)
        self.assertEqual(first_body, "Dear Parent, your ward Kavya Rao was PRESENT for Digital Circuits during period 2 on 15 Sep 2026. — AttendAlert")
        self.assertIn("15 Sep 2026", first_body)

        # 2. Delete and re-create the exact same PRESENT record for Period 2 -> 0 duplicate SMS!
        record_id = created_present.data["id"]
        self.client.delete(f"/api/v1/attendance/records/{record_id}/", **meta)
        with self.captureOnCommitCallbacks(execute=True):
            recreated = self.client.post(
                "/api/v1/attendance/records/",
                {
                    "subject": subject.pk,
                    "student": student.pk,
                    "date": "2026-09-15",
                    "period": 2,
                    "status": "present",
                },
                format="json",
                **meta,
            )
        self.assertEqual(recreated.status_code, status.HTTP_201_CREATED)
        self.assertEqual(provider.send.call_count, 3)
        self.assertEqual(SmsNotification.objects.count(), 3)

        # Corrections retain the original single notification per recipient.
        with self.captureOnCommitCallbacks(execute=True):
            updated_absent = self.client.patch(
                f"/api/v1/attendance/records/{recreated.data['id']}/",
                {"status": "absent"},
                format="json",
                **meta,
            )
        self.assertEqual(updated_absent.status_code, status.HTTP_200_OK)
        self.assertEqual(provider.send.call_count, 3)
        self.assertEqual(updated_absent.data["status"], "absent")

        # 4. LATE status does not trigger attendance SMS
        with self.captureOnCommitCallbacks(execute=True):
            late_resp = self.client.post(
                "/api/v1/attendance/records/",
                {
                    "subject": subject.pk,
                    "student": student.pk,
                    "date": "2026-09-15",
                    "period": 4,
                    "status": "late",
                },
                format="json",
                **meta,
            )
        self.assertEqual(late_resp.status_code, status.HTTP_201_CREATED)
        self.assertEqual(provider.send.call_count, 3)

        # 5. Local single-teacher SMS history returns unmasked recipient, body, subject, and period
        history = self.client.get("/api/v1/notifications/sms/", {"period": 2}, **meta)
        self.assertEqual(history.status_code, status.HTTP_200_OK)
        self.assertEqual(len(history.data), 3)
        self.assertEqual(history.data[0]["subject_name"], "Digital Circuits")
        self.assertEqual(history.data[0]["period"], 2)
        self.assertTrue(history.data[0]["recipient"].startswith("+9198765"))
        self.assertIn("Kavya Rao", history.data[0]["body"])

    @override_settings(
        DEBUG=True,
        LOCAL_SINGLE_TEACHER_MODE=True,
        SMS_ATTENDANCE_NOTIFICATIONS_ENABLED=True,
        SMS_MAX_ATTEMPTS=2,
        SMS_RETRY_INTERVAL_SECONDS=300,
    )
    @patch("apps.notifications.services.get_sms_provider")
    def test_manual_retry_and_delivery_status_refresh_endpoints(self, get_provider):
        department = Department.objects.create(name="Mechanical", code="MECH")
        year = AcademicYear.objects.create(
            name="2026-27", start_date=date(2026, 1, 1), end_date=date(2026, 12, 31)
        )
        semester = Semester.objects.create(
            academic_year=year,
            number=1,
            name="Semester 1",
            start_date=date(2026, 1, 1),
            end_date=date(2026, 12, 31),
        )
        class_section = ClassSection.objects.create(
            department=department,
            academic_year=year,
            semester=semester,
            name="BE Mechanical",
            section="A",
        )
        subject = Subject.objects.create(
            department=department,
            semester=semester,
            code="ME101",
            name="Thermodynamics",
        )
        assignment = TeachingAssignment.objects.create(
            class_section=class_section, subject=subject
        )
        student = Student.objects.create(
            student_id="1RV26ME001",
            class_section=class_section,
            roll_number="01",
            full_name="Rohan Patel",
            guardian_phone="+919876511111",
        )
        StudentSubjectEnrollment.objects.create(student=student, subject=subject)
        meta = {"REMOTE_ADDR": "127.0.0.1", "HTTP_HOST": "127.0.0.1"}

        consent(student)
        # First attempt fails due to Twilio outage
        failing_provider = Mock()
        failing_provider.send.side_effect = SmsProviderError(
            "Could not reach the SMS provider."
        )
        get_provider.return_value = failing_provider

        with self.captureOnCommitCallbacks(execute=True):
            created = self.client.post(
                "/api/v1/attendance/records/",
                {
                    "subject": subject.pk,
                    "student": student.pk,
                    "date": "2026-09-18",
                    "period": 1,
                    "status": "absent",
                },
                format="json",
                **meta,
            )
        self.assertEqual(created.status_code, status.HTTP_201_CREATED)
        notification = SmsNotification.objects.get()
        self.assertEqual(notification.status, SmsNotification.Status.FAILED)
        self.assertEqual(notification.attempt_count, 1)
        self.assertIn("Could not reach", notification.last_error)

        # Manual retry succeeds immediately even though 300s backoff has not elapsed
        working_provider = Mock()
        working_provider.send.return_value = (
            "SM-MANUAL-1",
            {"sid": "SM-MANUAL-1", "status": "queued"},
        )
        working_provider.fetch_status.return_value = {
            "sid": "SM-MANUAL-1",
            "status": "delivered",
        }
        get_provider.return_value = working_provider

        retried = self.client.post(
            f"/api/v1/notifications/sms/{notification.pk}/retry/",
            format="json",
            **meta,
        )
        self.assertEqual(retried.status_code, status.HTTP_200_OK)
        self.assertEqual(retried.data["status"], SmsNotification.Status.SENT)
        self.assertEqual(retried.data["provider_status"], "queued")
        self.assertEqual(retried.data["provider_message_id"], "SM-MANUAL-1")
        self.assertEqual(retried.data["attempt_count"], 2)

        # Retrying an already-sent notification is rejected (no duplicate send)
        duplicate_retry = self.client.post(
            f"/api/v1/notifications/sms/{notification.pk}/retry/",
            format="json",
            **meta,
        )
        self.assertEqual(duplicate_retry.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(working_provider.send.call_count, 1)

        # Refresh delivery status transitions SENT -> DELIVERED
        refreshed = self.client.post(
            f"/api/v1/notifications/sms/{notification.pk}/refresh-status/",
            format="json",
            **meta,
        )
        self.assertEqual(refreshed.status_code, status.HTTP_200_OK)
        self.assertEqual(refreshed.data["status"], SmsNotification.Status.DELIVERED)
        self.assertEqual(refreshed.data["provider_status"], "delivered")
        self.assertIsNotNone(refreshed.data["delivered_at"])

        # Bulk retry-failed endpoint retries another failed notification
        student.additional_guardian_phone = "+919876522222"
        student.save()
        GuardianSmsConsent.objects.create(student=student, phone=student.additional_guardian_phone, evidence_reference="fixture")
        second_failed = SmsNotification.objects.create(
            attendance_record=notification.attendance_record,
            attendance_status=notification.attendance_status,
            student=student,
            assignment=assignment,
            notification_type=SmsNotification.Type.ATTENDANCE,
            recipient="+919876522222",
            body="AttendAlert retry bulk test",
            status=SmsNotification.Status.FAILED,
            attempt_count=1,
            idempotency_key="bulk-retry-test",
        )
        working_provider.send.return_value = (
            "SM-BULK-1",
            {"sid": "SM-BULK-1", "status": "sent"},
        )
        bulk = self.client.post(
            "/api/v1/notifications/sms/retry-failed/",
            format="json",
            **meta,
        )
        self.assertEqual(bulk.status_code, status.HTTP_200_OK)
        self.assertEqual(bulk.data, {"attempted": 1, "sent": 1, "failed": 0})
        second_failed.refresh_from_db()
        self.assertEqual(second_failed.status, SmsNotification.Status.SENT)
