from django.core.management.base import BaseCommand

from apps.notifications.services import retry_due_sms_notifications


class Command(BaseCommand):
    help = "Retry due SMS notifications that have not reached their attempt limit."

    def handle(self, *args, **options):
        count = retry_due_sms_notifications()
        self.stdout.write(self.style.SUCCESS(f"Delivered {count} retried SMS notifications."))
