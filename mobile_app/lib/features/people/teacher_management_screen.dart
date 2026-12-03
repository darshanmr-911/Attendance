import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../authentication/data/auth_repository.dart';
import 'teacher_repository.dart';

class TeacherManagementScreen extends ConsumerStatefulWidget {
  const TeacherManagementScreen({super.key});

  @override
  ConsumerState<TeacherManagementScreen> createState() =>
      _TeacherManagementScreenState();
}

class _TeacherManagementScreenState
    extends ConsumerState<TeacherManagementScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authenticatedProfileProvider);
    final teachers = profile.asData?.value.role == 'hod'
        ? ref.watch(managedTeachersProvider)
        : const AsyncValue<List<ManagedTeacher>>.loading();
    return Scaffold(
      appBar: AppBar(title: const Text('Teachers')),
      floatingActionButton: profile.asData?.value.role == 'hod'
          ? FloatingActionButton.extended(
              key: const Key('teacher-add'),
              onPressed: _createTeacher,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Add teacher'),
            )
          : null,
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            Center(child: Text('Profile unavailable: $error')),
        data: (user) {
          if (user.role != 'hod') {
            return const Center(
              child: Text('Teacher management is available to HOD users.'),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  key: const Key('teacher-search'),
                  decoration: const InputDecoration(
                    labelText: 'Search teachers',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) =>
                      setState(() => _search = value.trim().toLowerCase()),
                ),
              ),
              Expanded(
                child: teachers.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stackTrace) => Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(managedTeachersProvider),
                      child: Text('Could not load teachers. Retry: $error'),
                    ),
                  ),
                  data: (items) {
                    final filtered = items
                        .where(
                          (teacher) =>
                              '${teacher.fullName} ${teacher.email} ${teacher.employeeId}'
                                  .toLowerCase()
                                  .contains(_search),
                        )
                        .toList();
                    if (filtered.isEmpty) {
                      return const Center(
                        child: Text('No teachers match this search.'),
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(managedTeachersProvider),
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final teacher = filtered[index];
                          return ListTile(
                            key: Key('teacher-${teacher.id}'),
                            leading: CircleAvatar(
                              child: Text(
                                teacher.fullName.isEmpty
                                    ? '?'
                                    : teacher.fullName[0],
                              ),
                            ),
                            title: Text(teacher.fullName),
                            subtitle: Text(
                              '${teacher.employeeId} · ${teacher.email}',
                            ),
                            trailing: Icon(
                              teacher.isActive
                                  ? Icons.check_circle_outline
                                  : Icons.pause_circle_outline,
                              color: teacher.isActive ? Colors.green : null,
                            ),
                            onTap: () => _editTeacher(teacher),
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

  Future<void> _createTeacher() async => _showTeacherForm();

  Future<void> _editTeacher(ManagedTeacher teacher) async =>
      _showTeacherForm(teacher: teacher);

  Future<void> _showTeacherForm({ManagedTeacher? teacher}) async {
    late final List<ManagedDepartment> departments;
    try {
      departments = await ref.read(teacherRepositoryProvider).getDepartments();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }
    if (!mounted) return;
    if (departments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create an active department before adding teachers.'),
        ),
      );
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _TeacherFormDialog(
        departments: departments,
        teacher: teacher,
        onSave: (value, password) async {
          final repository = ref.read(teacherRepositoryProvider);
          if (teacher == null) {
            await repository.createTeacher(value, password);
          } else {
            await repository.updateTeacher(value, password: password);
          }
        },
      ),
    );
    if (saved == true) ref.invalidate(managedTeachersProvider);
  }
}

class _TeacherFormDialog extends StatefulWidget {
  const _TeacherFormDialog({
    required this.departments,
    required this.onSave,
    this.teacher,
  });

  final List<ManagedDepartment> departments;
  final ManagedTeacher? teacher;
  final Future<void> Function(ManagedTeacher teacher, String password) onSave;

  @override
  State<_TeacherFormDialog> createState() => _TeacherFormDialogState();
}

class _TeacherFormDialogState extends State<_TeacherFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.teacher?.fullName);
  late final _email = TextEditingController(text: widget.teacher?.email);
  late final _employeeId = TextEditingController(
    text: widget.teacher?.employeeId,
  );
  late final _phone = TextEditingController(text: widget.teacher?.phone);
  final _password = TextEditingController();
  int? _departmentId;
  bool _isActive = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _departmentId = widget.teacher?.departmentId ?? widget.departments.first.id;
    _isActive = widget.teacher?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _employeeId.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.teacher == null ? 'Add teacher' : 'Edit teacher'),
    content: SizedBox(
      width: 480,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(_name, 'Full name'),
              _field(_email, 'Email'),
              DropdownButtonFormField<int>(
                initialValue: _departmentId,
                decoration: const InputDecoration(labelText: 'Department'),
                items: [
                  for (final item in widget.departments)
                    DropdownMenuItem(value: item.id, child: Text(item.name)),
                ],
                onChanged: (value) => setState(() => _departmentId = value),
              ),
              _field(_employeeId, 'Employee ID'),
              _field(_phone, 'Phone', required: false),
              _field(
                _password,
                widget.teacher == null ? 'Password' : 'New password (optional)',
                required: widget.teacher == null,
                obscure: true,
              ),
              if (widget.teacher != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active teacher'),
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

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = true,
    bool obscure = false,
  }) => TextFormField(
    controller: controller,
    obscureText: obscure,
    decoration: InputDecoration(labelText: label),
    validator: required
        ? (value) => value == null || value.trim().isEmpty ? 'Required' : null
        : null,
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _departmentId == null) return;
    setState(() => _saving = true);
    final old = widget.teacher;
    final teacher = ManagedTeacher(
      id: old?.id ?? 0,
      fullName: _name.text.trim(),
      email: _email.text.trim(),
      departmentId: _departmentId!,
      employeeId: _employeeId.text.trim(),
      phone: _phone.text.trim(),
      isActive: _isActive,
    );
    try {
      await widget.onSave(teacher, _password.text);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}
