from datetime import date

from django.contrib.auth import get_user_model
from django.test import override_settings
from rest_framework import status
from rest_framework.test import APITestCase

from apps.assignments.models import TeachingAssignment
from apps.people.models import TeacherProfile

from .models import AcademicYear, ClassSection, Department, Semester, Subject

User = get_user_model()


class AcademicManagementApiTests(APITestCase):
    def setUp(self):
        self.department = Department.objects.create(name="Test Department", code="TEST")
        self.teacher = User.objects.create_user(
            email="teacher@example.com", full_name="Teacher", password="Test-Password-123!"
        )
        self.hod = User.objects.create_user(
            email="hod@example.com",
            full_name="HOD",
            password="Test-Password-123!",
            role=User.Role.HOD,
            department=self.department,
        )

    def test_academic_data_requires_authentication(self):
        response = self.client.get("/api/v1/academics/departments/")
        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)

    def test_teacher_can_read_but_cannot_write_departments(self):
        Department.objects.create(name="Computer Science", code="CSE")
        self.client.force_authenticate(self.teacher)

        list_response = self.client.get("/api/v1/academics/departments/")
        create_response = self.client.post(
            "/api/v1/academics/departments/",
            {"name": "Electronics", "code": "ECE"},
            format="json",
        )

        self.assertEqual(list_response.status_code, status.HTTP_200_OK)
        self.assertEqual(create_response.status_code, status.HTTP_403_FORBIDDEN)

    def test_teacher_cannot_create_academic_years(self):
        self.client.force_authenticate(self.teacher)

        response = self.client.post(
            "/api/v1/academics/academic-years/",
            {
                "name": "2026-27",
                "start_date": "2026-06-01",
                "end_date": "2027-05-31",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_local_teacher_can_create_academic_setup_on_loopback(self):
        request_meta = {"REMOTE_ADDR": "127.0.0.1", "HTTP_HOST": "127.0.0.1"}
        department = self.client.post(
            "/api/v1/academics/departments/",
            {"name": "Computer Science", "code": "CSE"},
            format="json",
            **request_meta,
        )
        year = self.client.post(
            "/api/v1/academics/academic-years/",
            {
                "name": "2026-27",
                "start_date": "2026-06-01",
                "end_date": "2027-05-31",
                "is_current": True,
            },
            format="json",
            **request_meta,
        )
        semester = self.client.post(
            "/api/v1/academics/semesters/",
            {
                "academic_year": year.data["id"],
                "number": 1,
                "name": "Semester 1",
                "start_date": "2026-06-01",
                "end_date": "2026-11-30",
            },
            format="json",
            **request_meta,
        )
        class_section = self.client.post(
            "/api/v1/academics/classes/",
            {
                "department": department.data["id"],
                "academic_year": year.data["id"],
                "semester": semester.data["id"],
                "name": "Computer Science",
                "section": "A",
            },
            format="json",
            **request_meta,
        )

        self.assertEqual(department.status_code, status.HTTP_201_CREATED)
        self.assertEqual(year.status_code, status.HTTP_201_CREATED)
        self.assertEqual(semester.status_code, status.HTTP_201_CREATED)
        self.assertEqual(class_section.status_code, status.HTTP_201_CREATED)

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_local_academic_setup_rejects_non_loopback_clients(self):
        response = self.client.post(
            "/api/v1/academics/academic-years/",
            {
                "name": "2026-27",
                "start_date": "2026-06-01",
                "end_date": "2027-05-31",
            },
            format="json",
            REMOTE_ADDR="192.0.2.10",
            HTTP_HOST="127.0.0.1",
        )

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)

    def test_hod_can_only_read_and_edit_their_department(self):
        other_department = Department.objects.create(name="Mathematics", code="MATH")
        self.client.force_authenticate(self.hod)

        listing = self.client.get("/api/v1/academics/departments/")
        foreign_detail = self.client.get(
            f"/api/v1/academics/departments/{other_department.pk}/"
        )
        create = self.client.post(
            "/api/v1/academics/departments/",
            {"name": "Unauthorized", "code": "UNAUTH"},
            format="json",
        )
        update_foreign = self.client.patch(
            f"/api/v1/academics/departments/{other_department.pk}/",
            {"description": "Unauthorized change"},
            format="json",
        )

        self.assertEqual([item["id"] for item in listing.data], [self.department.pk])
        self.assertEqual(foreign_detail.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(create.status_code, status.HTTP_403_FORBIDDEN)
        self.assertEqual(update_foreign.status_code, status.HTTP_404_NOT_FOUND)

    def test_hod_can_manage_own_department_and_academic_periods(self):
        self.client.force_authenticate(self.hod)
        department_response = self.client.patch(
            f"/api/v1/academics/departments/{self.department.pk}/",
            {"description": "Managed by its HOD"},
            format="json",
        )
        year_response = self.client.post(
            "/api/v1/academics/academic-years/",
            {
                "name": "2026-27",
                "start_date": "2026-06-01",
                "end_date": "2027-05-31",
                "is_current": True,
            },
            format="json",
        )
        self.assertEqual(year_response.status_code, status.HTTP_201_CREATED)
        semester_response = self.client.post(
            "/api/v1/academics/semesters/",
            {
                "academic_year": year_response.data["id"],
                "number": 1,
                "name": "Semester 1",
                "start_date": "2026-06-01",
                "end_date": "2026-11-30",
            },
            format="json",
        )

        self.assertEqual(department_response.status_code, status.HTTP_200_OK)
        self.assertEqual(year_response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(semester_response.status_code, status.HTTP_201_CREATED)

    def test_academic_year_dates_and_current_year_are_validated(self):
        AcademicYear.objects.create(
            name="2025-26",
            start_date=date(2025, 6, 1),
            end_date=date(2026, 5, 31),
            is_current=True,
        )
        self.client.force_authenticate(self.hod)

        invalid_dates = self.client.post(
            "/api/v1/academics/academic-years/",
            {"name": "bad", "start_date": "2026-07-01", "end_date": "2026-06-01"},
            format="json",
        )
        duplicate_current = self.client.post(
            "/api/v1/academics/academic-years/",
            {
                "name": "2026-27",
                "start_date": "2026-06-01",
                "end_date": "2027-05-31",
                "is_current": True,
            },
            format="json",
        )

        self.assertEqual(invalid_dates.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(duplicate_current.status_code, status.HTTP_400_BAD_REQUEST)

    def test_semester_must_fit_within_its_academic_year(self):
        year = AcademicYear.objects.create(
            name="2026-27",
            start_date=date(2026, 6, 1),
            end_date=date(2027, 5, 31),
        )
        self.client.force_authenticate(self.hod)

        response = self.client.post(
            "/api/v1/academics/semesters/",
            {
                "academic_year": str(year.pk),
                "number": 1,
                "name": "Semester 1",
                "start_date": "2026-05-15",
                "end_date": "2026-11-30",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_semester_number_must_be_positive(self):
        year = AcademicYear.objects.create(
            name="2026-27",
            start_date=date(2026, 6, 1),
            end_date=date(2027, 5, 31),
        )
        self.client.force_authenticate(self.hod)
        response = self.client.post(
            "/api/v1/academics/semesters/",
            {
                "academic_year": str(year.pk),
                "number": 0,
                "name": "Invalid semester",
                "start_date": "2026-06-01",
                "end_date": "2026-11-30",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_academic_year_with_semesters_cannot_be_deleted(self):
        year = AcademicYear.objects.create(
            name="2026-27",
            start_date=date(2026, 6, 1),
            end_date=date(2027, 5, 31),
        )
        Semester.objects.create(
            academic_year=year,
            number=1,
            name="Semester 1",
            start_date=date(2026, 6, 1),
            end_date=date(2026, 11, 30),
        )
        self.client.force_authenticate(self.hod)

        response = self.client.delete(f"/api/v1/academics/academic-years/{year.pk}/")

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertTrue(AcademicYear.objects.filter(pk=year.pk).exists())

    def test_hod_can_create_class_section_and_subject(self):
        department = self.department
        year = AcademicYear.objects.create(
            name="2026-27",
            start_date=date(2026, 6, 1),
            end_date=date(2027, 5, 31),
        )
        semester = Semester.objects.create(
            academic_year=year,
            number=1,
            name="Semester 1",
            start_date=date(2026, 6, 1),
            end_date=date(2026, 11, 30),
        )
        self.client.force_authenticate(self.hod)

        class_response = self.client.post(
            "/api/v1/academics/classes/",
            {
                "department": department.pk,
                "academic_year": year.pk,
                "semester": semester.pk,
                "name": "BSc Computer Science",
                "section": "A",
                "capacity": 60,
            },
            format="json",
        )
        subject_response = self.client.post(
            "/api/v1/academics/subjects/",
            {
                "department": department.pk,
                "semester": semester.pk,
                "code": "CS101",
                "name": "Programming Fundamentals",
                "credits": 4,
            },
            format="json",
        )

        self.assertEqual(class_response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(subject_response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(ClassSection.objects.count(), 1)
        self.assertEqual(Subject.objects.count(), 1)

    def test_hod_class_and_subject_access_is_limited_to_their_department(self):
        other_department = Department.objects.create(name="Mathematics", code="MATH")
        year = AcademicYear.objects.create(
            name="2027-28", start_date=date(2027, 6, 1), end_date=date(2028, 5, 31)
        )
        semester = Semester.objects.create(
            academic_year=year, number=1, name="Semester 1",
            start_date=date(2027, 6, 1), end_date=date(2027, 11, 30),
        )
        foreign_class = ClassSection.objects.create(
            department=other_department, academic_year=year, semester=semester,
            name="BSc Mathematics", section="A",
        )
        foreign_subject = Subject.objects.create(
            department=other_department, semester=semester,
            code="MATH101", name="Algebra",
        )
        self.client.force_authenticate(self.hod)

        class_list = self.client.get("/api/v1/academics/classes/")
        class_detail = self.client.get(f"/api/v1/academics/classes/{foreign_class.pk}/")
        subject_list = self.client.get("/api/v1/academics/subjects/")
        subject_detail = self.client.get(f"/api/v1/academics/subjects/{foreign_subject.pk}/")
        cross_department_create = self.client.post(
            "/api/v1/academics/subjects/",
            {
                "department": other_department.pk,
                "semester": semester.pk,
                "code": "MATH102",
                "name": "Calculus",
            },
            format="json",
        )

        self.assertEqual(class_list.data, [])
        self.assertEqual(class_detail.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(subject_list.data, [])
        self.assertEqual(subject_detail.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(cross_department_create.status_code, status.HTTP_400_BAD_REQUEST)

    def test_teacher_can_read_only_classes_and_subjects_with_active_assignments(self):
        year = AcademicYear.objects.create(
            name="2027-28", start_date=date(2027, 6, 1), end_date=date(2028, 5, 31)
        )
        semester = Semester.objects.create(
            academic_year=year, number=1, name="Semester 1",
            start_date=date(2027, 6, 1), end_date=date(2027, 11, 30),
        )
        assigned_class = ClassSection.objects.create(
            department=self.department, academic_year=year, semester=semester,
            name="BSc Computing", section="A",
        )
        unassigned_class = ClassSection.objects.create(
            department=self.department, academic_year=year, semester=semester,
            name="BSc Computing", section="B",
        )
        assigned_subject = Subject.objects.create(
            department=self.department, semester=semester,
            code="CS201", name="Algorithms",
        )
        unassigned_subject = Subject.objects.create(
            department=self.department, semester=semester,
            code="CS202", name="Networks",
        )
        profile = TeacherProfile.objects.create(
            user=self.teacher, department=self.department, employee_id="TEST-TEACHER-1"
        )
        assignment = TeachingAssignment.objects.create(
            teacher=profile, class_section=assigned_class, subject=assigned_subject
        )
        self.client.force_authenticate(self.teacher)

        classes = self.client.get("/api/v1/academics/classes/")
        subjects = self.client.get("/api/v1/academics/subjects/")
        unassigned_class_detail = self.client.get(
            f"/api/v1/academics/classes/{unassigned_class.pk}/"
        )
        unassigned_subject_detail = self.client.get(
            f"/api/v1/academics/subjects/{unassigned_subject.pk}/"
        )
        visible_assignment = self.client.get(
            f"/api/v1/academics/classes/{assignment.class_section_id}/"
        )

        self.assertEqual([item["id"] for item in classes.data], [assigned_class.pk])
        self.assertEqual([item["id"] for item in subjects.data], [assigned_subject.pk])
        self.assertEqual(unassigned_class_detail.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(unassigned_subject_detail.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(visible_assignment.status_code, status.HTTP_200_OK)

    def test_class_section_rejects_a_semester_from_another_year(self):
        department = Department.objects.create(name="Computer Science", code="CSE")
        first_year = AcademicYear.objects.create(
            name="2025-26",
            start_date=date(2025, 6, 1),
            end_date=date(2026, 5, 31),
        )
        second_year = AcademicYear.objects.create(
            name="2026-27",
            start_date=date(2026, 6, 1),
            end_date=date(2027, 5, 31),
        )
        semester = Semester.objects.create(
            academic_year=first_year,
            number=1,
            name="Semester 1",
            start_date=date(2025, 6, 1),
            end_date=date(2025, 11, 30),
        )
        self.client.force_authenticate(self.hod)

        response = self.client.post(
            "/api/v1/academics/classes/",
            {
                "department": department.pk,
                "academic_year": second_year.pk,
                "semester": semester.pk,
                "name": "BSc Computer Science",
                "section": "A",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_class_capacity_and_subject_credits_must_be_positive(self):
        department = Department.objects.create(name="Computer Science", code="CSE")
        year = AcademicYear.objects.create(
            name="2026-27",
            start_date=date(2026, 6, 1),
            end_date=date(2027, 5, 31),
        )
        semester = Semester.objects.create(
            academic_year=year,
            number=1,
            name="Semester 1",
            start_date=date(2026, 6, 1),
            end_date=date(2026, 11, 30),
        )
        self.client.force_authenticate(self.hod)

        class_response = self.client.post(
            "/api/v1/academics/classes/",
            {
                "department": department.pk,
                "academic_year": year.pk,
                "semester": semester.pk,
                "name": "BSc Computer Science",
                "section": "A",
                "capacity": 0,
            },
            format="json",
        )
        subject_response = self.client.post(
            "/api/v1/academics/subjects/",
            {
                "department": department.pk,
                "semester": semester.pk,
                "code": "CS101",
                "name": "Programming Fundamentals",
                "credits": 0,
            },
            format="json",
        )

        self.assertEqual(class_response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(subject_response.status_code, status.HTTP_400_BAD_REQUEST)

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_deleting_referenced_semester_or_class_does_not_raise_500(self):
        from apps.people.models import Student

        meta = {"REMOTE_ADDR": "127.0.0.1", "HTTP_HOST": "127.0.0.1"}
        year = AcademicYear.objects.create(
            name="2026-27",
            start_date=date(2026, 6, 1),
            end_date=date(2027, 5, 31),
        )
        semester = Semester.objects.create(
            academic_year=year,
            number=1,
            name="Semester 1",
            start_date=date(2026, 6, 1),
            end_date=date(2026, 11, 30),
        )
        class_section = ClassSection.objects.create(
            department=self.department,
            academic_year=year,
            semester=semester,
            name="BSc Computer Science",
            section="A",
        )
        Student.objects.create(
            student_id="STU-PROT-1",
            class_section=class_section,
            roll_number="01",
            full_name="Protected Student",
        )

        semester_delete = self.client.delete(
            f"/api/v1/academics/semesters/{semester.pk}/", **meta
        )
        class_delete = self.client.delete(
            f"/api/v1/academics/classes/{class_section.pk}/", **meta
        )

        self.assertEqual(semester_delete.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(class_delete.status_code, status.HTTP_204_NO_CONTENT)
        class_section.refresh_from_db()
        self.assertFalse(class_section.is_active)
