import hashlib
import logging
import re
from datetime import timedelta
from decimal import Decimal

from django.conf import settings
from django.db import transaction
from django.db.models import Count, F, Q
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from apps.assignments.models import TeachingAssignment
from apps.attendance.models import AttendanceRecord
from apps.people.models import Student

from .models import GuardianSmsConsent, SmsNotification
from .providers import SmsProviderError, get_sms_provider

logger = logging.getLogger(__name__)

E164_PHONE_PATTERN = re.compile(r"^\+[1-9]\d{7,14}$")
ALERTABLE_ATTENDANCE_STATUSES = frozenset(
    {
        AttendanceRecord.Status.PRESENT,
        AttendanceRecord.Status.ABSENT,
    }
)
FAILED_TWILIO_DELIVERY_STATES = frozenset({"failed", "undelivered", "canceled"})


def _is_notification_type_enabled(notification_type):
    if notification_type == SmsNotification.Type.ATTENDANCE:
        return bool(settings.SMS_ATTENDANCE_NOTIFICATIONS_ENABLED)
    if notification_type == SmsNotification.Type.ABSENCE:
        return bool(settings.SMS_ABSENCE_NOTIFICATIONS_ENABLED)
    return bool(settings.SMS_SHORTAGE_NOTIFICATIONS_ENABLED)


def _queue_notification(
    *,
    student,
    assignment,
    notification_type,
    body,
    idempotency_key,
    record=None,
    recipient=None,
):
    recipient = (recipient if recipient is not None else student.guardian_phone).strip()
    defaults = {
        "student": student,
        "assignment": assignment,
        "attendance_record": record,
        "attendance_date": record.date if record is not None else None,
        "period": getattr(record, "period", None) if record is not None else None,
        "attendance_status": record.status if record is not None else "",
        "notification_type": notification_type,
        "recipient": recipient,
        "body": body[:1600],
    }
    if not recipient:
        defaults.update(
            status=SmsNotification.Status.FAILED,
            last_error="No guardian phone is recorded for this student.",
        )
    elif not E164_PHONE_PATTERN.fullmatch(recipient):
        defaults.update(
            status=SmsNotification.Status.FAILED,
            last_error="Guardian phone must be in E.164 format.",
        )
    notification, created = SmsNotification.objects.get_or_create(
        idempotency_key=idempotency_key, defaults=defaults
    )
    if created and notification.status == SmsNotification.Status.FAILED:
        logger.warning(
            "SMS notification %s for student %s not queued due to recipient validation: %s",
            notification.pk,
            student.student_id,
            notification.last_error,
        )
    elif not created and record is not None and notification.attendance_record_id is None:
        notification.attendance_record = record
        notification.save(update_fields=("attendance_record", "updated_at"))
    if created and notification.status == SmsNotification.Status.PENDING:
        transaction.on_commit(lambda: send_sms_notification(notification.pk))
    return notification, created


def queue_absence_notification(record):
    if not settings.SMS_ABSENCE_NOTIFICATIONS_ENABLED:
        return None
    if record.status != AttendanceRecord.Status.ABSENT:
        return None
    assignment = record.assignment
    student = record.student
    period_number = getattr(record, "period", 1) or 1
    body = (
        f"AttendAlert: {student.full_name} was marked absent for "
        f"{assignment.subject.name} on {record.date:%d %b %Y}."
    )
    notification, _created = _queue_notification(
        student=student,
        assignment=assignment,
        record=record,
        notification_type=SmsNotification.Type.ABSENCE,
        body=body,
        idempotency_key=(
            f"absence:{assignment.pk}:{student.pk}:"
            f"{record.date.isoformat()}:p{period_number}"
        ),
    )
    return notification


def queue_attendance_notification(record, *, submission_id=None):
    del submission_id  # Idempotency is derived from logical attendance state.
    if not settings.SMS_ATTENDANCE_NOTIFICATIONS_ENABLED:
        return []
    if not record.student.is_active:
        return []
    if record.status not in ALERTABLE_ATTENDANCE_STATUSES:
        return []

    student = record.student
    assignment = record.assignment
    period_number = getattr(record, "period", 1) or 1
    recipients = student.get_guardian_phones()
    status_label = record.get_status_display().upper()
    body = (
        f"Dear Parent, your ward {student.full_name} was {status_label} "
        f"for {assignment.subject.name} during period {period_number} "
        f"on {record.date:%d %b %Y}. — AttendAlert"
    )
    if not recipients:
        recipients = [""]

    notifications = []
    for recipient in recipients:
        # Also recognize notifications saved with the older status-specific key.
        existing = SmsNotification.objects.filter(
            student=student, assignment__subject_id=assignment.subject_id,
            attendance_date=record.date, period=period_number, recipient=recipient,
            notification_type=SmsNotification.Type.ATTENDANCE,
        ).first()
        if existing:
            notifications.append(existing)
            continue
        recipient_key = hashlib.sha256(recipient.encode()).hexdigest()[:16]
        notification, _created = _queue_notification(
            student=student,
            assignment=assignment,
            record=record,
            notification_type=SmsNotification.Type.ATTENDANCE,
            body=body,
            recipient=recipient,
            idempotency_key=(
                f"attendance:subject:{assignment.subject_id}:{student.pk}:"
                f"{record.date.isoformat()}:p{period_number}:"
                f"{recipient_key}"
            ),
        )
        notifications.append(notification)
    return notifications


