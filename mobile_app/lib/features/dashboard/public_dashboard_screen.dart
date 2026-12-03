import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/shared/widgets/brand_mark.dart';
import '../../core/theme/theme_mode_controller.dart';

class PublicDashboardScreen extends StatelessWidget {
  const PublicDashboardScreen({super.key});

  static const _statistics = [
    _DemoStatistic('Students', '1,240', Icons.school_outlined),
    _DemoStatistic('Teachers', '68', Icons.person_outline),
    _DemoStatistic('Classes', '42', Icons.meeting_room_outlined),
    _DemoStatistic('Today present', '92%', Icons.fact_check_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 440;
    return Scaffold(
      appBar: AppBar(
        title: compact ? const Text('AttendAlert') : const BrandMark(),
        actions: [
          const ThemeModeAction(),
          if (compact)
            IconButton(
              key: const Key('public-dashboard-login'),
              tooltip: 'Staff sign in',
              onPressed: () => context.go('/login'),
              icon: const Icon(Icons.login),
            )
          else
            TextButton.icon(
              key: const Key('public-dashboard-login'),
              onPressed: () => context.go('/login'),
              icon: const Icon(Icons.login),
              label: const Text('Staff sign in'),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('College attendance, at a glance',
                        style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: 8),
                    Text(
                      'AttendAlert helps staff record attendance and review academic trends in one secure workspace.',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 16),
                    Chip(
                      avatar: const Icon(Icons.info_outline, size: 18),
                      label: const Text('Illustrative demo data'),
                      backgroundColor: colors.surface,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 760
                      ? 4
                      : constraints.maxWidth >= 480
                          ? 2
                          : 1;
                  final cardWidth = (constraints.maxWidth - 16 * (columns - 1)) /
                      columns;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      for (final item in _statistics)
                        SizedBox(
                          width: cardWidth,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Row(
                                children: [
                                  Icon(item.icon, color: colors.primary),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(item.value,
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineSmall),
                                        Text(item.label),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Recent activity',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      const ListTile(
                        leading: Icon(Icons.check_circle_outline),
                        title: Text('Morning attendance recorded'),
                        subtitle: Text('Demo activity · Today, 9:15 AM'),
                      ),
                      const ListTile(
                        leading: Icon(Icons.notifications_outlined),
                        title: Text('Attendance trend updated'),
                        subtitle: Text('Demo activity · Today, 8:30 AM'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Public preview contains sample figures only. Sign in to access authorized staff tools. Student names, contact details, and individual attendance records are never shown here.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DemoStatistic {
  const _DemoStatistic(this.label, this.value, this.icon);

  final String label;
  final String value;
  final IconData icon;
}
