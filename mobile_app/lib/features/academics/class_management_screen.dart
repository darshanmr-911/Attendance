import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../authentication/data/auth_repository.dart';
import 'class_management_repository.dart';

class ClassManagementScreen extends ConsumerStatefulWidget {
  const ClassManagementScreen({super.key, this.localSetup = false});

  final bool localSetup;

  @override
  ConsumerState<ClassManagementScreen> createState() =>
      _ClassManagementScreenState();
}

class _ClassManagementScreenState extends ConsumerState<ClassManagementScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authenticatedProfileProvider);
    final canManage = widget.localSetup || profile.asData?.value.role == 'hod';
    final classes = canManage
        ? ref.watch(managedClassSectionsProvider)
        : const AsyncValue<List<ManagedClassSection>>.loading();
    return Scaffold(
      appBar: AppBar(title: const Text('Classes and sections')),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              key: const Key('class-add'),
              onPressed: _createClass,
              icon: const Icon(Icons.add),
              label: const Text('Add class'),
            )
          : null,
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            Center(child: Text('Profile unavailable: $error')),
        data: (user) {
          if (!widget.localSetup && user.role != 'hod') {
            return const Center(
              child: Text('Class management is available to HOD users.'),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  key: const Key('class-search'),
                  decoration: const InputDecoration(
                    labelText: 'Search classes',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) =>
                      setState(() => _search = value.trim().toLowerCase()),
                ),
              ),
              Expanded(
                child: classes.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stackTrace) => Center(
                    child: TextButton(
                      onPressed: () =>
                          ref.invalidate(managedClassSectionsProvider),
                      child: Text('Could not load classes. Retry: $error'),
                    ),
                  ),
                  data: (items) {
                    final filtered = items
                        .where(
                          (item) => '${item.name} ${item.section}'
                              .toLowerCase()
                              .contains(_search),
                        )
                        .toList();
                    if (filtered.isEmpty) {
                      return const Center(
                        child: Text('No classes match this search.'),
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(managedClassSectionsProvider),
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          return ListTile(
                            key: Key('class-${item.id}'),
                            leading: CircleAvatar(child: Text(item.section)),
                            title: Text('${item.name} ${item.section}'),
                            subtitle: Text(
                              'Department ${item.departmentId} · semester ${item.semesterId}',
                            ),
                            trailing: Icon(
                              item.isActive
                                  ? Icons.check_circle_outline
                                  : Icons.pause_circle_outline,
                              color: item.isActive ? Colors.green : null,
                            ),
                            onTap: () => _editClass(item),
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

  Future<void> _createClass() async => _showClassForm();

  Future<void> _editClass(ManagedClassSection classSection) async =>
      _showClassForm(classSection: classSection);

  Future<void> _showClassForm({ManagedClassSection? classSection}) async {
    late final ClassSetupOptions options;
    try {
      options = await ref
          .read(classManagementRepositoryProvider)
          .getSetupOptions();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }
    if (!mounted) return;
    if (options.departments.isEmpty ||
        options.years.isEmpty ||
        options.semesters.isEmpty) {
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
      builder: (context) => _ClassFormDialog(
        options: options,
        classSection: classSection,
        onSave: (value) async {
          final repository = ref.read(classManagementRepositoryProvider);
          if (classSection == null) {
            await repository.createClassSection(value);
          } else {
            await repository.updateClassSection(value);
          }
        },
      ),
    );
    if (saved == true) ref.invalidate(managedClassSectionsProvider);
  }
}

class _ClassFormDialog extends StatefulWidget {
  const _ClassFormDialog({
    required this.options,
    required this.onSave,
    this.classSection,
  });

  final ClassSetupOptions options;
  final ManagedClassSection? classSection;
  final Future<void> Function(ManagedClassSection classSection) onSave;

  @override
  State<_ClassFormDialog> createState() => _ClassFormDialogState();
}

class _ClassFormDialogState extends State<_ClassFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.classSection?.name);
  late final _section = TextEditingController(
    text: widget.classSection?.section,
  );
  late final _capacity = TextEditingController(
    text: widget.classSection?.capacity?.toString(),
  );
  int? _departmentId;
  int? _yearId;
  int? _semesterId;
  bool _isActive = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _departmentId =
        widget.classSection?.departmentId ??
        widget.options.departments.first.id;
    _yearId = widget.classSection?.academicYearId ?? _availableYears.first.id;
    _semesterId = widget.classSection?.semesterId ?? _semestersForYear.first.id;
    _isActive = widget.classSection?.isActive ?? true;
  }

  List<SemesterOption> get _semestersForYear => widget.options.semesters
      .where((semester) => semester.academicYearId == _yearId)
      .toList();

  List<YearOption> get _availableYears => widget.options.years
      .where(
        (year) => widget.options.semesters.any(
          (semester) => semester.academicYearId == year.id,
        ),
      )
      .toList();

  @override
  void dispose() {
    _name.dispose();
    _section.dispose();
    _capacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final semesters = _semestersForYear;
    final semesterValue = semesters.any((item) => item.id == _semesterId)
        ? _semesterId
        : (semesters.isEmpty ? null : semesters.first.id);
    return AlertDialog(
      title: Text(widget.classSection == null ? 'Add class' : 'Edit class'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: _departmentId,
                  decoration: const InputDecoration(labelText: 'Department'),
                  items: [
                    for (final item in widget.options.departments)
                      DropdownMenuItem(value: item.id, child: Text(item.label)),
                  ],
                  onChanged: (value) => setState(() => _departmentId = value),
                ),
                DropdownButtonFormField<int>(
                  initialValue: _yearId,
                  decoration: const InputDecoration(labelText: 'Academic year'),
                  items: [
                    for (final item in _availableYears)
                      DropdownMenuItem(value: item.id, child: Text(item.name)),
                  ],
                  onChanged: (value) => setState(() {
                    _yearId = value;
                    final available = _semestersForYear;
                    if (!available.any((item) => item.id == _semesterId)) {
                      _semesterId = available.isEmpty
                          ? null
                          : available.first.id;
                    }
                  }),
                ),
                DropdownButtonFormField<int>(
                  initialValue: semesterValue,
                  decoration: const InputDecoration(labelText: 'Semester'),
                  items: [
                    for (final item in semesters)
                      DropdownMenuItem(value: item.id, child: Text(item.name)),
                  ],
                  validator: (value) =>
                      value == null ? 'Select a semester for this year' : null,
                  onChanged: (value) => setState(() => _semesterId = value),
                ),
                _field(_name, 'Class name'),
                _field(_section, 'Section'),
                TextFormField(
                  controller: _capacity,
                  decoration: const InputDecoration(
                    labelText: 'Capacity (optional)',
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (value) {
                    if (value == null || value.isEmpty) return null;
                    final capacity = int.tryParse(value);
                    return capacity == null || capacity < 1
                        ? 'Enter a positive capacity'
                        : null;
                  },
                ),
                if (widget.classSection != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active class'),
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
  }

  Widget _field(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        validator: (value) =>
            value == null || value.trim().isEmpty ? 'Required' : null,
      );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() ||
        _departmentId == null ||
        _yearId == null ||
        _semesterId == null) {
      return;
    }
    setState(() => _saving = true);
    final old = widget.classSection;
    final classSection = ManagedClassSection(
      id: old?.id ?? 0,
      departmentId: _departmentId!,
      academicYearId: _yearId!,
      semesterId: _semesterId!,
      name: _name.text.trim(),
      section: _section.text.trim(),
      capacity: _capacity.text.isEmpty ? null : int.tryParse(_capacity.text),
      isActive: _isActive,
    );
    try {
      await widget.onSave(classSection);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}
