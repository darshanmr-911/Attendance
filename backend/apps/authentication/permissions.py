from rest_framework.permissions import BasePermission

from .models import User


class IsHOD(BasePermission):
    """Allow only authenticated HODs and Django superusers."""

    message = "Only a head of department can perform this action."

    def has_permission(self, request, view):
        user = request.user
        return bool(
            user
            and user.is_authenticated
            and (user.is_superuser or user.role == User.Role.HOD)
        )


class IsHODOrTeacher(BasePermission):
    """Allow authenticated HODs and teachers to access an endpoint."""

    message = "An authenticated HOD or teacher account is required."

    def has_permission(self, request, view):
        user = request.user
        return bool(
            user
            and user.is_authenticated
            and (
                user.is_superuser
                or user.role in (User.Role.HOD, User.Role.TEACHER)
            )
        )
