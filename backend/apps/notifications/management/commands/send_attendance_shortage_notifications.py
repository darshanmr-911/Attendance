from django.core.management.base import BaseCommand

from apps.notifications.services import queue_attendance_shortage_notifications


class Command(BaseCommand):
    help = "Queue and deliver configured attendance shortage SMS notifications."

    def handle(self, *args, **options):
        count = queue_attendance_shortage_notifications()
        self.stdout.write(self.style.SUCCESS(f"Processed {count} shortage notifications."))
