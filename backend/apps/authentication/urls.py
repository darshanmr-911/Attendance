from .accounts import ForgotPassword, Register, ResetPassword, Verify
from django.urls import path
from rest_framework_simplejwt.views import TokenRefreshView

from .views import LoginView, LogoutView, ProfileView

from .enrollment import EnrollDevice, RevokeDevice

urlpatterns = [
    path("forgot-password/", ForgotPassword.as_view()),
    path("reset/", ResetPassword.as_view()),
    path("register/", Register.as_view()),
    path("verify/", Verify.as_view()),
    path("devices/enroll/", EnrollDevice.as_view()),
    path("devices/revoke/", RevokeDevice.as_view()),
    path("login/", LoginView.as_view(), name="auth-login"),
    path("refresh/", TokenRefreshView.as_view(), name="auth-refresh"),
    path("logout/", LogoutView.as_view(), name="auth-logout"),
    path("profile/", ProfileView.as_view(), name="auth-profile"),
]