REVIEW_STATES = ("submitting", "unknown")


def reserve_attempt(notification):
    """Charge every provider attempt, including retries, inside the claim transaction."""
    from apps.authentication.models import TeacherWorkspace

    teacher = notification.assignment.teacher
    workspace = TeacherWorkspace.objects.select_for_update().filter(
        user_id=teacher.user_id
    ).first() if teacher else None
    if not workspace:
        return not notification.student.workspace_id and not settings.SMS_REQUIRE_VERIFIED_ACCOUNT
    if (notification.notification_type != SmsNotification.Type.ATTENDANCE
            or not workspace.verified_at or not teacher.user.is_active or not teacher.is_active
            or workspace.department_id != notification.student.workspace_id
            or workspace.department_id != teacher.department_id
            or not notification.assignment.is_active):
        return False
    today = timezone.localdate()
    if workspace.sms_day != today:
        workspace.sms_day, workspace.sms_used = today, 0
    if workspace.sms_used >= min(workspace.sms_daily_limit, 50):
        return False
    workspace.sms_used += 1
    workspace.save(update_fields=["sms_day", "sms_used"])
    return True


def send_sms_notification(notification_id, *, ignore_backoff=False):
    """Attempt delivery once and persist only provider-confirmed success."""
    with transaction.atomic():
        notification = SmsNotification.objects.select_for_update().get(pk=notification_id)
        if not _is_notification_type_enabled(notification.notification_type):
            return notification
        if notification.status in {
            SmsNotification.Status.SENT,
            SmsNotification.Status.DELIVERED,
        }:
            return notification
        if notification.attempt_count >= settings.SMS_MAX_ATTEMPTS:
            return notification
        if (
            not ignore_backoff
            and notification.next_retry_at
            and notification.next_retry_at > timezone.now()
        ):
            return notification
        if not notification.recipient or not E164_PHONE_PATTERN.fullmatch(
            notification.recipient
        ):
            notification.status = SmsNotification.Status.FAILED
            notification.last_error = (
                "No guardian phone is recorded for this student."
                if not notification.recipient
                else "Guardian phone must be in E.164 format."
            )
            notification.next_retry_at = None
            notification.save(
                update_fields=("status", "last_error", "next_retry_at", "updated_at")
            )
            return notification

        if notification.provider_status in REVIEW_STATES:
            return notification
        if notification.notification_type == SmsNotification.Type.ATTENDANCE:
            record = notification.attendance_record
            consented = GuardianSmsConsent.objects.filter(
                student=notification.student, phone=notification.recipient,
                revoked=False,
            ).exclude(evidence_reference="").exists()
            if (not consented or not notification.student.is_active
                    or notification.recipient not in notification.student.get_guardian_phones()
                    or record is None or record.status != notification.attendance_status):
                notification.status = SmsNotification.Status.FAILED
                notification.provider_status = "blocked"
                notification.last_error = "Check guardian consent, contact and current attendance before retrying."
                notification.next_retry_at = None
                notification.save(update_fields=("status", "provider_status", "last_error", "next_retry_at", "updated_at"))
                return notification

        if not reserve_attempt(notification):
            notification.status = SmsNotification.Status.FAILED
            notification.provider_status = "blocked"
            notification.last_error = "Verified account and available daily SMS allowance required."
            notification.next_retry_at = None
            notification.save(update_fields=["status", "provider_status", "last_error", "next_retry_at", "updated_at"])
            return notification

        # Persist the claim before network I/O. A crash after acceptance must
        # never cause a second automatic send on recovery.
        notification.attempt_count += 1
        notification.provider_status = "submitting"
        notification.next_retry_at = None
        notification.save(update_fields=("attempt_count", "provider_status", "next_retry_at", "updated_at"))

    with transaction.atomic():
        notification = SmsNotification.objects.select_for_update().get(pk=notification_id)
        try:
            message_id, response = get_sms_provider().send(
                notification.recipient, notification.body
            )
            if not message_id or not isinstance(response, dict):
                raise SmsProviderError(
                    "The SMS provider did not confirm the message.", uncertain=True
                )
        except SmsProviderError as error:
            notification.status = SmsNotification.Status.FAILED
            notification.provider_status = str(
                error.response.get("status") or "failed"
            )[:32]
            notification.last_error = str(error)[:500]
            notification.provider_response = error.response
            notification.next_retry_at = (
                timezone.now() + timedelta(seconds=settings.SMS_RETRY_INTERVAL_SECONDS)
                if notification.attempt_count < settings.SMS_MAX_ATTEMPTS
                else None
            )
            if error.uncertain:
                notification.provider_status = "unknown"
                notification.last_error = "Delivery uncertain. Check Twilio before sending again."
                notification.next_retry_at = None
            logger.error(
                "Twilio SMS delivery failed for notification %s (attempt %s/%s): %s",
                notification.pk,
                notification.attempt_count,
                settings.SMS_MAX_ATTEMPTS,
                notification.last_error,
            )
        except Exception:
            notification.status = SmsNotification.Status.FAILED
            notification.provider_status = "unknown"
            notification.last_error = "Delivery uncertain. Check Twilio before sending again."
            notification.next_retry_at = None
            logger.error("Unconfirmed delivery for notification %s", notification.pk)
        else:
            now = timezone.now()
            provider_state = str(response.get("status") or "accepted").lower()[:32]
            if provider_state in FAILED_TWILIO_DELIVERY_STATES:
                notification.status = SmsNotification.Status.FAILED
                notification.provider_status = provider_state
                notification.provider_message_id = message_id
                notification.provider_response = response
                notification.last_error = (
                    response.get("error_message")
                    or f"Twilio reported message status '{provider_state}'."
                )[:500]
                notification.next_retry_at = (
                    now + timedelta(seconds=settings.SMS_RETRY_INTERVAL_SECONDS)
                    if notification.attempt_count < settings.SMS_MAX_ATTEMPTS
                    else None
                )
                logger.error(
                    "Twilio returned failed state '%s' for notification %s: %s",
                    provider_state,
                    notification.pk,
                    notification.last_error,
                )
            else:
                notification.status = (
                    SmsNotification.Status.DELIVERED
                    if provider_state == "delivered"
                    else SmsNotification.Status.SENT
                )
                notification.provider_status = provider_state
                notification.provider_message_id = message_id
                notification.provider_response = response
                notification.last_error = ""
                notification.next_retry_at = None
                notification.sent_at = now
                if provider_state == "delivered":
                    notification.delivered_at = now
        notification.save(
            update_fields=(
                "attempt_count",
                "status",
                "provider_status",
                "provider_message_id",
                "provider_response",
                "last_error",
                "next_retry_at",
                "sent_at",
                "delivered_at",
                "updated_at",
            )
        )
        return notification


