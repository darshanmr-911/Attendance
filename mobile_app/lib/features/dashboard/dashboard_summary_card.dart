import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
                _Metric(label: 'Students', value: data.students),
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
          ],
        ),
      ),
    ),
  );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Container(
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
  );
}
