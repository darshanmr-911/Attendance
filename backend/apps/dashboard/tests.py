from datetime import date

from django.contrib.auth import get_user_model
from django.utils import timezone
from rest_framework import status
from rest_framework.test import APITestCase

from apps.academics.models import AcademicYear, ClassSection, Department, Semester, Subject
from apps.assignments.models import TeachingAssignment
from apps.attendance.models import AttendanceRecord
from apps.people.models import Student, StudentSubjectEnrollment, TeacherProfile

User = get_user_model()


class DashboardSummaryApiTests(APITestCase):
    def setUp(self):
        self.today = timezone.localdate()
        self.department = Department.objects.create(name="Computer Science", code="CSE")
        self.hod = User.objects.create_user(
            email="hod-dashboard@example.com", full_name="HOD", password="Test-Password-123!",
            role=User.Role.HOD, department=self.department,
        )
        self.teacher_user = User.objects.create_user(
            email="teacher-dashboard@example.com", full_name="Teacher", password="Test-Password-123!"
        )
        self.other_teacher_user = User.objects.create_user(
            email="other-dashboard@example.com", full_name="Other Teacher", password="Test-Password-123!"
        )
        year_start = date(self.today.year, 1, 1)
        year_end = date(self.today.year, 12, 31)
        self.year = AcademicYear.objects.create(name="Dashboard Year", start_date=year_start, end_date=year_end)
        self.semester = Semester.objects.create(
            academic_year=self.year, number=1, name="Semester 1",
            start_date=year_start, end_date=year_end,
        )
        self.class_section = ClassSection.objects.create(
            department=self.department, academic_year=self.year, semester=self.semester,
            name="BSc Computer Science", section="A",
        )
        self.subject = Subject.objects.create(
            department=self.department, semester=self.semester, code="CS101", name="Programming"
        )
        self.other_subject = Subject.objects.create(
            department=self.department, semester=self.semester, code="CS102", name="Databases"
        )
        teacher = TeacherProfile.objects.create(
            user=self.teacher_user, department=self.department, employee_id="DASH-1"
        )
        other_teacher = TeacherProfile.objects.create(
            user=self.other_teacher_user, department=self.department, employee_id="DASH-2"
        )
        self.assignment = TeachingAssignment.objects.create(
            teacher=teacher, class_section=self.class_section, subject=self.subject
        )
        self.other_assignment = TeachingAssignment.objects.create(
            teacher=other_teacher, class_section=self.class_section, subject=self.other_subject
        )
        self.student = Student.objects.create(
            student_id="DASH-STU-1", class_section=self.class_section, roll_number="01", full_name="Private Student"
        )
        self.other_student = Student.objects.create(
            student_id="DASH-STU-2", class_section=self.class_section, roll_number="02", full_name="Other Student"
        )
        StudentSubjectEnrollment.objects.create(student=self.student, subject=self.subject)
        StudentSubjectEnrollment.objects.create(student=self.other_student, subject=self.other_subject)
        AttendanceRecord.objects.create(
            assignment=self.assignment, student=self.student, date=self.today,
            status=AttendanceRecord.Status.PRESENT,
        )
        AttendanceRecord.objects.create(
            assignment=self.other_assignment, student=self.other_student, date=self.today,
            status=AttendanceRecord.Status.ABSENT,
        )

    def test_teacher_summary_is_scoped_and_contains_only_aggregates(self):
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get("/api/v1/dashboard/summary/")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["counts"]["students"], 1)
        self.assertEqual(response.data["today"]["present"], 1)
        self.assertEqual(response.data["today"]["absent"], 0)
        self.assertEqual(response.data["today"]["attendance_percentage"], "100.00")
        self.assertEqual(response.data["recent_activity"][0]["date"], self.today.isoformat())
        self.assertNotIn("Private Student", str(response.data))
        self.assertNotIn("student_id", response.data)

    def test_monthly_activity_returns_12_ordered_months_and_teacher_scoped_totals(self):
        previous_month_index = self.today.year * 12 + self.today.month - 2
        previous_month = date(
            previous_month_index // 12,
            previous_month_index % 12 + 1,
            1,
        )
        AttendanceRecord.objects.create(
            assignment=self.assignment,
            student=self.student,
            date=previous_month,
            status=AttendanceRecord.Status.LATE,
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get("/api/v1/dashboard/summary/")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        months = response.data["monthly_activity"]
        self.assertEqual(len(months), 12)
        self.assertEqual(
            months[-1]["month"], f"{self.today.year:04d}-{self.today.month:02d}"
        )
        self.assertEqual(months[-1]["present"], 1)
        self.assertEqual(months[-1]["absent"], 0)
        self.assertEqual(months[-1]["attendance_percentage"], "100.00")
        self.assertEqual(
            months[-2]["month"],
            f"{previous_month.year:04d}-{previous_month.month:02d}",
        )
        self.assertEqual(months[-2]["late"], 1)
        self.assertEqual(months[-2]["attendance_percentage"], "100.00")
        self.assertIsNone(months[0]["attendance_percentage"])

    def test_hod_summary_covers_only_its_department_records(self):
        other_department = Department.objects.create(name="Mathematics", code="MATH")
        foreign_class = ClassSection.objects.create(
            department=other_department, academic_year=self.year,
            semester=self.semester, name="BSc Mathematics", section="A",
        )
        Subject.objects.create(
            department=other_department, semester=self.semester,
            code="MATH101", name="Algebra",
        )
        foreign_user = User.objects.create_user(
            email="math-dashboard@example.com", full_name="Math Teacher",
            password="Test-Password-123!",
        )
        TeacherProfile.objects.create(
            user=foreign_user, department=other_department, employee_id="MATH-DASH-1"
        )
        Student.objects.create(
            student_id="MATH-DASH-STU-1", class_section=foreign_class,
            roll_number="01", full_name="Foreign Student",
        )
        self.client.force_authenticate(self.hod)

        response = self.client.get("/api/v1/dashboard/summary/")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["counts"]["students"], 2)
        self.assertEqual(response.data["counts"]["teachers"], 2)
        self.assertEqual(response.data["today"]["present"], 1)
        self.assertEqual(response.data["today"]["absent"], 1)
        self.assertEqual(response.data["today"]["attendance_percentage"], "50.00")
