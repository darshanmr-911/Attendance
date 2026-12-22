import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sms_notification_repository.dart';

class SmsHistoryScreen extends ConsumerStatefulWidget {
  const SmsHistoryScreen({super.key});

  @override
  ConsumerState<SmsHistoryScreen> createState() => _SmsHistoryScreenState();
}

class _SmsHistoryScreenState extends ConsumerState<SmsHistoryScreen> {
  String _statusFilter = 'all';
  final Set<int> _busyIds = {};
  bool _retryingAll = false;

  Future<void> _retrySingle(SmsNotification notification) async {
    setState(() => _busyIds.add(notification.id));
    try {
      final updated = await ref
          .read(smsNotificationRepositoryProvider)
          .retryNotification(notification.id);
      ref.invalidate(smsNotificationsProvider);
      if (!mounted) return;
      final succeeded =
          updated.status == 'sent' || updated.status == 'delivered';
      final message = succeeded
          ? 'SMS sent to ${updated.recipient} (ID: ${updated.providerMessageId}).'
          : 'Retry failed: ${updated.lastError.isEmpty ? 'Provider rejected the request.' : updated.lastError}';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busyIds.remove(notification.id));
    }
  }

  Future<void> _refreshStatus(SmsNotification notification) async {
    setState(() => _busyIds.add(notification.id));
    try {
      final updated = await ref
          .read(smsNotificationRepositoryProvider)
          .refreshDeliveryStatus(notification.id);
      ref.invalidate(smsNotificationsProvider);
      if (!mounted) return;
      final stateText = updated.providerStatus.isEmpty
          ? updated.status
          : updated.providerStatus;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Twilio delivery status: $stateText')),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busyIds.remove(notification.id));
    }
  }

  Future<void> _retryAllFailed() async {
    setState(() => _retryingAll = true);
    try {
      final result = await ref
          .read(smsNotificationRepositoryProvider)
          .retryAllFailed();
      ref.invalidate(smsNotificationsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Retried ${result.attempted} SMS: ${result.sent} sent, ${result.failed} failed.',
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _retryingAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notifications = ref.watch(smsNotificationsProvider);
    final retryableCount =
        notifications.asData?.value.where((item) => item.canRetry).length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent SMS history'),
        actions: [
          if (retryableCount > 0)
            TextButton.icon(
              key: const Key('sms-retry-all'),
              onPressed: _retryingAll ? null : _retryAllFailed,
              icon: _retryingAll
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.replay_outlined),
              label: Text('Retry all ($retryableCount)'),
            ),
        ],
      ),
      body: notifications.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(smsNotificationsProvider),
            child: Text('Could not load SMS history. Retry: $error'),
          ),
        ),
        data: (rows) {
          final filtered = _statusFilter == 'all'
              ? rows
              : rows.where((row) => row.status == _statusFilter).toList();

          return Column(
            children: [
              if (rows.isNotEmpty)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      _filterChip('all', 'All (${rows.length})'),
                      const SizedBox(width: 8),
                      _filterChip(
                        'failed',
                        'Failures (${rows.where((r) => r.status == 'failed').length})',
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        'pending',
                        'Queued (${rows.where((r) => r.status == 'pending').length})',
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        'sent',
                        'Sent (${rows.where((r) => r.status == 'sent').length})',
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        'delivered',
                        'Delivered (${rows.where((r) => r.status == 'delivered').length})',
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => ref.refresh(smsNotificationsProvider.future),
                  child: filtered.isEmpty
                      ? ListView(
                          children: [
                            const SizedBox(height: 160),
                            Center(
                              child: Text(
                                rows.isEmpty
                                    ? 'No parent SMS notifications yet.'
                                    : 'No SMS notifications match this status filter.',
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          key: const Key('sms-history-list'),
                          itemCount: filtered.length,
                          separatorBuilder: (context, index) =>
                              const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            return _SmsNotificationTile(
                              notification: item,
                              busy: _busyIds.contains(item.id),
                              onRetry: item.canRetry
                                  ? () => _retrySingle(item)
                                  : null,
                              onRefreshStatus: item.canRefreshStatus
                                  ? () => _refreshStatus(item)
                                  : null,
                            );
                          },
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _filterChip(String value, String label) => ChoiceChip(
    key: Key('sms-filter-$value'),
    label: Text(label),
    selected: _statusFilter == value,
    onSelected: (_) => setState(() => _statusFilter = value),
  );
}

class _SmsNotificationTile extends StatelessWidget {
  const _SmsNotificationTile({
    required this.notification,
    required this.busy,
    this.onRetry,
    this.onRefreshStatus,
  });

  final SmsNotification notification;
  final bool busy;
  final VoidCallback? onRetry;
  final VoidCallback? onRefreshStatus;

  @override
  Widget build(BuildContext context) {
    final status = switch (notification.status) {
      'delivered' => 'Delivered',
      'sent' => 'Accepted by provider',
      'failed' => 'Failed',
      'pending' => 'Pending',
      _ => 'Unknown',
    };
    final type = switch (notification.type) {
      'attendance' =>
        notification.attendanceStatus.isNotEmpty
            ? 'Attendance alert (${notification.attendanceStatus.toUpperCase()})'
            : 'Attendance alert',
      'absence' => 'Absence alert',
      'shortage' => 'Attendance shortage',
      _ => 'SMS alert',
    };
    final createdAt = notification.createdAt?.toLocal();
    final nextRetryAt = notification.nextRetryAt?.toLocal();
    final localizations = MaterialLocalizations.of(context);

    final metadata = <String>[
      if (notification.studentId.isNotEmpty) notification.studentId,
      if (notification.subjectName.isNotEmpty) notification.subjectName,
      if (notification.period != null) 'Period ${notification.period}',
      if (notification.attendanceDate.isNotEmpty) notification.attendanceDate,
      if (notification.recipient.isNotEmpty) 'Parent ${notification.recipient}',
      'Attempts: ${notification.attemptCount}',
      if (notification.providerStatus.isNotEmpty)
        'Twilio: ${notification.providerStatus}',
      if (notification.providerMessageId.isNotEmpty)
        'Provider ID: ${notification.providerMessageId}',
      if (createdAt != null) localizations.formatMediumDate(createdAt),
      if (nextRetryAt != null && notification.status == 'failed')
        'Next auto-retry: ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(nextRetryAt))}',
    ];

    return Padding(
      key: Key('sms-notification-${notification.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                child: Icon(switch (notification.status) {
                  'delivered' => Icons.done_all,
                  'sent' => Icons.check,
                  'failed' => Icons.error_outline,
                  _ => Icons.schedule,
                }),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${notification.studentName} · $type',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      metadata.join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Chip(label: Text(status)),
            ],
          ),
          if (notification.body.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              notification.body,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          if (notification.lastError.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                notification.lastError,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
          if (onRetry != null || onRefreshStatus != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onRetry != null)
                  OutlinedButton.icon(
                    key: Key('sms-retry-${notification.id}'),
                    onPressed: busy ? null : onRetry,
                    icon: busy
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    label: Text(busy ? 'Retrying…' : 'Retry SMS'),
                  ),
                if (onRefreshStatus != null)
                  TextButton.icon(
                    key: Key('sms-refresh-status-${notification.id}'),
                    onPressed: busy ? null : onRefreshStatus,
                    icon: const Icon(Icons.sync_outlined),
                    label: const Text('Check delivery'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
