from datetime import date

from django.contrib.auth import get_user_model
from django.test import override_settings
from rest_framework import status
from rest_framework.test import APITestCase

from apps.academics.models import AcademicYear, ClassSection, Department, Semester, Subject
from apps.assignments.models import TeachingAssignment

from .models import Student, StudentSubjectEnrollment, TeacherProfile

User = get_user_model()


class PeopleManagementApiTests(APITestCase):
    def setUp(self):
        self.department = Department.objects.create(name="Computer Science", code="CSE")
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

    def create_class_section(self, department=None):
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
        return ClassSection.objects.create(
            department=department or self.department,
            academic_year=year,
            semester=semester,
            name="BSc Computer Science",
            section="A",
        )

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_loopback_teacher_can_add_edit_and_remove_student_without_account(self):
        class_section = self.create_class_section()
        payload = {
            "student_id": "CSE-LOCAL-01",
            "class_section": class_section.pk,
            "roll_number": "01",
            "full_name": "Local Student",
            "phone": "+919876543210",
            "guardian_name": "Parent",
            "guardian_phone": "+919876543211",
        }
        response = self.client.post(
            "/api/v1/people/students/",
            payload,
            format="json",
            REMOTE_ADDR="127.0.0.1",
            HTTP_HOST="127.0.0.1",
        )
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        student_id = response.data["id"]

        updated = self.client.patch(
            f"/api/v1/people/students/{student_id}/",
            {"guardian_phone": "+919876543212"},
            format="json",
            REMOTE_ADDR="127.0.0.1",
            HTTP_HOST="127.0.0.1",
        )
        deleted = self.client.delete(
            f"/api/v1/people/students/{student_id}/",
            REMOTE_ADDR="127.0.0.1",
            HTTP_HOST="127.0.0.1",
        )

        self.assertEqual(updated.status_code, status.HTTP_200_OK)
        self.assertEqual(updated.data["guardian_phone"], "+919876543212")
        self.assertEqual(deleted.status_code, status.HTTP_204_NO_CONTENT)
        student = Student.objects.get(pk=student_id)
        self.assertFalse(student.is_active)
        self.assertEqual(student.guardian_phone, "+919876543212")

    def test_hod_can_create_teacher_account_and_profile(self):
        self.client.force_authenticate(self.hod)

        response = self.client.post(
            "/api/v1/people/teachers/",
            {
                "email": "  new.teacher@example.com ",
                "full_name": "New Teacher",
                "password": "Strong-Password-483!",
                "department": self.department.pk,
                "employee_id": "EMP-1001",
                "phone": "+91 9876543210",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        teacher_user = User.objects.get(email="new.teacher@example.com")
        self.assertEqual(teacher_user.role, User.Role.TEACHER)
        self.assertTrue(teacher_user.check_password("Strong-Password-483!"))
        self.assertNotIn("password", response.data)
        self.assertEqual(response.data["email"], teacher_user.email)

    def test_teacher_can_only_read_their_own_profile(self):
        own_profile = TeacherProfile.objects.create(
            user=self.teacher,
            department=self.department,
            employee_id="EMP-1001",
        )
        another_user = User.objects.create_user(
            email="another.teacher@example.com",
            full_name="Another Teacher",
            password="Test-Password-123!",
        )
        another_profile = TeacherProfile.objects.create(
            user=another_user,
            department=self.department,
            employee_id="EMP-1002",
        )
        self.client.force_authenticate(self.teacher)

        list_response = self.client.get("/api/v1/people/teachers/")
        other_response = self.client.get(
            f"/api/v1/people/teachers/{another_profile.pk}/"
        )
        write_response = self.client.post(
            "/api/v1/people/teachers/",
            {"email": "new@example.com", "full_name": "New", "department": self.department.pk,
             "employee_id": "EMP-1003", "password": "Strong-Password-483!"},
            format="json",
        )

        self.assertEqual(list_response.status_code, status.HTTP_200_OK)
        self.assertEqual(len(list_response.data), 1)
        self.assertEqual(list_response.data[0]["id"], own_profile.pk)
        self.assertEqual(other_response.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(write_response.status_code, status.HTTP_403_FORBIDDEN)

    def test_teacher_management_rejects_duplicate_email_and_missing_password(self):
        self.client.force_authenticate(self.hod)
        duplicate_email = self.client.post(
            "/api/v1/people/teachers/",
            {
                "email": self.teacher.email,
                "full_name": "Duplicate",
                "password": "Strong-Password-483!",
                "department": self.department.pk,
                "employee_id": "EMP-1001",
            },
            format="json",
        )
        missing_password = self.client.post(
            "/api/v1/people/teachers/",
            {
                "email": "new@example.com",
                "full_name": "New Teacher",
                "department": self.department.pk,
                "employee_id": "EMP-1002",
            },
            format="json",
        )

        self.assertEqual(duplicate_email.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(missing_password.status_code, status.HTTP_400_BAD_REQUEST)

    def test_hod_can_create_student_and_unassigned_teacher_sees_no_student_records(self):
        class_section = self.create_class_section()
        self.client.force_authenticate(self.hod)

        create_response = self.client.post(
            "/api/v1/people/students/",
            {
                "student_id": "STU-2001",
                "class_section": class_section.pk,
                "roll_number": "01",
                "full_name": "Student One",
                "email": "student@example.com",
                "phone": "+919876543210",
                "guardian_name": "Parent One",
                "guardian_phone": "+91 9123456789",
            },
            format="json",
        )
        self.assertEqual(create_response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(create_response.data["guardian_phone"], "+919123456789")

        self.client.force_authenticate(self.teacher)
        list_response = self.client.get("/api/v1/people/students/")
        self.assertEqual(list_response.status_code, status.HTTP_200_OK)
        self.assertEqual(list_response.data, [])

    def test_assigned_teacher_can_register_and_edit_student_contacts(self):
        class_section = self.create_class_section()
        profile = TeacherProfile.objects.create(
            user=self.teacher,
            department=self.department,
            employee_id="EMP-STUDENT-1",
        )
        subject = Subject.objects.create(
            department=self.department,
            semester=class_section.semester,
            code="CSE201",
            name="Programming",
        )
        TeachingAssignment.objects.create(
            teacher=profile, class_section=class_section, subject=subject
        )
        self.client.force_authenticate(self.teacher)
        payload = {
            "student_id": "cse-2026-001",
            "class_section": class_section.pk,
            "roll_number": "01",
            "full_name": "Registered Student",
            "phone": "+91 98765 43210",
            "guardian_name": "Parent One",
            "guardian_phone": "+91 91234 56789",
            "additional_guardian_phone": "+91 99876 54321",
        }

        created = self.client.post(
            "/api/v1/people/students/", payload, format="json"
        )
        updated = self.client.patch(
            f"/api/v1/people/students/{created.data.get('id', 0)}/",
            {
                "guardian_name": "Parent Updated",
                "guardian_phone": "+91 90000 11111",
            },
            format="json",
        )

        self.assertEqual(created.status_code, status.HTTP_201_CREATED)
        self.assertEqual(created.data["student_id"], "CSE-2026-001")
        self.assertEqual(created.data["phone"], "+919876543210")
        self.assertEqual(created.data["guardian_phone"], "+919123456789")
        self.assertEqual(
            created.data["additional_guardian_phone"], "+919987654321"
        )
        self.assertEqual(updated.status_code, status.HTTP_200_OK)
        self.assertEqual(updated.data["guardian_name"], "Parent Updated")
        self.assertEqual(updated.data["guardian_phone"], "+919000011111")
        self.assertTrue(
            StudentSubjectEnrollment.objects.filter(
                student_id=created.data["id"], subject=subject
            ).exists()
        )

        duplicate = self.client.post(
            "/api/v1/people/students/",
            {**payload, "roll_number": "02"},
            format="json",
        )
        self.assertEqual(duplicate.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("student_id", duplicate.data)

    def test_student_contacts_are_not_available_without_authentication(self):
        response = self.client.get("/api/v1/people/students/")

        self.assertEqual(response.status_code, status.HTTP_401_UNAUTHORIZED)

    def test_student_registration_normalizes_usn_and_phone_and_rejects_duplicates(self):
        class_section = self.create_class_section()
        Student.objects.create(
            student_id="CSE-2001",
            class_section=class_section,
            roll_number="01",
            full_name="Existing Student",
        )
        self.client.force_authenticate(self.hod)

        duplicate = self.client.post(
            "/api/v1/people/students/",
            {
                "student_id": " cse-2001 ",
                "class_section": class_section.pk,
                "roll_number": "02",
                "full_name": "Duplicate USN",
            },
            format="json",
        )
        invalid_phone = self.client.post(
            "/api/v1/people/students/",
            {
                "student_id": "CSE-2002",
                "class_section": class_section.pk,
                "roll_number": "02",
                "full_name": "Invalid Phone",
                "guardian_phone": "not-a-phone",
            },
            format="json",
        )

        self.assertEqual(duplicate.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("student_id", duplicate.data)
        self.assertEqual(invalid_phone.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("guardian_phone", invalid_phone.data)

    def test_hod_can_update_and_retrieve_student_guardian_phone(self):
        class_section = self.create_class_section()
        student = Student.objects.create(
            student_id="STU-PARENT-1",
            class_section=class_section,
            roll_number="01",
            full_name="Student Parent Update",
        )
        self.client.force_authenticate(self.hod)

        updated = self.client.patch(
            f"/api/v1/people/students/{student.pk}/",
            {"guardian_name": "Updated Guardian", "guardian_phone": "+91 99876-54321"},
            format="json",
        )
        retrieved = self.client.get(f"/api/v1/people/students/{student.pk}/")

        self.assertEqual(updated.status_code, status.HTTP_200_OK)
        self.assertEqual(updated.data["guardian_name"], "Updated Guardian")
        self.assertEqual(updated.data["guardian_phone"], "+919987654321")
        self.assertEqual(retrieved.data["guardian_phone"], "+919987654321")
        student.refresh_from_db()
        self.assertEqual(student.guardian_phone, "+919987654321")

    def test_hod_cannot_read_or_create_students_in_another_department(self):
        other_department = Department.objects.create(name="Mathematics", code="MATH")
        foreign_class = self.create_class_section(department=other_department)
        foreign_student = Student.objects.create(
            student_id="MATH-2001", class_section=foreign_class,
            roll_number="01", full_name="Private Student",
        )
        self.client.force_authenticate(self.hod)

        listing = self.client.get("/api/v1/people/students/")
        detail = self.client.get(f"/api/v1/people/students/{foreign_student.pk}/")
        create = self.client.post(
            "/api/v1/people/students/",
            {
                "student_id": "MATH-2002", "class_section": foreign_class.pk,
                "roll_number": "02", "full_name": "Unauthorized Student",
            },
            format="json",
        )

        self.assertEqual(listing.data, [])
        self.assertEqual(detail.status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(create.status_code, status.HTTP_400_BAD_REQUEST)

    def test_student_roll_number_is_unique_within_a_class(self):
        class_section = self.create_class_section()
        Student.objects.create(
            student_id="STU-2001",
            class_section=class_section,
            roll_number="01",
            full_name="Existing Student",
        )
        self.client.force_authenticate(self.hod)

        response = self.client.post(
            "/api/v1/people/students/",
            {
                "student_id": "STU-2002",
                "class_section": class_section.pk,
                "roll_number": "01",
                "full_name": "Duplicate Roll",
            },
            format="json",
        )

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_hod_delete_deactivates_student_and_preserves_enrollment_history(self):
        class_section = self.create_class_section()
        student = Student.objects.create(
            student_id="STU-DELETE-1",
            class_section=class_section,
            roll_number="01",
            full_name="Student to Deactivate",
        )
        subject = Subject.objects.create(
            department=self.department,
            semester=class_section.semester,
            code="CSE-DEL1",
            name="History Preservation",
        )
        enrollment = StudentSubjectEnrollment.objects.create(
            student=student,
            subject=subject,
        )
        self.client.force_authenticate(self.hod)

        response = self.client.delete(f"/api/v1/people/students/{student.pk}/")

        self.assertEqual(response.status_code, status.HTTP_204_NO_CONTENT)
        student.refresh_from_db()
        enrollment.refresh_from_db()
        self.assertFalse(student.is_active)
        self.assertFalse(enrollment.is_active)

    def test_hod_can_enroll_student_in_subject_and_duplicate_is_rejected(self):
        class_section = self.create_class_section()
        student = Student.objects.create(
            student_id="STU-3001", class_section=class_section, roll_number="01", full_name="Student"
        )
        subject = Subject.objects.create(
            department=self.department, semester=class_section.semester, code="CSE101", name="Programming"
        )
        self.client.force_authenticate(self.hod)
        payload = {"student": student.pk, "subject": subject.pk}
        response = self.client.post("/api/v1/people/enrollments/", payload, format="json")
        duplicate = self.client.post("/api/v1/people/enrollments/", payload, format="json")
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(duplicate.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertEqual(StudentSubjectEnrollment.objects.count(), 1)

    def test_enrollment_rejects_subject_from_another_department_or_semester(self):
        class_section = self.create_class_section()
        student = Student.objects.create(
            student_id="STU-3002", class_section=class_section, roll_number="02", full_name="Student"
        )
        other_department = Department.objects.create(name="Mathematics", code="MATH")
        other_subject = Subject.objects.create(
            department=other_department, semester=class_section.semester, code="MATH101", name="Algebra"
        )
        self.client.force_authenticate(self.hod)
        response = self.client.post(
            "/api/v1/people/enrollments/", {"student": student.pk, "subject": other_subject.pk}, format="json"
        )
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_teacher_sees_only_active_enrollments_for_assigned_class_subject_and_cannot_write(self):
        class_section = self.create_class_section()
        profile = TeacherProfile.objects.create(user=self.teacher, department=self.department, employee_id="EMP-3001")
        student = Student.objects.create(
            student_id="STU-3003", class_section=class_section, roll_number="03", full_name="Student"
        )
        subject = Subject.objects.create(
            department=self.department, semester=class_section.semester, code="CSE102", name="Databases"
        )
        enrollment = StudentSubjectEnrollment.objects.create(student=student, subject=subject)
        TeachingAssignment.objects.create(teacher=profile, class_section=class_section, subject=subject)
        self.client.force_authenticate(self.teacher)
        listing = self.client.get("/api/v1/people/enrollments/")
        write = self.client.post(
            "/api/v1/people/enrollments/", {"student": student.pk, "subject": subject.pk}, format="json"
        )
        self.assertEqual(listing.status_code, status.HTTP_200_OK)
        self.assertEqual([item["id"] for item in listing.data], [enrollment.pk])
        self.assertEqual(write.status_code, status.HTTP_403_FORBIDDEN)

    def test_teacher_student_subject_filter_requires_matching_active_assignment(self):
        class_section = self.create_class_section()
        profile = TeacherProfile.objects.create(
            user=self.teacher, department=self.department, employee_id="EMP-3002"
        )
        student = Student.objects.create(
            student_id="STU-3004", class_section=class_section,
            roll_number="04", full_name="Student",
        )
        assigned_subject = Subject.objects.create(
            department=self.department, semester=class_section.semester,
            code="CSE103", name="Algorithms",
        )
        unassigned_subject = Subject.objects.create(
            department=self.department, semester=class_section.semester,
            code="CSE104", name="Networks",
        )
        StudentSubjectEnrollment.objects.create(student=student, subject=assigned_subject)
        StudentSubjectEnrollment.objects.create(student=student, subject=unassigned_subject)
        TeachingAssignment.objects.create(
            teacher=profile, class_section=class_section, subject=assigned_subject
        )
        self.client.force_authenticate(self.teacher)

        assigned = self.client.get(
            "/api/v1/people/students/", {"subject": assigned_subject.pk}
        )
        unassigned = self.client.get(
            "/api/v1/people/students/", {"subject": unassigned_subject.pk}
        )

        self.assertEqual(assigned.status_code, status.HTTP_200_OK)
        self.assertEqual([item["id"] for item in assigned.data], [student.pk])
        self.assertEqual(unassigned.status_code, status.HTTP_200_OK)
        self.assertEqual(unassigned.data, [])

    def test_student_subject_filter_rejects_malformed_subject_id(self):
        self.client.force_authenticate(self.teacher)

        response = self.client.get("/api/v1/people/students/", {"subject": "invalid"})

        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("subject", response.data)

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_student_supports_multiple_guardians_and_syncs_legacy_fields(self):
        class_section = self.create_class_section()
        meta = {"REMOTE_ADDR": "127.0.0.1", "HTTP_HOST": "127.0.0.1"}

        created = self.client.post(
            "/api/v1/people/students/",
            {
                "student_id": "cse-multi-01",
                "class_section": class_section.pk,
                "roll_number": "01",
                "full_name": "Multi Guardian Student",
                "phone": "+91 98765 00001",
                "guardians": [
                    {
                        "name": "Father Rao",
                        "relationship": "Father",
                        "phone": "+91 98765 00002",
                        "is_primary": False,
                    },
                    {
                        "name": "Mother Rao",
                        "relationship": "Mother",
                        "phone": "+91 98765 00003",
                        "is_primary": True,
                    },
                    {
                        "name": "Uncle Rao",
                        "relationship": "Uncle",
                        "phone": "+91 98765 00004",
                    },
                ],
            },
            format="json",
            **meta,
        )

        self.assertEqual(created.status_code, status.HTTP_201_CREATED)
        self.assertEqual(created.data["guardian_name"], "Mother Rao")
        self.assertEqual(created.data["guardian_phone"], "+919876500003")
        self.assertEqual(created.data["additional_guardian_phone"], "+919876500002")
        self.assertEqual(len(created.data["guardians"]), 3)
        self.assertTrue(created.data["guardians"][0]["is_primary"])
        student = Student.objects.get(pk=created.data["id"])
        self.assertEqual(
            student.get_guardian_phones(),
            ["+919876500003", "+919876500002", "+919876500004"],
        )

        updated = self.client.patch(
            f"/api/v1/people/students/{student.pk}/",
            {
                "guardians": [
                    {
                        "name": "Mother Rao",
                        "relationship": "Mother",
                        "phone": "+919876500003",
                        "is_primary": True,
                    }
                ]
            },
            format="json",
            **meta,
        )
        self.assertEqual(updated.status_code, status.HTTP_200_OK)
        self.assertEqual(len(updated.data["guardians"]), 1)
        self.assertEqual(updated.data["additional_guardian_phone"], "")

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_student_rejects_empty_or_duplicate_guardian_phones(self):
        class_section = self.create_class_section()
        meta = {"REMOTE_ADDR": "127.0.0.1", "HTTP_HOST": "127.0.0.1"}

        duplicate_phones = self.client.post(
            "/api/v1/people/students/",
            {
                "student_id": "CSE-DUP-GUARD",
                "class_section": class_section.pk,
                "roll_number": "01",
                "full_name": "Dup Guardian",
                "phone": "+919876500010",
                "guardians": [
                    {"name": "Parent A", "phone": "+91 98765 00011"},
                    {"name": "Parent B", "phone": "+91-98765-00011"},
                ],
            },
            format="json",
            **meta,
        )
        empty_guardians = self.client.post(
            "/api/v1/people/students/",
            {
                "student_id": "CSE-EMPTY-GUARD",
                "class_section": class_section.pk,
                "roll_number": "02",
                "full_name": "No Guardian",
                "phone": "+919876500012",
                "guardians": [],
            },
            format="json",
            **meta,
        )

        self.assertEqual(duplicate_phones.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("guardians", duplicate_phones.data)
        self.assertEqual(empty_guardians.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("guardians", empty_guardians.data)

    @override_settings(DEBUG=True, LOCAL_SINGLE_TEACHER_MODE=True)
    def test_student_search_matches_name_register_number_and_roll_number(self):
        class_section = self.create_class_section()
        meta = {"REMOTE_ADDR": "127.0.0.1", "HTTP_HOST": "127.0.0.1"}
        Student.objects.create(
            student_id="1RV26CS001",
            class_section=class_section,
            roll_number="101",
            full_name="Aarav Sharma",
        )
        Student.objects.create(
            student_id="1RV26CS002",
            class_section=class_section,
            roll_number="102",
            full_name="Diya Nair",
        )

        by_name = self.client.get("/api/v1/people/students/", {"search": "diya"}, **meta)
        by_reg = self.client.get("/api/v1/people/students/", {"search": "cs001"}, **meta)
        by_roll = self.client.get("/api/v1/people/students/", {"search": "102"}, **meta)

        self.assertEqual([s["student_id"] for s in by_name.data], ["1RV26CS002"])
        self.assertEqual([s["student_id"] for s in by_reg.data], ["1RV26CS001"])
        self.assertEqual([s["student_id"] for s in by_roll.data], ["1RV26CS002"])
