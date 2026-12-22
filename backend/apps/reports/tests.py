from datetime import date
from io import BytesIO
from xml.etree import ElementTree
from zipfile import ZipFile

from django.contrib.auth import get_user_model
from django.test import SimpleTestCase
from rest_framework import status
from rest_framework.test import APITestCase

from apps.academics.models import AcademicYear, ClassSection, Department, Semester, Subject
from apps.assignments.models import TeachingAssignment
from apps.attendance.models import AttendanceRecord
from apps.people.models import Student, TeacherProfile
from .exporters import pdf_bytes

User = get_user_model()


def _export_content(response, export):
    if export == "csv":
        return b"".join(response.streaming_content)
    if export == "xlsx":
        with ZipFile(BytesIO(response.content)) as workbook:
            return workbook.read("xl/worksheets/sheet1.xml")
    return response.content


class AttendanceReportApiTests(APITestCase):
    def setUp(self):
        self.department = Department.objects.create(name="Computer Science", code="CSE")
        self.hod = User.objects.create_user(
            email="hod@example.com", full_name="HOD", password="Test-Password-123!",
            role=User.Role.HOD, department=self.department,
        )
        self.teacher_user = User.objects.create_user(
            email="teacher@example.com", full_name="Teacher", password="Test-Password-123!"
        )
        self.other_user = User.objects.create_user(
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

    def test_summary_report_supports_grouping_and_respects_teacher_scope(self):
        self.client.force_authenticate(self.teacher_user)

        for group_by, expected_key in (
            ("day", "day"),
            ("month", "month"),
            ("student", "student_id"),
            ("subject", "subject_code"),
            ("class", "class_name"),
            ("department", "department_code"),
        ):
            with self.subTest(group_by=group_by):
                response = self.client.get(
                    "/api/v1/reports/attendance/summary/", {"group_by": group_by}
                )
                self.assertEqual(response.status_code, status.HTTP_200_OK)
                self.assertEqual(response.data["count"], 1)
                result = response.data["results"][0]
                self.assertEqual(result["total"], 1)
                self.assertEqual(result["present"], 1)
                self.assertEqual(result["attendance_percentage"], 100.0)
                self.assertIn(expected_key, result)

    def test_hod_monthly_summary_aggregates_statuses_and_excludes_excused(self):
        AttendanceRecord.objects.create(
            assignment=self.assignment,
            student=self.student,
            date=date(2026, 9, 20),
            status="excused",
        )
        self.client.force_authenticate(self.hod)

        response = self.client.get(
            "/api/v1/reports/attendance/summary/",
            {"group_by": "month", "date_from": "2026-09-01", "date_to": "2026-09-30"},
        )

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["count"], 1)
        result = response.data["results"][0]
        self.assertEqual(result["month"], "2026-09-01")
        self.assertEqual(result["total"], 3)
        self.assertEqual(result["present"], 1)
        self.assertEqual(result["absent"], 1)
        self.assertEqual(result["excused"], 1)
        self.assertEqual(result["attendance_percentage"], 50.0)

    def test_summary_report_validates_group_and_date_range(self):
        self.client.force_authenticate(self.hod)

        invalid_group = self.client.get(
            "/api/v1/reports/attendance/summary/", {"group_by": "teacher"}
        )
        invalid_range = self.client.get(
            "/api/v1/reports/attendance/summary/",
            {"date_from": "2026-09-30", "date_to": "2026-09-01"},
        )

        self.assertEqual(invalid_group.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(invalid_range.status_code, status.HTTP_400_BAD_REQUEST)

    def test_hod_report_can_review_all_assignments(self):
        self.client.force_authenticate(self.hod)

        response = self.client.get(self.url)

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["count"], 2)
        self.assertEqual(response.data["summary"]["absent"], 1)

    def test_each_supported_filter_is_applied_server_side(self):
        self.client.force_authenticate(self.hod)
        filters = (
            ("assignment", self.assignment.pk, 1),
            ("class_section", self.class_section.pk, 2),
            ("department", self.department.pk, 2),
            ("subject", self.subject.pk, 1),
            ("student", self.student.pk, 2),
            ("status", "present", 1),
            ("date", "2026-09-15", 1),
            ("date_from", "2026-09-16", 1),
            ("date_to", "2026-09-15", 1),
        )
        for name, value, expected_count in filters:
            with self.subTest(filter=name):
                response = self.client.get(self.url, {name: value})
                self.assertEqual(response.status_code, status.HTTP_200_OK)
                self.assertEqual(response.data["count"], expected_count)

    def test_hod_can_export_department_records_in_each_file_format(self):
        self.client.force_authenticate(self.hod)
        for export in ("csv", "xlsx", "pdf"):
            with self.subTest(export=export):
                response = self.client.get(f"{self.url}?export={export}")
                content = _export_content(response, export)
                self.assertEqual(response.status_code, status.HTTP_200_OK)
                self.assertIn(b"2026-09-16", content)

    def test_hod_exports_never_include_another_departments_records(self):
        other_department = Department.objects.create(name="Mathematics", code="MATH")
        foreign_class = ClassSection.objects.create(
            department=other_department, academic_year=self.year,
            semester=self.semester, name="BSc Mathematics", section="A",
        )
        foreign_subject = Subject.objects.create(
            department=other_department, semester=self.semester,
            code="MATH101", name="Algebra",
        )
        foreign_user = User.objects.create_user(
            email="math-teacher@example.com", full_name="Math Teacher",
            password="Test-Password-123!",
        )
        foreign_teacher = TeacherProfile.objects.create(
            user=foreign_user, department=other_department, employee_id="MATH-1001"
        )
        foreign_assignment = TeachingAssignment.objects.create(
            teacher=foreign_teacher, class_section=foreign_class, subject=foreign_subject
        )
        foreign_student = Student.objects.create(
            student_id="PRIVATE-MATH-1", class_section=foreign_class,
            roll_number="01", full_name="Private Mathematics Student",
        )
        AttendanceRecord.objects.create(
            assignment=foreign_assignment, student=foreign_student,
            date=date(2026, 9, 17), status="absent",
        )
        self.client.force_authenticate(self.hod)

        for export in ("json", "csv", "xlsx", "pdf"):
            with self.subTest(export=export):
                response = self.client.get(self.url, {"export": export})
                content = (
                    str(response.data)
                    if export == "json"
                    else _export_content(response, export).decode("latin1")
                )
                self.assertEqual(response.status_code, status.HTTP_200_OK)
                self.assertNotIn("PRIVATE-MATH-1", content)
                self.assertNotIn("Private Mathematics Student", content)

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

    def test_teacher_file_exports_exclude_other_assignments(self):
        self.client.force_authenticate(self.teacher_user)
        for export in ("csv", "xlsx", "pdf"):
            with self.subTest(export=export):
                response = self.client.get(f"{self.url}?export={export}")
                content = _export_content(response, export)
                self.assertEqual(response.status_code, status.HTTP_200_OK)
                self.assertIn(b"2026-09-15", content)
                self.assertNotIn(b"2026-09-16", content)

    def test_xlsx_export_is_a_valid_workbook_with_inline_text_cells(self):
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get(f"{self.url}?export=xlsx")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(
            response["Content-Type"],
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        )
        self.assertIn('filename="attendalert-attendance.xlsx"', response["Content-Disposition"])
        with ZipFile(BytesIO(response.content)) as workbook:
            self.assertIsNone(workbook.testzip())
            self.assertIn("[Content_Types].xml", workbook.namelist())
            self.assertIn("xl/workbook.xml", workbook.namelist())
            self.assertIn("xl/_rels/workbook.xml.rels", workbook.namelist())
            for name in workbook.namelist():
                if name.endswith(".xml") or name.endswith(".rels"):
                    ElementTree.fromstring(workbook.read(name))
            sheet_content = workbook.read("xl/worksheets/sheet1.xml")
            sheet = ElementTree.fromstring(sheet_content)
            namespace = {
                "sheet": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
            }
            cells = sheet.findall(".//sheet:c", namespace)
            self.assertTrue(cells)
            self.assertTrue(all(cell.attrib["t"] == "inlineStr" for cell in cells))
            self.assertIn(b"Student One", sheet_content)
            self.assertIn(b"=1+1", sheet_content)

    def test_pdf_export_is_a_paginated_pdf_attachment(self):
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get(f"{self.url}?export=pdf&status=present")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response["Content-Type"], "application/pdf")
        self.assertIn('filename="attendalert-attendance.pdf"', response["Content-Disposition"])
        self.assertTrue(response.content.startswith(b"%PDF-1.4"))
        self.assertIn(b"Student One", response.content)
        self.assertIn(b"student_name", response.content)
        self.assertIn(b"Applied filters: status: present", response.content)

    def test_pdf_export_explains_when_filters_return_no_rows(self):
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get(f"{self.url}?export=pdf&status=excused")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertIn(b"No attendance records matched these filters.", response.content)

    def test_invalid_report_filters_return_validation_errors(self):
        self.client.force_authenticate(self.teacher_user)

        invalid_date = self.client.get(f"{self.url}?date_from=not-a-date")
        invalid_status = self.client.get(f"{self.url}?status=unknown")
        invalid_export = self.client.get(f"{self.url}?export=xml")

        self.assertEqual(invalid_date.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(invalid_status.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(invalid_export.status_code, status.HTTP_400_BAD_REQUEST)

    def test_students_and_anonymous_users_cannot_access_report_exports(self):
        student_user = User.objects.create_user(
            email="student@example.com",
            full_name="Student Account",
            password="Test-Password-123!",
            role="student",
        )
        self.client.force_authenticate(student_user)
        student_response = self.client.get(f"{self.url}?export=xlsx")
        self.client.force_authenticate(None)
        anonymous_response = self.client.get(f"{self.url}?export=pdf")

        self.assertEqual(student_response.status_code, status.HTTP_403_FORBIDDEN)
        self.assertEqual(anonymous_response.status_code, status.HTTP_401_UNAUTHORIZED)

    def test_reports_and_summaries_track_multiple_periods_on_same_day(self):
        AttendanceRecord.objects.create(
            assignment=self.assignment,
            student=self.student,
            date=date(2026, 9, 15),
            period=2,
            status="absent",
        )
        self.client.force_authenticate(self.teacher_user)

        period_2_report = self.client.get(self.url, {"period": 2})
        self.assertEqual(period_2_report.status_code, status.HTTP_200_OK)
        self.assertEqual(period_2_report.data["count"], 1)
        self.assertEqual(period_2_report.data["results"][0]["period"], 2)
        self.assertEqual(period_2_report.data["results"][0]["status"], "absent")

        period_summary = self.client.get(
            "/api/v1/reports/attendance/summary/", {"group_by": "period"}
        )
        self.assertEqual(period_summary.status_code, status.HTTP_200_OK)
        self.assertEqual(period_summary.data["count"], 2)
        self.assertEqual(period_summary.data["results"][0]["period"], 1)
        self.assertEqual(
            period_summary.data["results"][0]["attendance_percentage"], 100.0
        )
        self.assertEqual(period_summary.data["results"][1]["period"], 2)
        self.assertEqual(
            period_summary.data["results"][1]["attendance_percentage"], 0.0
        )

        student_summary = self.client.get(
            "/api/v1/reports/attendance/summary/", {"group_by": "student"}
        )
        self.assertEqual(student_summary.status_code, status.HTTP_200_OK)
        self.assertEqual(student_summary.data["results"][0]["student_pk"], self.student.pk)
        self.assertEqual(student_summary.data["results"][0]["total"], 2)
        self.assertEqual(
            student_summary.data["results"][0]["attendance_percentage"], 50.0
        )

        invalid_period = self.client.get(self.url, {"period": 99})
        self.assertEqual(invalid_period.status_code, status.HTTP_400_BAD_REQUEST)


class PdfExportTests(SimpleTestCase):
    def test_pdf_repeats_title_filters_and_columns_on_new_pages(self):
        rows = (["2026-09-15", f"student-{index}"] for index in range(60))

        document = pdf_bytes(
            ("date", "student_id"),
            rows,
            filters=("Applied filters: department: 3",),
        )

        self.assertTrue(document.startswith(b"%PDF-1.4"))
        self.assertEqual(document.count(b"/Type /Page /Parent"), 2)
        self.assertEqual(document.count(b"AttendAlert Attendance Report"), 2)
        self.assertEqual(document.count(b"Applied filters: department: 3"), 2)
        self.assertEqual(document.count(b"date | student_id"), 2)
        startxref = int(document.rsplit(b"startxref\n", 1)[1].splitlines()[0])
        self.assertTrue(document[startxref:].startswith(b"xref\n"))
