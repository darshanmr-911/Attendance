import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../attendance/data/attendance_repository.dart';
import '../authentication/data/auth_repository.dart';
import '../dashboard/dashboard_controller.dart';
import 'class_management_repository.dart';
import 'department_repository.dart';
import 'subject_management_repository.dart';
import 'term_management_repository.dart';

class SubjectManagementScreen extends ConsumerStatefulWidget {
  const SubjectManagementScreen({super.key, this.localSetup = false});

  final bool localSetup;

  @override
  ConsumerState<SubjectManagementScreen> createState() =>
      _SubjectManagementScreenState();
}

class _SubjectManagementScreenState
    extends ConsumerState<SubjectManagementScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    if (widget.localSetup) {
      return _buildScaffold(context, canManage: true);
    }
    final profile = ref.watch(authenticatedProfileProvider);
    final isHod = profile.asData?.value.role == 'hod';
    return Scaffold(
      appBar: AppBar(title: const Text('Subjects')),
      floatingActionButton: isHod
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
          return _buildSubjectsBody(context);
        },
      ),
    );
  }

  Widget _buildScaffold(BuildContext context, {required bool canManage}) =>
      Scaffold(
        appBar: AppBar(title: const Text('Subjects')),
        floatingActionButton: canManage
            ? FloatingActionButton.extended(
                key: const Key('subject-add'),
                onPressed: _create,
                icon: const Icon(Icons.add),
                label: const Text('Add subject'),
              )
            : null,
        body: _buildSubjectsBody(context),
      );

  Widget _buildSubjectsBody(BuildContext context) {
    final subjects = ref.watch(managedSubjectsProvider);
    final departments = ref.watch(departmentsProvider).asData?.value ?? [];
    final semesters = ref.watch(semestersProvider).asData?.value ?? [];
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
            loading: () => const Center(child: CircularProgressIndicator()),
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
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      _search.isEmpty && items.isEmpty
                          ? 'No subjects configured yet. Tap "Add subject" to add one.'
                          : 'No subjects match this search.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: () async => ref.invalidate(managedSubjectsProvider),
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
      final classes = widget.localSetup
          ? (await ref.read(managedClassSectionsProvider.future))
                .where((item) => item.isActive)
                .toList()
          : const <ManagedClassSection>[];
      if (!mounted) return;
      if (widget.localSetup && classes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Create an active class and section first before adding subjects.',
            ),
          ),
        );
        return;
      }
      if (!widget.localSetup && (departments.isEmpty || semesters.isEmpty)) {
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
          classes: classes,
          localSetup: widget.localSetup,
          subject: subject,
          onSave: (value, selectedClassId) async {
            final repository = ref.read(subjectManagementRepositoryProvider);
            final savedSubject = await repository.saveSubject(
              value,
              create: subject == null,
            );
            if (widget.localSetup &&
                selectedClassId != null &&
                savedSubject.isActive &&
                savedSubject.id > 0) {
              await repository.ensureClassOffering(
                classSectionId: selectedClassId,
                subjectId: savedSubject.id,
              );
            }
          },
        ),
      );
      if (saved == true) {
        ref.invalidate(managedSubjectsProvider);
        ref.invalidate(teachingAssignmentsProvider);
        ref.invalidate(dashboardSummaryProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                subject == null ? 'Subject saved.' : 'Subject updated.',
              ),
            ),
          );
        }
      }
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
    required this.classes,
    required this.localSetup,
    required this.onSave,
    this.subject,
  });

  final List<ManagedDepartment> departments;
  final List<ManagedSemester> semesters;
  final List<ManagedClassSection> classes;
  final bool localSetup;
  final ManagedSubject? subject;
  final Future<void> Function(ManagedSubject subject, int? classSectionId)
  onSave;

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
  int? _selectedClassId;
  int? _departmentId;
  int? _semesterId;
  late bool _isActive = widget.subject?.isActive ?? true;
  bool _saving = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    if (widget.localSetup && widget.classes.isNotEmpty) {
      final matchingClass = widget.subject == null
          ? widget.classes.first
          : widget.classes.firstWhere(
              (item) =>
                  item.departmentId == widget.subject!.departmentId &&
                  item.semesterId == widget.subject!.semesterId,
              orElse: () => widget.classes.first,
            );
      _selectedClassId = matchingClass.id;
      _departmentId = matchingClass.departmentId;
      _semesterId = matchingClass.semesterId;
    } else {
      _departmentId =
          widget.subject?.departmentId ??
          (widget.departments.isEmpty ? null : widget.departments.first.id);
      _semesterId =
          widget.subject?.semesterId ??
          (widget.semesters.isEmpty ? null : widget.semesters.first.id);
    }
  }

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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_submitError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Material(
                    key: const Key('subject-form-error'),
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _submitError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.localSetup)
                DropdownButtonFormField<int>(
                  key: const Key('subject-class-dropdown'),
                  initialValue: _selectedClassId,
                  decoration: const InputDecoration(
                    labelText: 'Class and section',
                    helperText:
                        'Links this subject to the class for attendance.',
                  ),
                  items: [
                    for (final item in widget.classes)
                      DropdownMenuItem(
                        value: item.id,
                        child: Text('${item.name} ${item.section}'.trim()),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    final chosen = widget.classes.firstWhere(
                      (item) => item.id == value,
                    );
                    setState(() {
                      _selectedClassId = chosen.id;
                      _departmentId = chosen.departmentId;
                      _semesterId = chosen.semesterId;
                    });
                  },
                )
              else ...[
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
                const SizedBox(height: 10),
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
              ],
              const SizedBox(height: 10),
              _required(_code, 'Subject code'),
              const SizedBox(height: 10),
              _required(_name, 'Subject name'),
              const SizedBox(height: 10),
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
    setState(() => _submitError = null);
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
      await widget.onSave(subject, _selectedClassId);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _submitError = error.toString();
        });
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }
}