def retry_sms_notification(notification_id):
    """Manually retry a single pending or failed SMS notification immediately."""
    notification = SmsNotification.objects.get(pk=notification_id)
    if notification.provider_status in REVIEW_STATES:
        raise ValidationError({"detail": "Submission in progress or unconfirmed. Check Twilio."})
    if notification.status in {
        SmsNotification.Status.SENT,
        SmsNotification.Status.DELIVERED,
    }:
        raise ValidationError(
            {"detail": "This SMS notification has already been sent."}
        )
    if not _is_notification_type_enabled(notification.notification_type):
        raise ValidationError(
            {"detail": "SMS notifications are currently disabled in server settings."}
        )
    if not notification.recipient or not E164_PHONE_PATTERN.fullmatch(
        notification.recipient
    ):
        raise ValidationError(
            {"detail": "Cannot retry: guardian phone number is missing or invalid."}
        )
    if notification.attempt_count >= settings.SMS_MAX_ATTEMPTS:
        raise ValidationError(
            {
                "detail": (
                    f"Maximum retry attempts ({settings.SMS_MAX_ATTEMPTS}) reached "
                    "for this notification."
                )
            }
        )
    return send_sms_notification(notification_id, ignore_backoff=True)


def refresh_sms_delivery_status(notification_id):
    """Query Twilio for live delivery status of a previously submitted SMS."""
    with transaction.atomic():
        notification = SmsNotification.objects.select_for_update().get(
            pk=notification_id
        )
        if not notification.provider_message_id:
            raise ValidationError(
                {
                    "detail": (
                        "No provider message ID is recorded for this notification yet."
                    )
                }
            )
        try:
            payload = get_sms_provider().fetch_status(notification.provider_message_id)
        except SmsProviderError as error:
            logger.error(
                "Failed to refresh Twilio status for notification %s (%s): %s",
                notification.pk,
                notification.provider_message_id,
                error,
            )
            raise ValidationError({"detail": str(error)}) from error

        provider_state = str(payload.get("status") or "").lower()[:32]
        notification.provider_response = payload
        if provider_state:
            notification.provider_status = provider_state
        if provider_state == "delivered":
            notification.status = SmsNotification.Status.DELIVERED
            notification.delivered_at = notification.delivered_at or timezone.now()
            notification.last_error = ""
        elif provider_state in FAILED_TWILIO_DELIVERY_STATES:
            notification.status = SmsNotification.Status.FAILED
            error_code = payload.get("error_code")
            error_msg = payload.get("error_message")
            notification.last_error = (
                error_msg
                or (
                    f"Twilio delivery {provider_state} (error {error_code})."
                    if error_code
                    else f"Twilio delivery {provider_state}."
                )
            )[:500]
        notification.save(
            update_fields=(
                "status",
                "provider_status",
                "provider_response",
                "last_error",
                "delivered_at",
                "updated_at",
            )
        )
        return notification


