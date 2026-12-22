import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

class AcademicSetupScreen extends StatelessWidget {
  const AcademicSetupScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Class setup')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Set up the academic details required to register students.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 12),
        _SetupStep(
          number: '1',
          title: 'Department',
          subtitle: 'Choose or add your department.',
          onTap: () => context.push('/setup/departments'),
        ),
        _SetupStep(
          number: '2',
          title: 'Academic year and semester',
          subtitle: 'Create the year and semester for this class.',
          onTap: () => context.push('/setup/calendar'),
        ),
        _SetupStep(
          number: '3',
          title: 'Class and section',
          subtitle: 'Create an active class, then return to add students.',
          onTap: () => context.push('/setup/classes'),
        ),
        _SetupStep(
          number: '4',
          title: 'Subjects',
          subtitle: 'Add subjects and link them to your class for attendance.',
          onTap: () => context.push('/setup/subjects'),
        ),
      ],
    ),
  );
}

class _SetupStep extends StatelessWidget {
  const _SetupStep({
    required this.number,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String number;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: CircleAvatar(child: Text(number)),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}
