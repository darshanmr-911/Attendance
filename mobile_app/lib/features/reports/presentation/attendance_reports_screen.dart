import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/attendance_report_repository.dart';

class AttendanceReportsScreen extends ConsumerStatefulWidget {
  const AttendanceReportsScreen({super.key});

  @override
  ConsumerState<AttendanceReportsScreen> createState() =>
      _AttendanceReportsScreenState();
}

class _AttendanceReportsScreenState
    extends ConsumerState<AttendanceReportsScreen> {
  static const _groupings = {
    'day': 'Daily',
    'month': 'Monthly',
    'student': 'By student',
    'subject': 'By subject',
    'class': 'By class',
    'department': 'By department',
  };

  String _groupBy = 'day';
  DateTime? _dateFrom;
  DateTime? _dateTo;
  List<Map<String, dynamic>>? _rows;
  bool _loading = false;
  bool _exporting = false;
  Object? _error;

  Future<void> _loadReport() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ref
          .read(attendanceReportRepositoryProvider)
          .getSummary(
            groupBy: _groupBy,
            dateFrom: _dateFrom,
            dateTo: _dateTo,
          );
      if (!mounted) return;
      setState(() {
        _rows = rows;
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

  Future<void> _copyCsv() async {
    setState(() {
      _exporting = true;
      _error = null;
    });
    try {
      final csv = await ref
          .read(attendanceReportRepositoryProvider)
          .getCsv(dateFrom: _dateFrom, dateTo: _dateTo);
      await Clipboard.setData(ClipboardData(text: csv));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Filtered CSV copied to clipboard.')),
        );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _shareExport(String format) async {
    setState(() {
      _exporting = true;
      _error = null;
    });
    try {
      final file = await ref
          .read(attendanceReportRepositoryProvider)
          .getFileExport(
            format: format,
            dateFrom: _dateFrom,
            dateTo: _dateTo,
          );
      await ref.read(reportFileSharerProvider).share(file);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Opened the share sheet for ${format.toUpperCase()} export.')),
        );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _chooseDate({required bool start}) async {
    final now = DateTime.now();
    final selected = start ? _dateFrom : _dateTo;
    final value = await showDatePicker(
      context: context,
      initialDate: selected ?? now,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (value == null) return;
    setState(() {
      if (start) {
        _dateFrom = value;
      } else {
        _dateTo = value;
      }
      _rows = null;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Attendance reports')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        DropdownButtonFormField<String>(
          key: const Key('report-group-by'),
          initialValue: _groupBy,
          decoration: const InputDecoration(labelText: 'Group report by'),
          items: [
            for (final entry in _groupings.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              _groupBy = value;
              _rows = null;
            });
          },
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('report-date-from'),
              onPressed: () => _chooseDate(start: true),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('From: ${_formatDate(_dateFrom)}'),
            ),
            OutlinedButton.icon(
              key: const Key('report-date-to'),
              onPressed: () => _chooseDate(start: false),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('To: ${_formatDate(_dateTo)}'),
            ),
            if (_dateFrom != null || _dateTo != null)
              TextButton(
                onPressed: () => setState(() {
                  _dateFrom = null;
                  _dateTo = null;
                  _rows = null;
                }),
                child: const Text('Clear dates'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: const Key('report-run'),
                onPressed: _loading ? null : _loadReport,
                icon: const Icon(Icons.assessment_outlined),
                label: const Text('Run report'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              key: const Key('report-export-csv'),
              tooltip: 'Copy filtered CSV',
              onPressed: _exporting || _loading ? null : _copyCsv,
              icon: _exporting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.copy_all_outlined),
            ),
            PopupMenuButton<String>(
              key: const Key('report-export-menu'),
              tooltip: 'Share report file',
              enabled: !_exporting && !_loading,
              onSelected: _shareExport,
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'xlsx', child: Text('Share XLSX')),
                PopupMenuItem(value: 'pdf', child: Text('Share PDF')),
              ],
              icon: const Icon(Icons.ios_share_outlined),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text('Could not load the report: $_error'),
        ],
        if (_loading) ...[
          const SizedBox(height: 16),
          const LinearProgressIndicator(),
        ],
        if (_rows case final rows?) ...[
          const SizedBox(height: 20),
          Text(
            '${_groupings[_groupBy]} report · ${rows.length} groups',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text('No attendance records match these filters.')),
            )
          else
            for (final row in rows) _ReportRow(groupBy: _groupBy, row: row),
        ],
      ],
    ),
  );

  static String _formatDate(DateTime? value) {
    if (value == null) return 'Any';
    return '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({required this.groupBy, required this.row});

  final String groupBy;
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final title = switch (groupBy) {
      'day' => row['day']?.toString() ?? '',
      'month' => row['month']?.toString() ?? '',
      'student' => '${row['student_name'] ?? 'Student'} · ${row['student_id'] ?? ''}',
      'subject' => '${row['subject_code'] ?? ''} · ${row['subject_name'] ?? ''}',
      'class' => '${row['class_name'] ?? ''} ${row['section'] ?? ''}'.trim(),
      'department' => '${row['department_code'] ?? ''} · ${row['department_name'] ?? ''}',
      _ => 'Attendance',
    };
    final percentage = row['attendance_percentage'];
    final subtitle = 'Present ${row['present'] ?? 0} · Late ${row['late'] ?? 0} · '
        'Absent ${row['absent'] ?? 0} · Excused ${row['excused'] ?? 0}';
    return ListTile(
      key: ObjectKey(row),
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('${row['total'] ?? 0}'),
          Text(percentage == null ? 'No records' : '$percentage%'),
        ],
      ),
      isThreeLine: true,
    );
  }
}
