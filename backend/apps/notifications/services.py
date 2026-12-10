import hashlib
import re
from datetime import timedelta
from decimal import Decimal

from django.conf import settings
from django.db import transaction
from django.db.models import Count, F, Q
from django.utils import timezone

from apps.assignments.models import TeachingAssignment
from apps.attendance.models import AttendanceRecord
from apps.people.models import Student

from .models import SmsNotification
from .providers import SmsProviderError, get_sms_provider

E164_PHONE_PATTERN = re.compile(r"^\+[1-9]\d{7,14}$")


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
            f"absence:{record.pk}:{assignment.pk}:{student.pk}:{record.date.isoformat()}"
        ),
    )
    return notification


def queue_attendance_notification(record, *, submission_id=None):
    if not settings.SMS_ATTENDANCE_NOTIFICATIONS_ENABLED:
        return []
    if not record.student.is_active:
        return []

    student = record.student
    assignment = record.assignment
    recipients = list(
        dict.fromkeys(
            phone.strip()
            for phone in (
                student.guardian_phone,
                student.additional_guardian_phone,
            )
            if phone and phone.strip()
        )
    )
    body = (
        f"AttendAlert: Your child {student.full_name} is marked "
        f"{record.get_status_display().upper()} for {assignment.subject.name} "
        f"on {record.date:%d %b %Y}."
    )
    if not recipients:
        recipients = [""]

    notifications = []
    for recipient in recipients:
        recipient_key = hashlib.sha256(recipient.encode()).hexdigest()[:16]
        submission_key = submission_id or f"{record.status}"
        notification, _created = _queue_notification(
            student=student,
            assignment=assignment,
            record=record,
            notification_type=SmsNotification.Type.ATTENDANCE,
            body=body,
            recipient=recipient,
            idempotency_key=(
                f"attendance:{record.pk}:{submission_key}:{recipient_key}"
            ),
        )
        notifications.append(notification)
    return notifications


def send_sms_notification(notification_id):
    """Attempt delivery once and persist only provider-confirmed success."""
    with transaction.atomic():
        notification = SmsNotification.objects.select_for_update().get(pk=notification_id)
        if notification.notification_type == SmsNotification.Type.ATTENDANCE:
            if not settings.SMS_ATTENDANCE_NOTIFICATIONS_ENABLED:
                return notification
        elif notification.notification_type == SmsNotification.Type.ABSENCE:
            if not settings.SMS_ABSENCE_NOTIFICATIONS_ENABLED:
                return notification
        elif not settings.SMS_SHORTAGE_NOTIFICATIONS_ENABLED:
            return notification
        if notification.status == SmsNotification.Status.SENT:
            return notification
        if notification.attempt_count >= settings.SMS_MAX_ATTEMPTS:
            return notification
        if notification.next_retry_at and notification.next_retry_at > timezone.now():
            return notification

        notification.attempt_count += 1
        try:
            message_id, response = get_sms_provider().send(
                notification.recipient, notification.body
            )
            if not message_id or not isinstance(response, dict):
                raise SmsProviderError(
                    "The SMS provider did not confirm the message."
                )
        except SmsProviderError as error:
            notification.status = SmsNotification.Status.FAILED
            notification.last_error = str(error)[:500]
            notification.provider_response = error.response
            notification.next_retry_at = (
                timezone.now() + timedelta(seconds=settings.SMS_RETRY_INTERVAL_SECONDS)
                if notification.attempt_count < settings.SMS_MAX_ATTEMPTS
                else None
            )
        except Exception as error:
            notification.status = SmsNotification.Status.FAILED
            notification.last_error = f"Unexpected delivery error: {error}"[:500]
            notification.provider_response = {}
            notification.next_retry_at = (
                timezone.now() + timedelta(seconds=settings.SMS_RETRY_INTERVAL_SECONDS)
                if notification.attempt_count < settings.SMS_MAX_ATTEMPTS
                else None
            )
        else:
            notification.status = SmsNotification.Status.SENT
            notification.provider_message_id = message_id
            notification.provider_response = response
            notification.last_error = ""
            notification.next_retry_at = None
        notification.save(
            update_fields=(
                "attempt_count", "status", "provider_message_id", "provider_response",
                "last_error", "next_retry_at", "updated_at",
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
    students = Student.objects.in_bulk({row["student_id"] for row in rows})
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
        notification, created = _queue_notification(
            student=student,
            assignment=assignment,
            notification_type=SmsNotification.Type.SHORTAGE,
            body=body,
            idempotency_key=(
                f"shortage:{assignment.pk}:{student.pk}:"
                f"{assignment.class_section.semester_id}"
            ),
        )
        queued += created
    return queued


def retry_due_sms_notifications():
    due = SmsNotification.objects.filter(attempt_count__lt=settings.SMS_MAX_ATTEMPTS).filter(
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
        send_sms_notification(notification_id).status == SmsNotification.Status.SENT
        for notification_id in due_ids
    )
