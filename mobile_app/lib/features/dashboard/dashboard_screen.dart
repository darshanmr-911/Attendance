import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/theme_mode_controller.dart';
import '../attendance/data/attendance_repository.dart';
import '../authentication/application/auth_controller.dart';
import '../authentication/data/auth_repository.dart';
import 'dashboard_controller.dart';
import 'dashboard_summary_card.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  int? _assignmentId;
  DateTime _selectedDate = DateTime.now();
  final Map<int, String> _editedStatuses = {};
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final assignments = ref.watch(teachingAssignmentsProvider);
    final health = ref.watch(backendHealthProvider);
    final summary = ref.watch(dashboardSummaryProvider);
    final profile = ref.watch(authenticatedProfileProvider);
    final isHod = profile.asData?.value.role == 'hod';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          const ThemeModeAction(),
          PopupMenuButton<String>(
            key: Key(isHod ? 'management-menu' : 'staff-tools-menu'),
            tooltip: 'More',
            onSelected: (path) => context.push(path),
            itemBuilder: (context) {
              final entries = <PopupMenuEntry<String>>[
                const PopupMenuItem(
                  value: '/attendance-audit',
                  child: Text('Attendance history'),
                ),
                const PopupMenuItem(
                  value: '/sms-history',
                  child: Text('Parent SMS history'),
                ),
                const PopupMenuItem(
                  value: '/reports',
                  child: Text('Attendance reports'),
                ),
              ];
              if (isHod) {
                entries
                  ..add(const PopupMenuDivider())
                  ..addAll(const [
                    PopupMenuItem(value: '/students', child: Text('Students')),
                    PopupMenuItem(value: '/teachers', child: Text('Teachers')),
                    PopupMenuItem(value: '/departments', child: Text('Departments')),
                    PopupMenuItem(
                      value: '/classes',
                      child: Text('Classes and sections'),
                    ),
                    PopupMenuItem(
                      value: '/academic-calendar',
                      child: Text('Academic calendar'),
                    ),
                    PopupMenuItem(value: '/subjects', child: Text('Subjects')),
                    PopupMenuItem(
                      value: '/assignments',
                      child: Text('Teaching assignments'),
                    ),
                  ]);
              }
              return entries;
            },
            icon: const Icon(Icons.more_vert),
          ),
          IconButton(
            tooltip: 'Log out',
            onPressed: () async {
              try {
                await ref.read(authControllerProvider.notifier).logout();
              } catch (error) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(error.toString())));
              }
            },
            icon: const Icon(Icons.logout),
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
              Text('Mark attendance', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                key: const Key('attendance-assignment'),
                initialValue: selectedId,
                decoration: const InputDecoration(labelText: 'Class and subject'),
                items: [
                  for (final item in items)
                    DropdownMenuItem(value: item.id, child: Text(item.label)),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _assignmentId = value;
                    _editedStatuses.clear();
                  });
                },
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('attendance-date'),
                  onPressed: _chooseDate,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(_formatDate(_selectedDate)),
                ),
              ),
              const SizedBox(height: 12),
              roster.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, stackTrace) => _LoadError(
                  message: error.toString(),
                  onRetry: () => ref.invalidate(attendanceRosterProvider(query)),
                ),
                data: (students) => _buildRoster(context, assignment, query, students),
              ),
              const SizedBox(height: 28),
              Text('Shortage review', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              shortages.when(
                loading: () => const LinearProgressIndicator(),
                error: (error, stackTrace) => _LoadError(
                  message: error.toString(),
                  onRetry: () => ref.invalidate(shortageListProvider(assignment.id)),
                ),
                data: (rows) => rows.isEmpty
                    ? const Text('No students are below the attendance threshold.')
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
    final complete = students.every(
      (student) => _editedStatuses[student.id] != null || student.status != null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${students.length} active students'),
        const SizedBox(height: 8),
        for (final student in students)
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(student.fullName, style: Theme.of(context).textTheme.titleMedium),
                        Text('Roll ${student.rollNumber} · ${student.studentId}'),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 142,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('attendance-status-${student.id}-${query.dateParameter}'),
                      isExpanded: true,
                      initialValue: _editedStatuses[student.id] ?? student.status,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: const [
                        DropdownMenuItem(value: 'present', child: Text('Present')),
                        DropdownMenuItem(value: 'absent', child: Text('Absent')),
                        DropdownMenuItem(value: 'late', child: Text('Late')),
                        DropdownMenuItem(value: 'excused', child: Text('Excused')),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _editedStatuses[student.id] = value);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('attendance-save'),
          onPressed: complete && !_saving
              ? () => _saveAttendance(assignment, query, students)
              : null,
          icon: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check),
          label: const Text('Save attendance'),
        ),
      ],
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
    });
  }

  Future<void> _saveAttendance(
    TeachingAssignment assignment,
    AttendanceRosterQuery query,
    List<AttendanceStudent> students,
  ) async {
    setState(() => _saving = true);
    try {
      await ref.read(attendanceRepositoryProvider).saveAttendance(
        query: query,
        roster: students,
        statuses: {
          for (final student in students)
            student.id: _editedStatuses[student.id] ?? student.status!,
        },
      );
      if (!mounted) return;
      setState(_editedStatuses.clear);
      ref.invalidate(attendanceRosterProvider(query));
      ref.invalidate(shortageListProvider(assignment.id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Attendance saved.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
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
      Text('No active teaching assignments are available.'),
      const SizedBox(height: 8),
      Text(
        'Ask your HOD to assign a teacher, class, and subject before taking attendance.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ],
  );
}
