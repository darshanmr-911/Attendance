import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../authentication/data/auth_repository.dart';
import 'department_repository.dart';
import 'subject_management_repository.dart';
import 'term_management_repository.dart';

class SubjectManagementScreen extends ConsumerStatefulWidget {
  const SubjectManagementScreen({super.key});

  @override
  ConsumerState<SubjectManagementScreen> createState() =>
      _SubjectManagementScreenState();
}

class _SubjectManagementScreenState
    extends ConsumerState<SubjectManagementScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authenticatedProfileProvider);
    final subjects = profile.asData?.value.role == 'hod'
        ? ref.watch(managedSubjectsProvider)
        : const AsyncValue<List<ManagedSubject>>.loading();
    final departments = ref.watch(departmentsProvider).asData?.value ?? [];
    final semesters = ref.watch(semestersProvider).asData?.value ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Subjects')),
      floatingActionButton: profile.asData?.value.role == 'hod'
          ? FloatingActionButton.extended(
              key: const Key('subject-add'),
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('Add subject'),
            )
          : null,
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            Center(child: Text('Profile unavailable: $error')),
        data: (user) {
          if (user.role != 'hod') {
            return const Center(
              child: Text('Subject management is available to HOD users.'),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  key: const Key('subject-search'),
                  decoration: const InputDecoration(
                    labelText: 'Search subjects',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) =>
                      setState(() => _search = value.trim().toLowerCase()),
                ),
              ),
              Expanded(
                child: subjects.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stackTrace) => Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(managedSubjectsProvider),
                      child: Text('Could not load subjects. Retry: $error'),
                    ),
                  ),
                  data: (items) {
                    final filtered = items.where((subject) {
                      final department = _findDepartment(
                        departments,
                        subject.departmentId,
                      );
                      return '${subject.code} ${subject.name} ${department?.name ?? ''}'
                          .toLowerCase()
                          .contains(_search);
                    }).toList();
                    if (filtered.isEmpty) {
                      return const Center(
                        child: Text('No subjects match this search.'),
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(managedSubjectsProvider),
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final subject = filtered[index];
                          final department = _findDepartment(
                            departments,
                            subject.departmentId,
                          );
                          final semester = _findSemester(
                            semesters,
                            subject.semesterId,
                          );
                          return ListTile(
                            key: Key('subject-${subject.id}'),
                            leading: CircleAvatar(child: Text(subject.code)),
                            title: Text('${subject.code} · ${subject.name}'),
                            subtitle: Text(
                              '${department?.name ?? 'Department ${subject.departmentId}'} · ${semester?.name ?? 'Semester ${subject.semesterId}'} · ${subject.credits} credits',
                            ),
                            trailing: Icon(
                              subject.isActive
                                  ? Icons.check_circle_outline
                                  : Icons.pause_circle_outline,
                              color: subject.isActive ? Colors.green : null,
                            ),
                            onTap: () => _edit(subject),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  ManagedDepartment? _findDepartment(List<ManagedDepartment> items, int id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  ManagedSemester? _findSemester(List<ManagedSemester> items, int id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<void> _create() async => _showForm();

  Future<void> _edit(ManagedSubject subject) async =>
      _showForm(subject: subject);

  Future<void> _showForm({ManagedSubject? subject}) async {
    try {
      final departments = await ref.read(departmentsProvider.future);
      final semesters = await ref.read(semestersProvider.future);
      if (!mounted) return;
      if (departments.isEmpty || semesters.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Create a department, academic year, and semester first.',
            ),
          ),
        );
        return;
      }
      final saved = await showDialog<bool>(
        context: context,
        builder: (context) => _SubjectDialog(
          departments: departments,
          semesters: semesters,
          subject: subject,
          onSave: (value) => ref
              .read(subjectManagementRepositoryProvider)
              .saveSubject(value, create: subject == null),
        ),
      );
      if (saved == true) ref.invalidate(managedSubjectsProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}

class _SubjectDialog extends StatefulWidget {
  const _SubjectDialog({
    required this.departments,
    required this.semesters,
    required this.onSave,
    this.subject,
  });

  final List<ManagedDepartment> departments;
  final List<ManagedSemester> semesters;
  final ManagedSubject? subject;
  final Future<void> Function(ManagedSubject subject) onSave;

  @override
  State<_SubjectDialog> createState() => _SubjectDialogState();
}

class _SubjectDialogState extends State<_SubjectDialog> {
  final _form = GlobalKey<FormState>();
  late final _code = TextEditingController(text: widget.subject?.code);
  late final _name = TextEditingController(text: widget.subject?.name);
  late final _credits = TextEditingController(
    text: widget.subject?.credits.toString() ?? '3',
  );
  late int? _departmentId =
      widget.subject?.departmentId ?? widget.departments.first.id;
  late int? _semesterId =
      widget.subject?.semesterId ?? widget.semesters.first.id;
  late bool _isActive = widget.subject?.isActive ?? true;
  bool _saving = false;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _credits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.subject == null ? 'Add subject' : 'Edit subject'),
    content: SizedBox(
      width: 460,
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: _departmentId,
                decoration: const InputDecoration(labelText: 'Department'),
                items: [
                  for (final item in widget.departments)
                    DropdownMenuItem(
                      value: item.id,
                      child: Text('${item.code} · ${item.name}'),
                    ),
                ],
                onChanged: (value) => setState(() => _departmentId = value),
              ),
              DropdownButtonFormField<int>(
                initialValue: _semesterId,
                decoration: const InputDecoration(labelText: 'Semester'),
                items: [
                  for (final item in widget.semesters)
                    DropdownMenuItem(
                      value: item.id,
                      child: Text(
                        '${item.name} · ${item.academicYearName.isEmpty ? 'Year ${item.academicYearId}' : item.academicYearName}',
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _semesterId = value),
              ),
              _required(_code, 'Subject code'),
              _required(_name, 'Subject name'),
              TextFormField(
                controller: _credits,
                decoration: const InputDecoration(labelText: 'Credits'),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (value) {
                  final credits = int.tryParse(value ?? '');
                  return credits == null || credits < 1
                      ? 'Enter at least one credit'
                      : null;
                },
              ),
              if (widget.subject != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active subject'),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(_saving ? 'Saving…' : 'Save'),
      ),
    ],
  );

  Widget _required(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        validator: (value) =>
            value == null || value.trim().isEmpty ? 'Required' : null,
      );

  Future<void> _save() async {
    if (!_form.currentState!.validate() ||
        _departmentId == null ||
        _semesterId == null) {
      return;
    }
    setState(() => _saving = true);
    final old = widget.subject;
    final subject = ManagedSubject(
      id: old?.id ?? 0,
      departmentId: _departmentId!,
      semesterId: _semesterId!,
      code: _code.text.trim().toUpperCase(),
      name: _name.text.trim(),
      credits: int.parse(_credits.text),
      isActive: _isActive,
    );
    try {
      await widget.onSave(subject);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }
}
