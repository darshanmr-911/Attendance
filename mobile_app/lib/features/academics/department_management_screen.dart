import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../authentication/data/auth_repository.dart';
import 'department_repository.dart';

class DepartmentManagementScreen extends ConsumerStatefulWidget {
  const DepartmentManagementScreen({super.key, this.localSetup = false});

  final bool localSetup;

  @override
  ConsumerState<DepartmentManagementScreen> createState() =>
      _DepartmentManagementScreenState();
}

class _DepartmentManagementScreenState
    extends ConsumerState<DepartmentManagementScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authenticatedProfileProvider);
    final canManage = widget.localSetup || profile.asData?.value.role == 'hod';
    final departments = canManage
        ? ref.watch(departmentsProvider)
        : const AsyncValue<List<ManagedDepartment>>.loading();
    return Scaffold(
      appBar: AppBar(title: const Text('Departments')),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              key: const Key('department-add'),
              onPressed: _createDepartment,
              icon: const Icon(Icons.add),
              label: const Text('Add department'),
            )
          : null,
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            Center(child: Text('Profile unavailable: $error')),
        data: (user) {
          if (!widget.localSetup && user.role != 'hod') {
            return const Center(
              child: Text('Department management is available to HOD users.'),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  key: const Key('department-search'),
                  decoration: const InputDecoration(
                    labelText: 'Search departments',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) =>
                      setState(() => _search = value.trim().toLowerCase()),
                ),
              ),
              Expanded(
                child: departments.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stackTrace) => Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(departmentsProvider),
                      child: Text('Could not load departments. Retry: $error'),
                    ),
                  ),
                  data: (items) {
                    final filtered = items
                        .where(
                          (department) =>
                              '${department.name} ${department.code}'
                                  .toLowerCase()
                                  .contains(_search),
                        )
                        .toList();
                    if (filtered.isEmpty) {
                      return const Center(
                        child: Text('No departments match this search.'),
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(departmentsProvider),
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final department = filtered[index];
                          return ListTile(
                            key: Key('department-${department.id}'),
                            leading: CircleAvatar(child: Text(department.code)),
                            title: Text(department.name),
                            subtitle: Text(
                              department.description.isEmpty
                                  ? department.code
                                  : department.description,
                            ),
                            trailing: Icon(
                              department.isActive
                                  ? Icons.check_circle_outline
                                  : Icons.pause_circle_outline,
                              color: department.isActive ? Colors.green : null,
                            ),
                            onTap: () => _editDepartment(department),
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

  Future<void> _createDepartment() async => _showDepartmentForm();

  Future<void> _editDepartment(ManagedDepartment department) async =>
      _showDepartmentForm(department: department);

  Future<void> _showDepartmentForm({ManagedDepartment? department}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _DepartmentFormDialog(
        department: department,
        onSave: (value) async {
          final repository = ref.read(departmentRepositoryProvider);
          if (department == null) {
            await repository.createDepartment(value);
          } else {
            await repository.updateDepartment(value);
          }
        },
      ),
    );
    if (saved == true) ref.invalidate(departmentsProvider);
  }
}

class _DepartmentFormDialog extends StatefulWidget {
  const _DepartmentFormDialog({required this.onSave, this.department});

  final ManagedDepartment? department;
  final Future<void> Function(ManagedDepartment department) onSave;

  @override
  State<_DepartmentFormDialog> createState() => _DepartmentFormDialogState();
}

class _DepartmentFormDialogState extends State<_DepartmentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.department?.name);
  late final _code = TextEditingController(text: widget.department?.code);
  late final _description = TextEditingController(
    text: widget.department?.description,
  );
  bool _isActive = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _isActive = widget.department?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.department == null ? 'Add department' : 'Edit department',
    ),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(_name, 'Department name'),
            _field(_code, 'Department code'),
            TextFormField(
              controller: _description,
              decoration: const InputDecoration(labelText: 'Description'),
              minLines: 2,
              maxLines: 4,
            ),
            if (widget.department != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active department'),
                value: _isActive,
                onChanged: (value) => setState(() => _isActive = value),
              ),
          ],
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

  Widget _field(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        validator: (value) =>
            value == null || value.trim().isEmpty ? 'Required' : null,
      );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final old = widget.department;
    final department = ManagedDepartment(
      id: old?.id ?? 0,
      name: _name.text.trim(),
      code: _code.text.trim().toUpperCase(),
      description: _description.text.trim(),
      isActive: _isActive,
    );
    try {
      await widget.onSave(department);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}
