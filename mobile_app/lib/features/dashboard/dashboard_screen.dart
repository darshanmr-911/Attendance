import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/theme_mode_controller.dart';
import '../attendance/data/attendance_repository.dart';
import '../authentication/application/auth_controller.dart';
import '../notifications/data/sms_notification_repository.dart';
import 'dashboard_controller.dart';
import 'dashboard_summary_card.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  static const _periods = [1, 2, 3, 4, 5, 6, 7, 8];

  final _attendanceSectionKey = GlobalKey();
  final _studentFilterController = TextEditingController();
  int? _assignmentId;
  DateTime _selectedDate = DateTime.now();
  int _selectedPeriod = 1;
  String _studentFilter = '';
  final Map<int, String> _editedStatuses = {};
  bool _saving = false;
  String? _saveError;
  AttendanceSaveSummary? _lastSaveSummary;
  int? _lastSavedPeriod;

  @override
  void dispose() {
    _studentFilterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final assignments = ref.watch(teachingAssignmentsProvider);
    final health = ref.watch(backendHealthProvider);
    final summary = ref.watch(dashboardSummaryProvider);
    final requiresAuth = ref.watch(requiresAuthenticationProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          const ThemeModeAction(),
          if (requiresAuth)
            IconButton(
              key: const Key('dashboard-logout'),
              tooltip: 'Remove device',

              onPressed: () async {
                try {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Remove this device?'),
                      content: const Text(
                        'A new enrollment code will be required. If offline, ask the administrator to revoke this device.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Remove device'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true || !mounted) return;
                  await ref.read(authControllerProvider.notifier).logout();
                } catch (error) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(error.toString())));
                }
              },
              icon: const Icon(Icons.logout),
            ),
          PopupMenuButton<String>(
            key: const Key('staff-tools-menu'),
            tooltip: 'More',
            onSelected: (path) => context.push(path),
            itemBuilder: (context) => const <PopupMenuEntry<String>>[
              PopupMenuItem(
                value: '/attendance-audit',
                child: Text('Attendance history'),
              ),
              PopupMenuItem(value: '/students', child: Text('View students')),
              PopupMenuItem(
                value: '/sms-history',
                child: Text('Parent SMS history'),
              ),
              PopupMenuItem(
                value: '/reports',
                child: Text('Attendance reports'),
              ),
              PopupMenuItem(
                value: '/setup',
                child: Text('Class & subject setup'),
              ),
            ],
            icon: const Icon(Icons.more_vert),
          ),
        ],
      ),
      body: assignments.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _LoadError(
          message: error.toString(),
          onRetry: () => ref.invalidate(teachingAssignmentsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return _EmptyAssignments(health: health, summary: summary);
          }
          final selectedId = items.any((item) => item.id == _assignmentId)
              ? _assignmentId!
              : items.first.id;
          final assignment = items.firstWhere((item) => item.id == selectedId);
          final query = AttendanceRosterQuery(
            assignmentId: assignment.id,
            classSectionId: assignment.classSectionId,
            subjectId: assignment.subjectId,
            date: _selectedDate,
            period: _selectedPeriod,
          );
          final roster = ref.watch(attendanceRosterProvider(query));
          final shortages = ref.watch(shortageListProvider(assignment.id));
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _HealthBanner(health: health),
              const SizedBox(height: 16),
              DashboardSummaryCard(summary: summary),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    key: const Key('dashboard-add-student'),
                    onPressed: () => context.push('/students/add'),
                    icon: const Icon(Icons.person_add_alt_1),
                    label: const Text('Add student'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('dashboard-view-students'),
                    onPressed: () => context.push('/students'),
                    icon: const Icon(Icons.groups_outlined),
                    label: const Text('View students'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('dashboard-mark-attendance'),
                    onPressed: () {
                      final target = _attendanceSectionKey.currentContext;
                      if (target == null) return;
                      Scrollable.ensureVisible(
                        target,
                        duration: const Duration(milliseconds: 250),
                      );
                    },
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Mark attendance'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('dashboard-attendance-history'),
                    onPressed: () => context.push('/attendance-audit'),
                    icon: const Icon(Icons.history),
                    label: const Text('Attendance history'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('dashboard-sms-history'),
                    onPressed: () => context.push('/sms-history'),
                    icon: const Icon(Icons.sms_outlined),
                    label: const Text('SMS alerts'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Mark attendance',
                key: _attendanceSectionKey,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                key: const Key('attendance-assignment'),
                isExpanded: true,
                initialValue: selectedId,
                decoration: const InputDecoration(
                  labelText: 'Class and subject',
                ),
                items: [
                  for (final item in items)
                    DropdownMenuItem(
                      value: item.id,
                      child: Text(
                        item.displayLabel,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value == null) return;
                        setState(() {
                          _assignmentId = value;
                          _editedStatuses.clear();
                          _saveError = null;
                          _lastSaveSummary = null;
                        });
                      },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    key: const Key('attendance-date'),
                    onPressed: _saving ? null : _chooseDate,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text('Date: ${_formatDate(_selectedDate)}'),
                  ),
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<int>(
                      key: const Key('attendance-period'),
                      isExpanded: true,
                      initialValue: _selectedPeriod,
                      decoration: const InputDecoration(
                        labelText: 'Period',
                        isDense: true,
                      ),
                      items: [
                        for (final period in _periods)
                          DropdownMenuItem(
                            value: period,
                            child: Text('Period $period'),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) {
                              if (value == null) return;
                              setState(() {
                                _selectedPeriod = value;
                                _editedStatuses.clear();
                                _saveError = null;
                                _lastSaveSummary = null;
                              });
                            },
                    ),
                  ),
                ],
              ),
              if (_saveError != null) ...[
                const SizedBox(height: 12),
                Material(
                  key: const Key('attendance-save-error'),
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _saveError!,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_lastSaveSummary != null) ...[
                const SizedBox(height: 12),
                Card(
                  key: const Key('attendance-sms-summary'),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(
                          _lastSaveSummary!.smsFailed > 0
                              ? Icons.warning_amber_rounded
                              : Icons.mark_chat_read_outlined,
                          color: _lastSaveSummary!.smsFailed > 0
                              ? Theme.of(context).colorScheme.error
                              : Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _lastSaveSummary!.describe(
                              period: _lastSavedPeriod ?? _selectedPeriod,
                            ),
                          ),
                        ),
                        TextButton(
                          key: const Key('attendance-view-sms'),
                          onPressed: () => context.push('/sms-history'),
                          child: const Text('SMS log'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              roster.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, stackTrace) => _LoadError(
                  message: error.toString(),
                  onRetry: () =>
                      ref.invalidate(attendanceRosterProvider(query)),
                ),
                data: (students) =>
                    _buildRoster(context, assignment, query, students),
              ),
              const SizedBox(height: 28),
              Text(
                'Shortage review',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              shortages.when(
                loading: () => const LinearProgressIndicator(),
                error: (error, stackTrace) => _LoadError(
                  message: error.toString(),
                  onRetry: () =>
                      ref.invalidate(shortageListProvider(assignment.id)),
                ),
                data: (rows) => rows.isEmpty
                    ? const Text(
                        'No students are below the attendance threshold.',
                      )
                    : Column(
                        children: [
                          for (final row in rows)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(row.studentName),
                              subtitle: Text(
                                '${row.rollNumber} · ${row.subjectName} · '
                                '${row.attendedSessions}/${row.eligibleSessions} sessions',
                              ),
                              trailing: Text('${row.percentage}%'),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRoster(
    BuildContext context,
    TeachingAssignment assignment,
    AttendanceRosterQuery query,
    List<AttendanceStudent> students,
  ) {
    if (students.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Text('No active students are enrolled in this class.'),
      );
    }

    var presentCount = 0;
    var absentCount = 0;
    var unmarkedCount = 0;
    var pendingChanges = 0;
    for (final student in students) {
      final effective = _editedStatuses[student.id] ?? student.status;
      if (effective == 'present' || effective == 'late') {
        presentCount++;
      } else if (effective == 'absent') {
        absentCount++;
      } else if (effective == null) {
        unmarkedCount++;
      }
      if (_editedStatuses[student.id] != null &&
          _editedStatuses[student.id] != student.status) {
        pendingChanges++;
      }
    }

    final visibleStudents = _studentFilter.isEmpty
        ? students
        : students
              .where(
                (s) => '${s.fullName} ${s.studentId} ${s.rollNumber}'
                    .toLowerCase()
                    .contains(_studentFilter),
              )
              .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${students.length} active students · Period ${query.period} '
              '(Present: $presentCount · Absent: $absentCount'
              '${unmarkedCount > 0 ? ' · Unmarked: $unmarkedCount' : ''})',
            ),
            TextButton.icon(
              key: const Key('attendance-mark-all-present'),
              onPressed: _saving
                  ? null
                  : () => setState(() {
                      for (final student in visibleStudents) {
                        _editedStatuses[student.id] = 'present';
                      }
                    }),
              icon: const Icon(Icons.done_all, size: 18),
              label: Text(
                _studentFilter.isEmpty
                    ? 'Mark All Present'
                    : 'Mark visible present',
              ),
            ),
            TextButton.icon(
              key: const Key('attendance-mark-all-absent'),
              onPressed: _saving
                  ? null
                  : () => setState(() {
                      for (final student in visibleStudents) {
                        _editedStatuses[student.id] = 'absent';
                      }
                    }),
              icon: const Icon(Icons.person_off_outlined, size: 18),
              label: Text(
                _studentFilter.isEmpty
                    ? 'Mark All Absent'
                    : 'Mark visible absent',
              ),
            ),
          ],
        ),
        if (students.length > 3) ...[
          const SizedBox(height: 8),
          TextField(
            key: const Key('attendance-student-filter'),
            controller: _studentFilterController,
            decoration: InputDecoration(
              labelText: 'Filter roster by student name or reg no.',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              suffixIcon: _studentFilter.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _studentFilterController.clear();
                        setState(() => _studentFilter = '');
                      },
                    ),
            ),
            onChanged: (value) =>
                setState(() => _studentFilter = value.trim().toLowerCase()),
          ),
        ],
        const SizedBox(height: 8),
        if (visibleStudents.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('No enrolled students match this filter.'),
          )
        else
          for (final student in visibleStudents)
            _buildStudentAttendanceCard(context, query, student),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('attendance-save'),
          onPressed: pendingChanges > 0 && !_saving
              ? () => _saveAttendance(assignment, query, students)
              : null,
          icon: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check),
          label: Text(_saving ? 'Saving attendance…' : 'Save attendance'),
        ),
      ],
    );
  }

  Widget _buildStudentAttendanceCard(
    BuildContext context,
    AttendanceRosterQuery query,
    AttendanceStudent student,
  ) {
    final currentStatus = _editedStatuses[student.id] ?? student.status;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        student.fullName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text('Roll ${student.rollNumber} · ${student.studentId}'),
                    ],
                  ),
                ),
                if (student.attendanceRecordId != null)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('Saved (${student.status?.toUpperCase()})'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  key: Key('attendance-present-${student.id}'),
                  label: const Text('PRESENT'),
                  selected: currentStatus == 'present',
                  onSelected: _saving
                      ? null
                      : (_) => setState(
                          () => _editedStatuses[student.id] = 'present',
                        ),
                ),
                ChoiceChip(
                  key: Key('attendance-absent-${student.id}'),
                  label: const Text('ABSENT'),
                  selected: currentStatus == 'absent',
                  onSelected: _saving
                      ? null
                      : (_) => setState(
                          () => _editedStatuses[student.id] = 'absent',
                        ),
                ),
                SizedBox(
                  key: Key(
                    'attendance-status-${student.id}-${query.dateParameter}',
                  ),
                  width: 142,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(
                      'attendance-dd-${student.id}-${query.dateParameter}-'
                      'p${query.period}-${currentStatus ?? 'unset'}',
                    ),
                    isExpanded: true,
                    initialValue: currentStatus,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'present',
                        child: Text('Present'),
                      ),
                      DropdownMenuItem(value: 'absent', child: Text('Absent')),
                      DropdownMenuItem(value: 'late', child: Text('Late')),
                      DropdownMenuItem(
                        value: 'excused',
                        child: Text('Excused'),
                      ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() => _editedStatuses[student.id] = value);
                          },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (date == null) return;
    setState(() {
      _selectedDate = date;
      _editedStatuses.clear();
      _saveError = null;
      _lastSaveSummary = null;
    });
  }

  Future<void> _saveAttendance(
    TeachingAssignment assignment,
    AttendanceRosterQuery query,
    List<AttendanceStudent> students,
  ) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final result = await ref
          .read(attendanceRepositoryProvider)
          .saveAttendance(
            query: query,
            roster: students,
            statuses: {
              for (final student in students)
                if ((_editedStatuses[student.id] ?? student.status) != null)
                  student.id: (_editedStatuses[student.id] ?? student.status)!,
            },
            fetchSmsSummary: true,
          );
      if (!mounted) return;
      setState(() {
        _editedStatuses.clear();
        _lastSaveSummary = result;
        _lastSavedPeriod = query.period;
      });
      ref.invalidate(attendanceRosterProvider(query));
      ref.invalidate(shortageListProvider(assignment.id));
      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(smsNotificationsProvider);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              result.smsTotal == 0
                  ? 'Attendance saved.'
                  : result.describe(period: query.period),
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saveError = error.toString());
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _formatDate(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/${value.year}';
}

