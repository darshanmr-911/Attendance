from rest_framework.permissions import BasePermission

from .models import User


def is_local_single_teacher(user):
    return bool(getattr(user, "is_local_single_teacher", False))


class IsSuperUser(BasePermission):
    """Allow only authenticated Django superusers."""

    message = "Only a platform administrator can create departments."

    def has_permission(self, request, view):
        user = request.user
        return bool(user and user.is_authenticated and user.is_superuser)


class IsSuperUserOrLocalSingleTeacher(BasePermission):
    """Allow department creation by admins or the loopback-only local user."""

    message = "Only an administrator or local single teacher can create departments."

    def has_permission(self, request, view):
        user = request.user
        return bool(
            user
            and user.is_authenticated
            and (user.is_superuser or is_local_single_teacher(user))
        )


class IsHOD(BasePermission):
    """Allow only authenticated HODs and Django superusers."""

    message = "Only a head of department can perform this action."

    def has_permission(self, request, view):
        user = request.user
        return bool(
            user
            and user.is_authenticated
            and (
                user.is_superuser
                or (user.role == User.Role.HOD and user.department_id is not None)
            )
        )


class IsHODOrLocalSingleTeacher(BasePermission):
    """Allow HODs or the loopback-only single-teacher identity to manage setup."""

    message = "Only a HOD or local single teacher can manage academic setup."

    def has_permission(self, request, view):
        user = request.user
        return bool(
            user
            and user.is_authenticated
            and (
                user.is_superuser
                or is_local_single_teacher(user)
                or (user.role == User.Role.HOD and user.department_id is not None)
            )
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
                or is_local_single_teacher(user)
                or user.role == User.Role.TEACHER
                or (user.role == User.Role.HOD and user.department_id is not None)
            )
        )