def queue_attendance_shortage_notifications():
    if not settings.SMS_SHORTAGE_NOTIFICATIONS_ENABLED:
        return 0
    today = timezone.localdate()
    threshold = Decimal(str(settings.ATTENDANCE_SHORTAGE_THRESHOLD))
    rows = (
        AttendanceRecord.objects.filter(
            Q(assignment__teacher__is_active=True)
            | Q(assignment__teacher__isnull=True),
            student__is_active=True,
            assignment__is_active=True,
            assignment__class_section__is_active=True,
            assignment__class_section__semester__start_date__lte=today,
            assignment__class_section__semester__end_date__gte=today,
            student__subject_enrollments__is_active=True,
            student__subject_enrollments__subject_id=F("assignment__subject_id"),
        )
        .values(
            "assignment_id", "student_id", "student__full_name",
            "assignment__subject__name", "assignment__class_section__semester_id",
        )
        .annotate(
            eligible=Count(
                "id",
                filter=Q(status__in=("present", "late", "absent")),
            ),
            attended=Count("id", filter=Q(status__in=("present", "late"))),
        )
    )
    queued = 0
    students = Student.objects.prefetch_related("guardians").in_bulk(
        {row["student_id"] for row in rows}
    )
    assignments = TeachingAssignment.objects.select_related(
        "subject", "class_section__semester"
    ).in_bulk({row["assignment_id"] for row in rows})
    for row in rows:
        if not row["eligible"]:
            continue
        percentage = Decimal(row["attended"] * 100) / Decimal(row["eligible"])
        if percentage >= threshold:
            continue
        student = students[row["student_id"]]
        assignment = assignments[row["assignment_id"]]
        body = (
            f"AttendAlert: {student.full_name}'s attendance for "
            f"{assignment.subject.name} is {percentage.quantize(Decimal('0.01'))}%, "
            f"below the {threshold}% threshold this semester."
        )
        recipients = student.get_guardian_phones() or [""]
        for index, recipient in enumerate(recipients):
            base_key = (
                f"shortage:{assignment.pk}:{student.pk}:"
                f"{assignment.class_section.semester_id}"
            )
            key = (
                base_key
                if index == 0
                else f"{base_key}:{hashlib.sha256(recipient.encode()).hexdigest()[:16]}"
            )
            _notification, created = _queue_notification(
                student=student,
                assignment=assignment,
                notification_type=SmsNotification.Type.SHORTAGE,
                body=body,
                recipient=recipient,
                idempotency_key=key,
            )
            queued += created
    return queued


def retry_due_sms_notifications(*, queryset=None, ignore_backoff=False):
    base_qs = queryset if queryset is not None else SmsNotification.objects.all()
    due = base_qs.exclude(provider_status__in=REVIEW_STATES).filter(attempt_count__lt=settings.SMS_MAX_ATTEMPTS)
    if ignore_backoff:
        due = due.filter(
            status__in=(
                SmsNotification.Status.PENDING,
                SmsNotification.Status.FAILED,
            )
        )
    else:
        due = due.filter(
            Q(status=SmsNotification.Status.PENDING)
            | Q(
                status=SmsNotification.Status.FAILED,
                next_retry_at__lte=timezone.now(),
            )
        )
    if not settings.SMS_ATTENDANCE_NOTIFICATIONS_ENABLED:
        due = due.exclude(notification_type=SmsNotification.Type.ATTENDANCE)
    if not settings.SMS_ABSENCE_NOTIFICATIONS_ENABLED:
        due = due.exclude(notification_type=SmsNotification.Type.ABSENCE)
    if not settings.SMS_SHORTAGE_NOTIFICATIONS_ENABLED:
        due = due.exclude(notification_type=SmsNotification.Type.SHORTAGE)
    due_ids = list(due.values_list("pk", flat=True))
    return sum(
        send_sms_notification(
            notification_id, ignore_backoff=ignore_backoff
        ).status
        in {SmsNotification.Status.SENT, SmsNotification.Status.DELIVERED}
        for notification_id in due_ids
    )