class _HealthBanner extends StatelessWidget {
  const _HealthBanner({required this.health});

  final AsyncValue<BackendHealth> health;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: health.when(
        data: (value) => Text('AttendAlert API: ${value.status}'),
        error: (error, stackTrace) => const Text(
          'Unable to reach AttendAlert. Check your connection and try again.',
        ),
        loading: () => const LinearProgressIndicator(),
      ),
    ),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(message),
      TextButton(onPressed: onRetry, child: const Text('Retry')),
    ],
  );
}

class _EmptyAssignments extends StatelessWidget {
  const _EmptyAssignments({required this.health, required this.summary});

  final AsyncValue<BackendHealth> health;
  final AsyncValue<DashboardSummary> summary;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      _HealthBanner(health: health),
      const SizedBox(height: 16),
      DashboardSummaryCard(summary: summary),
      const SizedBox(height: 24),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          FilledButton.icon(
            key: const Key('dashboard-add-student'),
            onPressed: () => GoRouter.of(context).push('/students/add'),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Add student'),
          ),
          OutlinedButton.icon(
            key: const Key('dashboard-view-students'),
            onPressed: () => GoRouter.of(context).push('/students'),
            icon: const Icon(Icons.groups_outlined),
            label: const Text('View students'),
          ),
          OutlinedButton.icon(
            key: const Key('dashboard-class-setup'),
            onPressed: () => GoRouter.of(context).push('/setup'),
            icon: const Icon(Icons.school_outlined),
            label: const Text('Set up classes'),
          ),
          OutlinedButton.icon(
            key: const Key('dashboard-mark-attendance'),
            onPressed: null,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Mark attendance'),
          ),
          OutlinedButton.icon(
            key: const Key('dashboard-attendance-history'),
            onPressed: () => GoRouter.of(context).push('/attendance-audit'),
            icon: const Icon(Icons.history),
            label: const Text('Attendance history'),
          ),
        ],
      ),
      const SizedBox(height: 24),
      const Text('No class-subject offerings are configured yet.'),
      const SizedBox(height: 8),
      Text(
        'Tap "Set up classes" to add your class and subjects before marking attendance.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ],
  );
}
