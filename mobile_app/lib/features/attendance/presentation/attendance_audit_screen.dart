import 'package:material_ui/material_ui.dart';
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
  String? _actionFilter;
  int? _periodFilter;
  DateTime? _dateFrom;
  DateTime? _dateTo;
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
          .getEvents(
            action: _actionFilter,
            period: _periodFilter,
            dateFrom: _dateFrom,
            dateTo: _dateTo,
          );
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
          .getEvents(
            page: nextPage,
            action: _actionFilter,
            period: _periodFilter,
            dateFrom: _dateFrom,
            dateTo: _dateTo,
          );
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

  Future<void> _chooseDate({required bool start}) async {
    final now = DateTime.now();
    final initial = start ? _dateFrom : _dateTo;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial ?? now,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _dateFrom = picked;
      } else {
        _dateTo = picked;
      }
    });
    await _loadFirstPage();
  }

  String _formatDate(DateTime? value) {
    if (value == null) return 'Any';
    return '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authenticatedProfileProvider);
    final hasActiveFilters =
        _actionFilter != null ||
        _periodFilter != null ||
        _dateFrom != null ||
        _dateTo != null;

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
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('audit-date-from'),
                      onPressed: () => _chooseDate(start: true),
                      icon: const Icon(Icons.calendar_today_outlined, size: 16),
                      label: Text('From: ${_formatDate(_dateFrom)}'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('audit-date-to'),
                      onPressed: () => _chooseDate(start: false),
                      icon: const Icon(Icons.calendar_today_outlined, size: 16),
                      label: Text('To: ${_formatDate(_dateTo)}'),
                    ),
                    DropdownButton<int?>(
                      key: const Key('audit-period-filter'),
                      value: _periodFilter,
                      hint: const Text('All periods'),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('All periods'),
                        ),
                        for (var p = 1; p <= 8; p++)
                          DropdownMenuItem<int?>(
                            value: p,
                            child: Text('Period $p'),
                          ),
                      ],
                      onChanged: (value) {
                        setState(() => _periodFilter = value);
                        _loadFirstPage();
                      },
                    ),
                    if (hasActiveFilters)
                      TextButton(
                        key: const Key('audit-clear-filters'),
                        onPressed: () {
                          setState(() {
                            _actionFilter = null;
                            _periodFilter = null;
                            _dateFrom = null;
                            _dateTo = null;
                          });
                          _loadFirstPage();
                        },
                        child: const Text('Clear filters'),
                      ),
                  ],
                ),
              ),
              Expanded(child: _buildEventsList()),
            ],
          );
        },
      ),
    );
  }

  Widget _buildEventsList() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _events.isEmpty) {
      return Center(
        child: TextButton(
          onPressed: _loadFirstPage,
          child: Text('Could not load attendance history. Retry: $_error'),
        ),
      );
    }
    if (_events.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadFirstPage,
        child: ListView(
          children: const [
            SizedBox(height: 160),
            Center(child: Text('No attendance changes have been recorded.')),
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
    final period = current['period'];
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
          if (period != null) 'Period $period',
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
