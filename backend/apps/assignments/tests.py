from datetime import date

from django.contrib.auth import get_user_model
from django.test import override_settings
from rest_framework import status
from rest_framework.test import APITestCase

from apps.academics.models import AcademicYear, ClassSection, Department, Semester, Subject
from apps.assignments.models import TeachingAssignment
from apps.people.models import Student, StudentSubjectEnrollment, TeacherProfile

User = get_user_model()


class TeachingAssignmentApiTests(APITestCase):
    def setUp(self):
        self.department = Department.objects.create(name="Computer Science", code="CSE")
        self.hod = User.objects.create_user(
            email="hod@example.com",
            full_name="HOD",
            password="Test-Password-123!",
            role=User.Role.HOD,
            department=self.department,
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
            academic_year=self.year,
            number=1,
            name="Semester 1",
            start_date=date(2026, 6, 1),
            end_date=date(2026, 11, 30),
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
            name="Programming Fundamentals",
        )
        self.teacher = TeacherProfile.objects.create(
            user=self.teacher_user, department=self.department, employee_id="EMP-1001"
        )
        self.other_teacher = TeacherProfile.objects.create(
            user=self.other_teacher_user, department=self.department, employee_id="EMP-1002"
        )

    def test_hod_can_assign_teacher_to_class_subject(self):
        self.client.force_authenticate(self.hod)

        response = self.client.post(
            "/api/v1/assignments/teaching/",
            {
                "teacher": self.teacher.pk,
                "class_section": self.class_section.pk,
                "subject": self.subject.pk,
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(TeachingAssignment.objects.count(), 1)

    def test_hod_cannot_read_or_assign_records_in_another_department(self):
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
        self.client.force_authenticate(self.hod)

        listing = self.client.get("/api/v1/assignments/teaching/")
        detail = self.client.get(
            f"/api/v1/assignments/teaching/{foreign_assignment.pk}/"
        )
        cross_department_create = self.client.post(
            "/api/v1/assignments/teaching/",
            {
                "teacher": foreign_teacher.pk,
                "class_section": foreign_class.pk,
                "subject": foreign_subject.pk,
            },
            format="json",
        )

        self.assertEqual(listing.data, [])
        self.assertEqual(detail.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(cross_department_create.status_code, status.HTTP_400_BAD_REQUEST)

    def test_teacher_can_read_only_their_active_assignments(self):
        own_assignment = TeachingAssignment.objects.create(
            teacher=self.teacher,
            class_section=self.class_section,
            subject=self.subject,
        )
        other_subject = Subject.objects.create(
            department=self.department,
            semester=self.semester,
            code="CS102",
            name="Data Structures",
        )
        other_assignment = TeachingAssignment.objects.create(
            teacher=self.other_teacher,
            class_section=self.class_section,
            subject=other_subject,
        )
        self.client.force_authenticate(self.teacher_user)

        list_response = self.client.get("/api/v1/assignments/teaching/")
        other_response = self.client.get(
            f"/api/v1/assignments/teaching/{other_assignment.pk}/"
        )
        write_response = self.client.post(
            "/api/v1/assignments/teaching/",
            {
                "teacher": self.teacher.pk,
                "class_section": self.class_section.pk,
                "subject": other_subject.pk,
            },
            format="json",
        )

        self.assertEqual(list_response.status_code, status.HTTP_200_OK)
        self.assertEqual([item["id"] for item in list_response.data], [own_assignment.pk])
        self.assertEqual(other_response.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(write_response.status_code, status.HTTP_403_FORBIDDEN)

    def test_teacher_roster_is_limited_to_assigned_classes_and_includes_contacts(self):
        other_class = ClassSection.objects.create(
            department=self.department,
            academic_year=self.year,
            semester=self.semester,
            name="BSc Computer Science",
            section="B",
        )
        own_student = Student.objects.create(
            student_id="STU-1001",
            class_section=self.class_section,
            roll_number="01",
            full_name="Own Student",
            guardian_phone="+91 9999999999",
        )
        Student.objects.create(
            student_id="STU-1002",
            class_section=other_class,
            roll_number="01",
            full_name="Other Student",
            guardian_phone="+91 8888888888",
        )
        TeachingAssignment.objects.create(
            teacher=self.teacher,
            class_section=self.class_section,
            subject=self.subject,
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get("/api/v1/people/students/")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(len(response.data), 1)
        self.assertEqual(response.data[0]["id"], own_student.pk)
        self.assertIn("guardian_phone", response.data[0])

    def test_teacher_without_assignments_sees_no_students(self):
        Student.objects.create(
            student_id="STU-1001",
            class_section=self.class_section,
            roll_number="01",
            full_name="Unassigned Student",
        )
        self.client.force_authenticate(self.teacher_user)

        response = self.client.get("/api/v1/people/students/")

        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data, [])

    def test_inactive_teacher_cannot_access_assigned_roster_or_assignment(self):
        Student.objects.create(
            student_id="STU-1001",
            class_section=self.class_section,
            roll_number="01",
            full_name="Student One",
        )
        TeachingAssignment.objects.create(
            teacher=self.teacher,
            class_section=self.class_section,
            subject=self.subject,
        )
        self.teacher.is_active = False
        self.teacher.save(update_fields=["is_active"])
        self.client.force_authenticate(self.teacher_user)

        roster_response = self.client.get("/api/v1/people/students/")
        assignment_response = self.client.get("/api/v1/assignments/teaching/")

        self.assertEqual(roster_response.status_code, status.HTTP_200_OK)
        self.assertEqual(roster_response.data, [])
        self.assertEqual(assignment_response.status_code, status.HTTP_200_OK)
        self.assertEqual(assignment_response.data, [])

    def test_assignment_rejects_subject_from_different_department_or_semester(self):
        different_semester = Semester.objects.create(
            academic_year=self.year,
            number=2,
            name="Semester 2",
            start_date=date(2026, 12, 1),
            end_date=date(2027, 5, 31),
        )
        invalid_subject = Subject.objects.create(
            department=self.department,
            semester=different_semester,
            code="CS201",
            name="Advanced Programming",
        )
        self.client.force_authenticate(self.hod)

        response = self.client.post(
            "/api/v1/assignments/teaching/",
            {
                "teacher": self.teacher.pk,
                "class_section": self.class_section.pk,
                "subject": invalid_subject.pk,
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_only_one_teacher_can_be_assigned_to_class_subject(self):
        TeachingAssignment.objects.create(
            teacher=self.teacher,
            class_section=self.class_section,
            subject=self.subject,
        )
        self.client.force_authenticate(self.hod)

        response = self.client.post(
            "/api/v1/assignments/teaching/",
            {
                "teacher": self.other_teacher.pk,
                "class_section": self.class_section.pk,
                "subject": self.subject.pk,
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_replacement_teacher_can_be_assigned_after_previous_assignment_is_deactivated(self):
        previous_assignment = TeachingAssignment.objects.create(
            teacher=self.teacher,
            class_section=self.class_section,
            subject=self.subject,
            is_active=False,
        )
        self.client.force_authenticate(self.hod)

        response = self.client.post(
            "/api/v1/assignments/teaching/",
            {
                "teacher": self.other_teacher.pk,
                "class_section": self.class_section.pk,
                "subject": self.subject.pk,
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertFalse(previous_assignment.is_active)
        self.assertEqual(
            TeachingAssignment.objects.filter(
                class_section=self.class_section, subject=self.subject, is_active=True
            ).count(),
            1,
        )

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_local_teacher_can_create_subject_offering_and_auto_enrolls_existing_students(self):
        active_student = Student.objects.create(
            student_id="STU-AUTO-1",
            class_section=self.class_section,
            roll_number="01",
            full_name="Active Student",
            is_active=True,
        )
        inactive_student = Student.objects.create(
            student_id="STU-AUTO-2",
            class_section=self.class_section,
            roll_number="02",
            full_name="Inactive Student",
            is_active=False,
        )
        meta = {"REMOTE_ADDR": "127.0.0.1", "HTTP_HOST": "127.0.0.1"}

        created = self.client.post(
            "/api/v1/assignments/teaching/",
            {
                "class_section": self.class_section.pk,
                "subject": self.subject.pk,
            },
            format="json",
            **meta,
        )

        self.assertEqual(created.status_code, status.HTTP_201_CREATED)
        self.assertIsNone(created.data["teacher"])
        self.assertTrue(
            StudentSubjectEnrollment.objects.filter(
                student=active_student, subject=self.subject, is_active=True
            ).exists()
        )
        self.assertFalse(
            StudentSubjectEnrollment.objects.filter(
                student=inactive_student, subject=self.subject
            ).exists()
        )

        non_loopback = self.client.post(
            "/api/v1/assignments/teaching/",
            {
                "class_section": self.class_section.pk,
                "subject": self.subject.pk,
            },
            format="json",
            REMOTE_ADDR="192.0.2.25",
            HTTP_HOST="127.0.0.1",
        )
        self.assertEqual(non_loopback.status_code, status.HTTP_401_UNAUTHORIZED)
