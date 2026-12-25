import json
from urllib.error import URLError
from urllib.parse import urlsplit
from urllib.request import Request, urlopen

from django.conf import settings
from django.core.mail import send_mail
from rest_framework.exceptions import APIException


class MailUnavailable(APIException):
    status_code = 503
    default_detail = "Account emails are not available yet. Please try again later."


def check_mail():
    origin = urlsplit(settings.ACCOUNT_ORIGIN)
    if settings.ACCOUNT_MAIL_LIVE and not (
        settings.RESEND_API_KEY and settings.EMAIL_FROM and origin.scheme == "https"
        and origin.hostname in settings.ALLOWED_HOSTS and not origin.username
        and not origin.path and not origin.query and not origin.fragment
    ):
        raise MailUnavailable()


def deliver(email, purpose, token):
    check_mail()
    action = "Verify your email" if purpose == "verify" else "Reset your password"
    link = f"{settings.ACCOUNT_ORIGIN}/account/{purpose}/#{token}"
    body = (f"{action} for AttendAlert. This link works once and expires in 20 minutes.\n\n"
            f"{link}\n\nIf you did not request this email, ignore it.")
    subject = f"AttendAlert — {action}"
    if not settings.ACCOUNT_MAIL_LIVE:
        send_mail(subject, body, "test@example.invalid", [email])
        return
    request = Request(
        "https://api.resend.com/emails",
        data=json.dumps({"from": settings.EMAIL_FROM, "to": [email],
                         "subject": subject, "text": body}).encode(),
        headers={"Authorization": f"Bearer {settings.RESEND_API_KEY}",
                 "Content-Type": "application/json", "User-Agent": "AttendAlert/1"},
    )
    try:
        with urlopen(request, timeout=10) as response:
            if not json.load(response).get("id"):
                raise MailUnavailable()
    except (URLError, OSError, ValueError):
        raise MailUnavailable() from None
