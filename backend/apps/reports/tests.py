from datetime import date

from django.contrib.auth import get_user_model
from rest_framework import status
from rest_framework.test import APITestCase

from apps.academics.models import AcademicYear, ClassSection, Department, Semester, Subject
from apps.assignments.models import TeachingAssignment
from apps.attendance.models import AttendanceRecord
from apps.people.models import Student, TeacherProfile

User = get_user_model()


class AttendanceReportApiTests(APITestCase):
    def setUp(self):
        self.hod = User.objects.create_user(
            email="hod@example.com", full_name="HOD", password="Test-Password-123!", role=User.Role.HOD
        )
        self.teacher_user = User.objects.create_user(
            email="teacher@example.com", full_name="Teacher", password="Test-Password-123!"
        )
        self.other_user = User.objects.create_user(
            email="other@example.com", full_name="Other Teacher", password="Test-Password-123!"
        )
        self.department = Department.objects.create(name="Computer Science", code="CSE")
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
            department=self.department, semester=self.semester,
            code="CS101", name="Programming"
        )
        self.other_subject = Subject.objects.create(
            department=self.department, semester=self.semester,
            code="CS102", name="Data Structures"
        )
        self.teacher = TeacherProfile.objects.create(
            user=self.teacher_user, department=self.department, employee_id="EMP-1001"
        )
        self.other_teacher = TeacherProfile.objects.create(
            user=self.other_user, department=self.department, employee_id="EMP-1002"
        )
        self.assignment = TeachingAssignment.objects.create(
            teacher=self.teacher, class_section=self.class_section, subject=self.subject
        )
        self.other_assignment = TeachingAssignment.objects.create(
            teacher=self.other_teacher, class_section=self.class_section, subject=self.other_subject
        )
        self.student = Student.objects.create(
            student_id="STU-1001", class_section=self.class_section,
            roll_number="01", full_name="Student One", guardian_phone="+91 9000000000"
        )
        self.own_record = AttendanceRecord.objects.create(
            assignment=self.assignment, student=self.student,
            date=date(2026, 9, 15), status="present", note="=1+1"
        )
        self.other_record = AttendanceRecord.objects.create(
            assignment=self.other_assignment, student=self.student,
            date=date(2026, 9, 16), status="absent"
        )
        self.url = "/api/v1/reports/attendance/"

    def test_teacher_report_is_limited_to_own_active_assignments(self):
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get(self.url)

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["count"], 1)
        self.assertEqual(response.data["results"][0]["student_id"], self.student.student_id)
        self.assertEqual(response.data["summary"]["present"], 1)

    def test_hod_report_can_review_all_assignments(self):
        self.client.force_authenticate(self.hod)

        response = self.client.get(self.url)

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["count"], 2)
        self.assertEqual(response.data["summary"]["absent"], 1)

    def test_filters_support_assignment_status_and_date_range(self):
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get(
            f"{self.url}?assignment={self.assignment.pk}&status=present&date_from=2026-09-15&date_to=2026-09-15"
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["count"], 1)
        self.assertEqual(response.data["results"][0]["date"], "2026-09-15")

    def test_csv_export_contains_report_fields_without_guardian_contact(self):
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get(f"{self.url}?export=csv")
        content = b"".join(response.streaming_content).decode()

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response["Content-Type"], "text/csv; charset=utf-8")
        self.assertIn('filename="attendalert-attendance.csv"', response["Content-Disposition"])
        self.assertIn("student_name", content.splitlines()[0])
        self.assertIn("Student One", content)
        self.assertIn("'=1+1", content)
        self.assertNotIn("guardian_phone", content)
        self.assertNotIn("+91 9000000000", content)

    def test_invalid_report_filters_return_validation_errors(self):
        self.client.force_authenticate(self.teacher_user)

        invalid_date = self.client.get(f"{self.url}?date_from=not-a-date")
        invalid_status = self.client.get(f"{self.url}?status=unknown")
        invalid_export = self.client.get(f"{self.url}?export=xml")

        self.assertEqual(invalid_date.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(invalid_status.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(invalid_export.status_code, status.HTTP_400_BAD_REQUEST)
