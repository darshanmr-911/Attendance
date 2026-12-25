from rest_framework.exceptions import PermissionDenied


def private_department(user):
    workspace = getattr(user, "workspace", None)
    if workspace is None:
        return None
    profile = getattr(user, "teacher_profile", None)
    if not (user.is_active and user.role == user.Role.TEACHER and profile
            and profile.is_active and profile.department_id == workspace.department_id):
        raise PermissionDenied("Teacher workspace is inactive.")
    return workspace.department_id


class ScopedRelations:
    """Restrict writable foreign keys before DRF runs object validators."""

    @property
    def scope_id(self):
        return private_department(getattr(self.context.get("request"), "user", None))

    def get_fields(self):
        fields = super().get_fields()
        scope = self.scope_id
        filters = {
            "academic_year": {"workspace_id": scope},
            "semester": {"academic_year__workspace_id": scope},
        }
        if scope:
            filters.update({
                "department": {"pk": scope},
                "class_section": {"department_id": scope},
                "subject": {"department_id": scope},
                "teacher": {"user": self.context["request"].user},
                "assignment": {"teacher__user": self.context["request"].user},
                "student": {"workspace_id": scope},
            })
        for name, conditions in filters.items():
            field = fields.get(name)
            if getattr(field, "queryset", None) is not None:
                field.queryset = field.queryset.filter(**conditions)
        return fields
