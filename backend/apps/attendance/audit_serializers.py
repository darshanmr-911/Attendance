from rest_framework import serializers
from drf_spectacular.utils import extend_schema_field

from .models import AttendanceAuditEvent


class AttendanceAuditEventSerializer(serializers.ModelSerializer):
    actor_name = serializers.SerializerMethodField()

    class Meta:
        model = AttendanceAuditEvent
        fields = (
            "id",
            "attendance_record",
            "assignment",
            "actor",
            "actor_name",
            "action",
            "old_values",
            "new_values",
            "created_at",
        )
        read_only_fields = fields

    @extend_schema_field(serializers.CharField(allow_null=True))
    def get_actor_name(self, instance):
        if instance.actor_id is None:
            return None
        return instance.actor.full_name
