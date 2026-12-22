from .models import AttendanceAuditEvent


def attendance_snapshot(record):
    assignment = record.assignment
    class_section = assignment.class_section
    subject = assignment.subject
    return {
        "assignment": assignment.pk,
        "student": record.student_id,
        "student_name": record.student.full_name,
        "student_id": record.student.student_id,
        "class_section": class_section.pk,
        "class_name": class_section.name,
        "section": class_section.section,
        "subject": subject.pk,
        "subject_code": subject.code,
        "subject_name": subject.name,
        "date": record.date.isoformat(),
        "period": record.period,
        "status": record.status,
        "note": record.note,
    }


def record_attendance_event(*, record, actor, action, old_values=None):
    if getattr(actor, "is_local_single_teacher", False):
        actor = None
    return AttendanceAuditEvent.objects.create(
        attendance_record=record,
        assignment=record.assignment,
        actor=actor,
        action=action,
        old_values=old_values or {},
        new_values={} if action == AttendanceAuditEvent.Action.DELETED else attendance_snapshot(record),
    )
