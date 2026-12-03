import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../authentication/application/auth_controller.dart';
import 'dashboard_controller.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backendHealth = ref.watch(backendHealthProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Log out',
            onPressed: () async {
              try {
                await ref.read(authControllerProvider.notifier).logout();
              } catch (error) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(error.toString())));
              }
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              backendHealth.when(
                data: (health) => Text('AttendAlert API: ${health.status}'),
                error: (error, stackTrace) => const Text(
                  'Unable to reach AttendAlert. Check your connection and try again.',
                  textAlign: TextAlign.center,
                ),
                loading: () => const CircularProgressIndicator(),
              ),
              const SizedBox(height: 8),
              const Text(
                'Attendance entry and shortage review will appear here.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
