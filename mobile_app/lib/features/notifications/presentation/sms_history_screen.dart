import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sms_notification_repository.dart';

class SmsHistoryScreen extends ConsumerWidget {
  const SmsHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(smsNotificationsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Parent SMS history')),
      body: notifications.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(smsNotificationsProvider),
            child: Text('Could not load SMS history. Retry: $error'),
          ),
        ),
        data: (rows) => RefreshIndicator(
          onRefresh: () => ref.refresh(smsNotificationsProvider.future),
          child: rows.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 180),
                    Center(child: Text('No parent SMS notifications yet.')),
                  ],
                )
              : ListView.separated(
                  key: const Key('sms-history-list'),
                  itemCount: rows.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (context, index) => _SmsNotificationTile(
                    notification: rows[index],
                  ),
                ),
        ),
      ),
    );
  }
}

class _SmsNotificationTile extends StatelessWidget {
  const _SmsNotificationTile({required this.notification});

  final SmsNotification notification;

  @override
  Widget build(BuildContext context) {
    final status = switch (notification.status) {
      'sent' => 'Accepted by provider',
      'failed' => 'Failed',
      'pending' => 'Pending',
      _ => 'Unknown',
    };
    final type = notification.type == 'absence'
        ? 'Absence alert'
        : 'Attendance shortage';
    final createdAt = notification.createdAt?.toLocal();
    return ListTile(
      key: Key('sms-notification-${notification.id}'),
      leading: CircleAvatar(
        child: Icon(
          notification.status == 'sent'
              ? Icons.check
              : notification.status == 'failed'
              ? Icons.error_outline
              : Icons.schedule,
        ),
      ),
      title: Text('${notification.studentName} · $type'),
      subtitle: Text(
        [
          if (notification.studentId.isNotEmpty) notification.studentId,
          if (notification.recipient.isNotEmpty)
            'Parent ${notification.recipient}',
          'Attempts: ${notification.attemptCount}',
          if (notification.providerMessageId.isNotEmpty)
            'Provider ID: ${notification.providerMessageId}',
          if (notification.lastError.isNotEmpty) notification.lastError,
          if (createdAt != null) MaterialLocalizations.of(context).formatMediumDate(createdAt),
        ].join(' · '),
      ),
      trailing: Chip(label: Text(status)),
      isThreeLine: true,
    );
  }
}
