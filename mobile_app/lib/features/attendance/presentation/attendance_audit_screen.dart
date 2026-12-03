import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../authentication/data/auth_repository.dart';
import '../data/attendance_audit_repository.dart';

class AttendanceAuditScreen extends ConsumerStatefulWidget {
  const AttendanceAuditScreen({super.key});

  @override
  ConsumerState<AttendanceAuditScreen> createState() =>
      _AttendanceAuditScreenState();
}

class _AttendanceAuditScreenState extends ConsumerState<AttendanceAuditScreen> {
  final _events = <AttendanceAuditEvent>[];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _page = 1;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFirstPage());
  }

  Future<void> _loadFirstPage() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(attendanceAuditRepositoryProvider)
          .getEvents();
      if (!mounted) return;
      setState(() {
        _events
          ..clear()
          ..addAll(result.events);
        _hasMore = result.hasMore;
        _page = 1;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() {
      _loadingMore = true;
      _error = null;
    });
    try {
      final nextPage = _page + 1;
      final result = await ref
          .read(attendanceAuditRepositoryProvider)
          .getEvents(page: nextPage);
      if (!mounted) return;
      setState(() {
        _events.addAll(result.events);
        _page = nextPage;
        _hasMore = result.hasMore;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authenticatedProfileProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Attendance history')),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            Center(child: Text('Profile unavailable: $error')),
        data: (user) {
          if (user.role != 'hod' && user.role != 'teacher') {
            return const Center(
              child: Text('Attendance history is available to staff only.'),
            );
          }
          if (_loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_error != null && _events.isEmpty) {
            return Center(
              child: TextButton(
                onPressed: _loadFirstPage,
                child: Text(
                  'Could not load attendance history. Retry: $_error',
                ),
              ),
            );
          }
          if (_events.isEmpty) {
            return RefreshIndicator(
              onRefresh: _loadFirstPage,
              child: ListView(
                children: const [
                  SizedBox(height: 180),
                  Center(
                    child: Text('No attendance changes have been recorded.'),
                  ),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _loadFirstPage,
            child: ListView.builder(
              key: const Key('attendance-audit-list'),
              itemCount: _events.length + (_hasMore || _error != null ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _events.length) {
                  if (_error != null) {
                    return TextButton(
                      onPressed: _loadMore,
                      child: Text('Could not load more. Retry: $_error'),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: _loadingMore
                          ? const CircularProgressIndicator()
                          : OutlinedButton(
                              onPressed: _loadMore,
                              child: const Text('Load more'),
                            ),
                    ),
                  );
                }
                return _AuditEventTile(event: _events[index]);
              },
            ),
          );
        },
      ),
    );
  }
}

class _AuditEventTile extends StatelessWidget {
  const _AuditEventTile({required this.event});

  final AttendanceAuditEvent event;

  @override
  Widget build(BuildContext context) {
    final current = event.action == 'deleted'
        ? event.oldValues
        : event.newValues;
    final student = current['student_name'] as String? ?? 'Student';
    final status = current['status'] as String? ?? 'unknown';
    final oldStatus = event.oldValues['status'] as String?;
    final date = current['date'] as String? ?? '';
    final subject = current['subject_name'] as String? ?? 'Attendance';
    final className = current['class_name'] as String? ?? '';
    final section = current['section'] as String? ?? '';
    final actionText = switch (event.action) {
      'created' => 'Marked $status',
      'updated' => 'Changed ${oldStatus ?? 'attendance'} to $status',
      'deleted' => 'Removed attendance ($status)',
      _ => 'Updated attendance',
    };
    final timestamp = event.createdAt?.toLocal();
    return ListTile(
      key: Key('attendance-audit-${event.id}'),
      leading: CircleAvatar(
        child: Icon(switch (event.action) {
          'created' => Icons.add_task,
          'deleted' => Icons.delete_outline,
          _ => Icons.edit_outlined,
        }),
      ),
      title: Text('$student · $actionText'),
      subtitle: Text(
        [
          if (className.isNotEmpty) '$className $section'.trim(),
          subject,
          if (date.isNotEmpty) date,
          if (event.actorName != null) 'By ${event.actorName}',
          if (timestamp != null)
            '${MaterialLocalizations.of(context).formatMediumDate(timestamp)} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(timestamp))}',
        ].join(' · '),
      ),
      isThreeLine: true,
    );
  }
}
