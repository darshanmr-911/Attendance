from datetime import date
from unittest.mock import Mock, patch

from django.contrib.auth import get_user_model
from django.test import override_settings
from rest_framework import status
from rest_framework.test import APITestCase

from apps.academics.models import AcademicYear, ClassSection, Department, Semester, Subject
from apps.assignments.models import TeachingAssignment
from apps.attendance.models import AttendanceAuditEvent, AttendanceRecord
from apps.people.models import Student, StudentSubjectEnrollment, TeacherProfile

User = get_user_model()


class AttendanceRecordApiTests(APITestCase):
    def setUp(self):
        self.department = Department.objects.create(name="Computer Science", code="CSE")
        self.hod = User.objects.create_user(
            email="hod@example.com", full_name="HOD", password="Test-Password-123!",
            role=User.Role.HOD, department=self.department,
        )
        self.teacher_user = User.objects.create_user(
            email="teacher@example.com", full_name="Teacher", password="Test-Password-123!"
        )
        self.other_teacher_user = User.objects.create_user(
            email="other@example.com", full_name="Other Teacher", password="Test-Password-123!"
        )
        self.year = AcademicYear.objects.create(
            name="2026-27", start_date=date(2026, 6, 1), end_date=date(2027, 5, 31)
        )
        self.semester = Semester.objects.create(
            academic_year=self.year, number=1, name="Semester 1",
            start_date=date(2026, 6, 1), end_date=date(2026, 11, 30)
        )
        self.class_section = ClassSection.objects.create(
            department=self.department, academic_year=self.year, semester=self.semester,
            name="BSc Computer Science", section="A"
        )
        self.subject = Subject.objects.create(
            department=self.department, semester=self.semester, code="CS101", name="Programming"
        )
        self.teacher = TeacherProfile.objects.create(
            user=self.teacher_user, department=self.department, employee_id="EMP-1001"
        )
        self.other_teacher = TeacherProfile.objects.create(
            user=self.other_teacher_user, department=self.department, employee_id="EMP-1002"
        )
        self.assignment = TeachingAssignment.objects.create(
            teacher=self.teacher, class_section=self.class_section, subject=self.subject
        )
        self.student = Student.objects.create(
            student_id="STU-1001", class_section=self.class_section,
            roll_number="01", full_name="Student One"
        )
        StudentSubjectEnrollment.objects.create(student=self.student, subject=self.subject)
        self.url = "/api/v1/attendance/records/"
        self.payload = {
            "assignment": self.assignment.pk,
            "student": self.student.pk,
            "date": "2026-09-15",
            "status": "present",
        }

    def test_assigned_teacher_can_mark_and_edit_attendance(self):
        self.client.force_authenticate(self.teacher_user)
        create_response = self.client.post(self.url, self.payload, format="json")
        update_response = self.client.patch(
            f"{self.url}{create_response.data['id']}/", {"status": "late"}, format="json"
        )

        self.assertEqual(create_response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(update_response.status_code, status.HTTP_200_OK)
        self.assertEqual(update_response.data["status"], AttendanceRecord.Status.LATE)
        events = AttendanceAuditEvent.objects.order_by("created_at", "pk")
        self.assertEqual(events.count(), 2)
        self.assertEqual(events[0].action, AttendanceAuditEvent.Action.CREATED)
        self.assertEqual(events[0].actor, self.teacher_user)
        self.assertEqual(events[0].new_values["status"], "present")
        self.assertEqual(events[1].action, AttendanceAuditEvent.Action.UPDATED)
        self.assertEqual(events[1].old_values["status"], "present")
        self.assertEqual(events[1].new_values["status"], "late")

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_loopback_teacher_can_submit_attendance_without_an_account(self):
        self.assignment.teacher = None
        self.assignment.save(update_fields=["teacher"])
        response = self.client.post(
            "/api/v1/attendance/records/batch/",
            {
                "assignment": self.assignment.pk,
                "date": "2026-09-15",
                "records": [
                    {"student": self.student.pk, "status": "present"},
                ],
            },
            format="json",
            REMOTE_ADDR="127.0.0.1",
            HTTP_HOST="127.0.0.1",
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        event = AttendanceAuditEvent.objects.get()
        self.assertIsNone(event.actor_id)
        self.assertEqual(event.new_values["status"], "present")

    def test_audit_history_is_scoped_to_teacher_actions_and_visible_to_hod(self):
        self.client.force_authenticate(self.teacher_user)
        created = self.client.post(self.url, self.payload, format="json")
        self.client.patch(
            f"{self.url}{created.data['id']}/", {"status": "late"}, format="json"
        )
        audit_url = "/api/v1/attendance/audit/"

        teacher_history = self.client.get(audit_url)
        self.client.force_authenticate(self.other_teacher_user)
        other_teacher_history = self.client.get(audit_url)
        self.client.force_authenticate(self.hod)
        hod_history = self.client.get(audit_url)

        self.assertEqual(teacher_history.status_code, status.HTTP_200_OK)
        self.assertEqual(len(teacher_history.data["results"]), 2)
        self.assertEqual(other_teacher_history.data["results"], [])
        self.assertEqual(len(hod_history.data["results"]), 2)

    def test_deleting_attendance_retains_the_audit_snapshot(self):
        self.client.force_authenticate(self.hod)
        created = self.client.post(self.url, self.payload, format="json")
        response = self.client.delete(f"{self.url}{created.data['id']}/")

        self.assertEqual(response.status_code, status.HTTP_204_NO_CONTENT)
        event = AttendanceAuditEvent.objects.get(action=AttendanceAuditEvent.Action.DELETED)
        self.assertIsNone(event.attendance_record)
        self.assertEqual(event.old_values["status"], "present")
        self.assertEqual(event.old_values["student_id"], self.student.student_id)

    def test_teacher_cannot_mark_attendance_for_another_teachers_assignment(self):
        other_subject = Subject.objects.create(
            department=self.department, semester=self.semester, code="CS102", name="Data Structures"
        )
        other_assignment = TeachingAssignment.objects.create(
            teacher=self.other_teacher, class_section=self.class_section, subject=other_subject
        )
        existing_record = AttendanceRecord.objects.create(
            assignment=other_assignment, student=self.student,
            date=date(2026, 9, 15), status="absent"
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.post(
            self.url, {**self.payload, "assignment": other_assignment.pk}, format="json"
        )

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)
        self.assertEqual(AttendanceRecord.objects.count(), 1)
        self.assertEqual(AttendanceRecord.objects.get().pk, existing_record.pk)

    def test_teacher_list_is_scoped_to_own_assignments(self):
        record = AttendanceRecord.objects.create(
            assignment=self.assignment, student=self.student, date=date(2026, 9, 15), status="present"
        )
        other_subject = Subject.objects.create(
            department=self.department, semester=self.semester, code="CS102", name="Data Structures"
        )
        other_assignment = TeachingAssignment.objects.create(
            teacher=self.other_teacher, class_section=self.class_section, subject=other_subject
        )
        other_student = Student.objects.create(
            student_id="STU-1002", class_section=self.class_section, roll_number="02", full_name="Student Two"
        )
        AttendanceRecord.objects.create(
            assignment=other_assignment, student=other_student,
            date=date(2026, 9, 15), status="absent"
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get(self.url)

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual([item["id"] for item in response.data], [record.pk])

    def test_duplicate_student_assignment_day_is_rejected(self):
        AttendanceRecord.objects.create(
            assignment=self.assignment, student=self.student, date=date(2026, 9, 15), status="present"
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.post(self.url, self.payload, format="json")

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(AttendanceRecord.objects.count(), 1)

    def test_student_from_different_class_is_rejected(self):
        other_class = ClassSection.objects.create(
            department=self.department, academic_year=self.year, semester=self.semester,
            name="BSc Computer Science", section="B"
        )
        other_student = Student.objects.create(
            student_id="STU-1002", class_section=other_class, roll_number="01", full_name="Other Student"
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.post(
            self.url, {**self.payload, "student": other_student.pk}, format="json"
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_student_without_active_subject_enrollment_cannot_receive_attendance(self):
        un_enrolled = Student.objects.create(
            student_id="STU-ENROLL-1", class_section=self.class_section,
            roll_number="02", full_name="Unenrolled Student"
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.post(
            self.url, {**self.payload, "student": un_enrolled.pk}, format="json"
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(AttendanceRecord.objects.count(), 0)

    def test_student_roster_can_be_filtered_to_subject_enrollments(self):
        un_enrolled = Student.objects.create(
            student_id="STU-ENROLL-2", class_section=self.class_section,
            roll_number="02", full_name="Unenrolled Student"
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get(
            f"/api/v1/people/students/?class_section={self.class_section.pk}&subject={self.subject.pk}"
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual([item["id"] for item in response.data], [self.student.pk])
        self.assertNotIn(un_enrolled.pk, [item["id"] for item in response.data])

    def test_attendance_outside_semester_is_rejected(self):
        self.client.force_authenticate(self.teacher_user)

        response = self.client.post(self.url, {**self.payload, "date": "2026-12-01"}, format="json")

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    @override_settings(SMS_ATTENDANCE_NOTIFICATIONS_ENABLED=True)
    @patch("apps.notifications.services.get_sms_provider")
    def test_batch_submission_sends_one_sms_per_guardian_without_duplicates(
        self, get_provider
    ):
        from apps.notifications.models import GuardianSmsConsent, SmsNotification

        self.student.guardian_phone = "+919876543210"
        self.student.additional_guardian_phone = "+919123456789"
        self.student.save(update_fields=("guardian_phone", "additional_guardian_phone"))
        for phone in self.student.get_guardian_phones():
            GuardianSmsConsent.objects.create(student=self.student, phone=phone, evidence_reference="fixture")
        provider = Mock()
        provider.send.side_effect = [
            ("SM-1", {"sid": "SM-1"}),
            ("SM-2", {"sid": "SM-2"}),
        ]
        get_provider.return_value = provider
        self.client.force_authenticate(self.teacher_user)
        batch_url = "/api/v1/attendance/records/batch/"
        payload = {
            "assignment": self.assignment.pk,
            "date": self.payload["date"],
            "records": [{"student": self.student.pk, "status": "absent"}],
        }

        with self.captureOnCommitCallbacks(execute=True):
            submitted = self.client.post(batch_url, payload, format="json")
            duplicate = self.client.post(batch_url, payload, format="json")

        self.assertEqual(submitted.status_code, status.HTTP_201_CREATED)
        self.assertEqual(duplicate.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(
            SmsNotification.objects.filter(
                notification_type=SmsNotification.Type.ATTENDANCE
            ).count(),
            2,
        )
        self.assertEqual(provider.send.call_count, 2)

    def test_hod_can_review_attendance_records(self):
        record = AttendanceRecord.objects.create(
            assignment=self.assignment, student=self.student, date=date(2026, 9, 15), status="present"
        )
        self.client.force_authenticate(self.hod)

        response = self.client.get(self.url)

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data[0]["id"], record.pk)

    def test_hod_cannot_read_or_write_attendance_in_another_department(self):
        other_department = Department.objects.create(name="Mathematics", code="MATH")
        foreign_class = ClassSection.objects.create(
            department=other_department, academic_year=self.year,
            semester=self.semester, name="BSc Mathematics", section="A",
        )
        foreign_subject = Subject.objects.create(
            department=other_department, semester=self.semester,
            code="MATH101", name="Algebra",
        )
        foreign_teacher_user = User.objects.create_user(
            email="math-teacher@example.com", full_name="Math Teacher",
            password="Test-Password-123!",
        )
        foreign_teacher = TeacherProfile.objects.create(
            user=foreign_teacher_user, department=other_department,
            employee_id="MATH-EMP-1",
        )
        foreign_assignment = TeachingAssignment.objects.create(
            teacher=foreign_teacher, class_section=foreign_class, subject=foreign_subject
        )
        foreign_student = Student.objects.create(
            student_id="MATH-STU-1", class_section=foreign_class,
            roll_number="01", full_name="Private Student",
        )
        foreign_record = AttendanceRecord.objects.create(
            assignment=foreign_assignment, student=foreign_student,
            date=date(2026, 9, 15), status="present",
        )
        self.client.force_authenticate(self.hod)

        listing = self.client.get(self.url)
        detail = self.client.get(f"{self.url}{foreign_record.pk}/")
        update = self.client.patch(
            f"{self.url}{foreign_record.pk}/", {"status": "late"}, format="json"
        )
        create = self.client.post(
            self.url,
            {
                "assignment": foreign_assignment.pk,
                "student": foreign_student.pk,
                "date": "2026-09-16",
                "status": "absent",
            },
            format="json",
        )

        self.assertEqual(listing.data, [])
        self.assertEqual(detail.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(update.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(create.status_code, status.HTTP_403_FORBIDDEN)

    def test_shortage_analytics_counts_present_and_late_but_excludes_excused(self):
        for attendance_date, attendance_status in (
            (date(2026, 9, 15), "present"),
            (date(2026, 9, 16), "late"),
            (date(2026, 9, 17), "absent"),
            (date(2026, 9, 18), "excused"),
        ):
            AttendanceRecord.objects.create(
                assignment=self.assignment,
                student=self.student,
                date=attendance_date,
                status=attendance_status,
            )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get("/api/v1/attendance/analytics/shortages/")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["shortages"][0]["eligible_sessions"], 3)
        self.assertEqual(response.data["shortages"][0]["attended_sessions"], 2)
        self.assertEqual(response.data["shortages"][0]["attendance_percentage"], "66.67")

    def test_shortage_threshold_can_be_configured_per_request_and_filters_dates(self):
        AttendanceRecord.objects.create(
            assignment=self.assignment, student=self.student,
            date=date(2026, 9, 15), status="present"
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get(
            "/api/v1/attendance/analytics/shortages/?threshold=50&date_from=2026-09-15&date_to=2026-09-15"
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["shortages"], [])

    def test_shortage_comparison_uses_unrounded_percentage(self):
        for attendance_date, attendance_status in (
            (date(2026, 9, 15), "present"),
            (date(2026, 9, 16), "present"),
            (date(2026, 9, 17), "absent"),
        ):
            AttendanceRecord.objects.create(
                assignment=self.assignment, student=self.student,
                date=attendance_date, status=attendance_status
            )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get(
            "/api/v1/attendance/analytics/shortages/?threshold=66.67"
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(len(response.data["shortages"]), 1)

    def test_shortage_analytics_rejects_invalid_threshold_and_date_range(self):
        self.client.force_authenticate(self.teacher_user)

        invalid_threshold = self.client.get(
            "/api/v1/attendance/analytics/shortages/?threshold=101"
        )
        invalid_dates = self.client.get(
            "/api/v1/attendance/analytics/shortages/?date_from=2026-09-20&date_to=2026-09-10"
        )

        self.assertEqual(invalid_threshold.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(invalid_dates.status_code, status.HTTP_400_BAD_REQUEST)

    def test_teacher_can_mark_a_whole_assigned_class_in_one_batch(self):
        second_student = Student.objects.create(
            student_id="STU-1002", class_section=self.class_section,
            roll_number="02", full_name="Student Two"
        )
        StudentSubjectEnrollment.objects.create(student=second_student, subject=self.subject)
        self.client.force_authenticate(self.teacher_user)

        response = self.client.post(
            "/api/v1/attendance/records/batch/",
            {
                "assignment": self.assignment.pk,
                "date": "2026-09-15",
                "records": [
                    {"student": self.student.pk, "status": "present"},
                    {"student": second_student.pk, "status": "absent", "note": "Sick"},
                ],
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(len(response.data), 2)
        self.assertEqual(AttendanceRecord.objects.count(), 2)
        self.assertEqual(
            AttendanceAuditEvent.objects.filter(action=AttendanceAuditEvent.Action.CREATED).count(),
            2,
        )

    def test_batch_rejects_duplicate_students_without_partial_writes(self):
        item = {"student": self.student.pk, "status": "present"}
        self.client.force_authenticate(self.teacher_user)

        response = self.client.post(
            "/api/v1/attendance/records/batch/",
            {"assignment": self.assignment.pk, "date": "2026-09-15", "records": [item, item]},
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(AttendanceRecord.objects.count(), 0)

    def test_batch_rejects_a_student_outside_class_without_partial_writes(self):
        other_class = ClassSection.objects.create(
            department=self.department, academic_year=self.year, semester=self.semester,
            name="BSc Computer Science", section="B"
        )
        other_student = Student.objects.create(
            student_id="STU-1002", class_section=other_class,
            roll_number="01", full_name="Other Student"
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.post(
            "/api/v1/attendance/records/batch/",
            {
                "assignment": self.assignment.pk,
                "date": "2026-09-15",
                "records": [
                    {"student": self.student.pk, "status": "present"},
                    {"student": other_student.pk, "status": "absent"},
                ],
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(AttendanceRecord.objects.count(), 0)

    def test_batch_rejects_student_without_active_subject_enrollment(self):
        un_enrolled = Student.objects.create(
            student_id="STU-ENROLL-3", class_section=self.class_section,
            roll_number="02", full_name="Unenrolled Student"
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.post(
            "/api/v1/attendance/records/batch/",
            {
                "assignment": self.assignment.pk,
                "date": "2026-09-15",
                "records": [{"student": un_enrolled.pk, "status": "present"}],
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(AttendanceRecord.objects.count(), 0)

    def test_teacher_cannot_batch_mark_another_teachers_assignment(self):
        other_subject = Subject.objects.create(
            department=self.department, semester=self.semester, code="CS102", name="Data Structures"
        )
        other_assignment = TeachingAssignment.objects.create(
            teacher=self.other_teacher, class_section=self.class_section, subject=other_subject
        )
        existing_record = AttendanceRecord.objects.create(
            assignment=other_assignment,
            student=self.student,
            date=date(2026, 9, 15),
            status="absent",
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.post(
            "/api/v1/attendance/records/batch/",
            {
                "assignment": other_assignment.pk,
                "date": "2026-09-15",
                "records": [{"student": self.student.pk, "status": "present"}],
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)
        self.assertEqual(AttendanceRecord.objects.count(), 1)
        self.assertEqual(AttendanceRecord.objects.get().pk, existing_record.pk)

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_multi_period_attendance_allows_different_periods_and_blocks_same_period_duplicates(
        self,
    ):
        meta = {"REMOTE_ADDR": "127.0.0.1", "HTTP_HOST": "127.0.0.1"}

        period_1 = self.client.post(
            "/api/v1/attendance/records/batch/",
            {
                "subject": self.subject.pk,
                "date": "2026-09-15",
                "period": 1,
                "records": [{"student": self.student.pk, "status": "present"}],
            },
            format="json",
            **meta,
        )
        period_2 = self.client.post(
            "/api/v1/attendance/records/batch/",
            {
                "subject": self.subject.pk,
                "date": "2026-09-15",
                "period": 2,
                "records": [{"student": self.student.pk, "status": "absent"}],
            },
            format="json",
            **meta,
        )
        duplicate_period_2 = self.client.post(
            "/api/v1/attendance/records/batch/",
            {
                "assignment": self.assignment.pk,
                "date": "2026-09-15",
                "period": 2,
                "records": [{"student": self.student.pk, "status": "present"}],
            },
            format="json",
            **meta,
        )
        invalid_period = self.client.post(
            self.url,
            {
                "subject": self.subject.pk,
                "student": self.student.pk,
                "date": "2026-09-15",
                "period": 13,
                "status": "present",
            },
            format="json",
            **meta,
        )

        self.assertEqual(period_1.status_code, status.HTTP_201_CREATED)
        self.assertEqual(period_1.data[0]["period"], 1)
        self.assertEqual(period_1.data[0]["subject_id"], self.subject.pk)
        self.assertEqual(period_2.status_code, status.HTTP_201_CREATED)
        self.assertEqual(period_2.data[0]["period"], 2)
        self.assertEqual(duplicate_period_2.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(invalid_period.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(AttendanceRecord.objects.count(), 2)

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_attendance_records_and_audit_support_subject_student_period_and_date_filters(
        self,
    ):
        meta = {"REMOTE_ADDR": "127.0.0.1", "HTTP_HOST": "127.0.0.1"}
        second_student = Student.objects.create(
            student_id="STU-1002",
            class_section=self.class_section,
            roll_number="02",
            full_name="Student Two",
        )
        StudentSubjectEnrollment.objects.create(
            student=second_student, subject=self.subject
        )

        first = self.client.post(
            self.url,
            {
                "subject": self.subject.pk,
                "student": self.student.pk,
                "date": "2026-09-15",
                "period": 1,
                "status": "present",
            },
            format="json",
            **meta,
        )
        second = self.client.post(
            self.url,
            {
                "subject": self.subject.pk,
                "student": second_student.pk,
                "date": "2026-09-16",
                "period": 3,
                "status": "absent",
            },
            format="json",
            **meta,
        )
        self.assertEqual(first.status_code, status.HTTP_201_CREATED)
        self.assertEqual(second.status_code, status.HTTP_201_CREATED)

        by_period = self.client.get(self.url, {"period": 3}, **meta)
        by_range = self.client.get(
            self.url,
            {
                "subject": self.subject.pk,
                "date_from": "2026-09-15",
                "date_to": "2026-09-15",
            },
            **meta,
        )
        invalid_range = self.client.get(
            self.url,
            {"date_from": "2026-09-20", "date_to": "2026-09-10"},
            **meta,
        )

        self.assertEqual([r["id"] for r in by_period.data], [second.data["id"]])
        self.assertEqual([r["id"] for r in by_range.data], [first.data["id"]])
        self.assertEqual(invalid_range.status_code, status.HTTP_400_BAD_REQUEST)

        # Delete second record and verify audit filters still match its snapshot
        self.client.delete(f"{self.url}{second.data['id']}/", **meta)
        audit_by_period = self.client.get(
            "/api/v1/attendance/audit/",
            {"student": second_student.pk, "period": 3, "action": "deleted"},
            **meta,
        )
        audit_by_date = self.client.get(
            "/api/v1/attendance/audit/",
            {
                "subject": self.subject.pk,
                "date_from": "2026-09-16",
                "date_to": "2026-09-16",
            },
            **meta,
        )

        self.assertEqual(audit_by_period.status_code, status.HTTP_200_OK)
        self.assertEqual(audit_by_period.data["count"], 1)
        self.assertEqual(audit_by_period.data["results"][0]["old_values"]["period"], 3)
        self.assertEqual(audit_by_date.data["count"], 2)
