import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'dashboard_controller.dart';

class DashboardSummaryCard extends StatelessWidget {
  const DashboardSummaryCard({required this.summary, super.key});

  final AsyncValue<DashboardSummary> summary;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: summary.when(
        loading: () => const LinearProgressIndicator(),
        error: (error, stackTrace) => Row(
          children: [
            const Icon(Icons.info_outline),
            const SizedBox(width: 8),
            Expanded(child: Text('Dashboard summary unavailable: $error')),
          ],
        ),
        data: (data) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              data.isHod ? 'College overview' : 'Your classes',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _Metric(
                  label: 'Students',
                  value: data.students,
                  onTap: data.isHod ? () => context.push('/students') : null,
                ),
                _Metric(label: 'Teachers', value: data.teachers),
                _Metric(label: 'Classes', value: data.classes),
                _Metric(label: 'Subjects', value: data.subjects),
                _Metric(label: 'Shortages', value: data.shortageCount),
              ],
            ),
            const Divider(height: 24),
            Text('Today: ${data.attendancePercentage ?? 'No records'} attendance'),
            const SizedBox(height: 4),
            Text('Present ${data.present} · Late ${data.late} · Absent ${data.absent}'),
            if (data.monthlyActivity.isNotEmpty) ...[
              const Divider(height: 24),
              Text(
                'Attendance trend · 12 months',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              _MonthlyTrend(months: data.monthlyActivity),
            ],
          ],
        ),
      ),
    ),
  );
}

class _MonthlyTrend extends StatelessWidget {
  const _MonthlyTrend({required this.months});

  final List<DashboardMonthSummary> months;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final mutedColor = Theme.of(context).colorScheme.surfaceContainerHighest;
    return SizedBox(
      height: 112,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final month in months)
            Expanded(
              child: Tooltip(
                message: _tooltipText(month),
                child: Semantics(
                  label: _tooltipText(month),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              heightFactor: _percentage(month),
                              child: Container(
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: month.attendancePercentage == null
                                      ? mutedColor
                                      : color,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _monthLabel(month.month),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  double _percentage(DashboardMonthSummary month) {
    final value = double.tryParse(month.attendancePercentage ?? '') ?? 0;
    return (value.clamp(0, 100) / 100).toDouble();
  }

  String _tooltipText(DashboardMonthSummary month) {
    final label = _monthLabel(month.month, year: true);
    final percent = month.attendancePercentage ?? 'No records';
    return '$label: $percent attendance · ${month.present} present, '
        '${month.late} late, ${month.absent} absent';
  }

  String _monthLabel(DateTime month, {bool year = false}) {
    const names = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return year
        ? '${names[month.month - 1]} ${month.year}'
        : names[month.month - 1];
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.onTap});

  final String label;
  final int value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    key: onTap == null ? null : const Key('dashboard-students'),
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Container(
      constraints: const BoxConstraints(minWidth: 84),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$value', style: Theme.of(context).textTheme.titleMedium),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ],
      ),
    ),
  );
}
