from datetime import date

from django.contrib.auth import get_user_model
from rest_framework import status
from rest_framework.test import APITestCase

from .models import AcademicYear, Department, Semester

User = get_user_model()


class AcademicManagementApiTests(APITestCase):
    def setUp(self):
        self.teacher = User.objects.create_user(
            email="teacher@example.com", full_name="Teacher", password="Test-Password-123!"
        )
        self.hod = User.objects.create_user(
            email="hod@example.com",
            full_name="HOD",
            password="Test-Password-123!",
            role=User.Role.HOD,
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

    def test_hod_can_create_department_and_academic_periods(self):
        self.client.force_authenticate(self.hod)
        department_response = self.client.post(
            "/api/v1/academics/departments/",
            {"name": "Computer Science", "code": "CSE"},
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

        self.assertEqual(department_response.status_code, status.HTTP_201_CREATED)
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
