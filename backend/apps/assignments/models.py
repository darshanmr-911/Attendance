from django.core.exceptions import ValidationError
from django.db import models
from django.db.models import Q

from apps.academics.models import ClassSection, Subject
from apps.people.models import TeacherProfile


class TeachingAssignment(models.Model):
    teacher = models.ForeignKey(
        TeacherProfile,
        on_delete=models.PROTECT,
        related_name="teaching_assignments",
        null=True,
        blank=True,
    )
    class_section = models.ForeignKey(
        ClassSection, on_delete=models.PROTECT, related_name="teaching_assignments"
    )
    subject = models.ForeignKey(
        Subject, on_delete=models.PROTECT, related_name="teaching_assignments"
    )
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ("class_section__name", "subject__name", "teacher__user__full_name")
        constraints = [
            models.UniqueConstraint(
                fields=("class_section", "subject"),
                condition=Q(is_active=True),
                name="one_teacher_per_class_subject",
            ),
        ]

    def clean(self):
        super().clean()
        if not self.class_section_id or not self.subject_id:
            return
        if (
            self.teacher_id
            and self.teacher.department_id != self.class_section.department_id
        ):
            raise ValidationError({"teacher": "Teacher and class must belong to the same department."})
        if self.class_section.department_id != self.subject.department_id:
            raise ValidationError({"subject": "Subject and class must belong to the same department."})
        if self.class_section.semester_id != self.subject.semester_id:
            raise ValidationError({"subject": "Subject and class must belong to the same semester."})

    def __str__(self):
        teacher = self.teacher if self.teacher_id else "Unassigned"
        return f"{self.class_section} — {self.subject} — {teacher}"
