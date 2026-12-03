import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../authentication/data/auth_repository.dart';
import '../people/teacher_repository.dart';
import 'assignment_management_repository.dart';
import 'class_management_repository.dart';
import 'subject_management_repository.dart';

class AssignmentManagementScreen extends ConsumerWidget {
  const AssignmentManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authenticatedProfileProvider);
    final assignments = profile.asData?.value.role == 'hod'
        ? ref.watch(managedTeachingAssignmentsProvider)
        : const AsyncValue<List<ManagedTeachingAssignment>>.loading();
    final teachers = ref.watch(managedTeachersProvider).asData?.value ?? [];
    final classes = ref.watch(managedClassSectionsProvider).asData?.value ?? [];
    final subjects = ref.watch(managedSubjectsProvider).asData?.value ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Teaching assignments')),
      floatingActionButton: profile.asData?.value.role == 'hod'
          ? FloatingActionButton.extended(
              key: const Key('assignment-add'),
              onPressed: () => _showForm(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Assign teacher'),
            )
          : null,
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            Center(child: Text('Profile unavailable: $error')),
        data: (user) {
          if (user.role != 'hod') {
            return const Center(
              child: Text('Assignment management is available to HOD users.'),
            );
          }
          return assignments.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => Center(
              child: TextButton(
                onPressed: () =>
                    ref.invalidate(managedTeachingAssignmentsProvider),
                child: Text('Could not load assignments. Retry: $error'),
              ),
            ),
            data: (items) => items.isEmpty
                ? const Center(child: Text('No teaching assignments yet.'))
                : RefreshIndicator(
                    onRefresh: () async =>
                        ref.invalidate(managedTeachingAssignmentsProvider),
                    child: ListView(
                      children: [
                        for (final item in items)
                          _AssignmentTile(
                            assignment: item,
                            teacher: _findById(
                              teachers,
                              item.teacherId,
                              (v) => v.id,
                            ),
                            classSection: _findById(
                              classes,
                              item.classId,
                              (v) => v.id,
                            ),
                            subject: _findById(
                              subjects,
                              item.subjectId,
                              (v) => v.id,
                            ),
                            onTap: () => _showForm(context, ref, item),
                          ),
                      ],
                    ),
                  ),
          );
        },
      ),
    );
  }
}

T? _findById<T>(List<T> values, int id, int Function(T) getId) {
  for (final value in values) {
    if (getId(value) == id) return value;
  }
  return null;
}

T? _firstOrNull<T>(Iterable<T> values) {
  final iterator = values.iterator;
  return iterator.moveNext() ? iterator.current : null;
}

class _AssignmentTile extends StatelessWidget {
  const _AssignmentTile({
    required this.assignment,
    required this.onTap,
    this.teacher,
    this.classSection,
    this.subject,
  });

  final ManagedTeachingAssignment assignment;
  final ManagedTeacher? teacher;
  final ManagedClassSection? classSection;
  final ManagedSubject? subject;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final selectedClass = classSection;
    final selectedSubject = subject;
    final classLabel = selectedClass == null
        ? 'Class ${assignment.classId}'
        : '${selectedClass.name} ${selectedClass.section}';
    final subjectLabel = selectedSubject == null
        ? 'Subject ${assignment.subjectId}'
        : '${selectedSubject.code} ${selectedSubject.name}';
    return ListTile(
      key: Key('assignment-${assignment.id}'),
      title: Text(teacher?.fullName ?? 'Teacher ${assignment.teacherId}'),
      subtitle: Text('$classLabel · $subjectLabel'),
      trailing: Icon(
        assignment.isActive
            ? Icons.check_circle_outline
            : Icons.pause_circle_outline,
        color: assignment.isActive ? Colors.green : null,
      ),
      onTap: onTap,
    );
  }
}

Future<void> _showForm(
  BuildContext context,
  WidgetRef ref, [
  ManagedTeachingAssignment? assignment,
]) async {
  try {
    final teachers = await ref.read(managedTeachersProvider.future);
    final classes = await ref.read(managedClassSectionsProvider.future);
    final subjects = await ref.read(managedSubjectsProvider.future);
    if (!context.mounted) return;
    if (teachers.isEmpty || classes.isEmpty || subjects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add active teachers, classes, and subjects first.'),
        ),
      );
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _AssignmentDialog(
        teachers: teachers,
        classes: classes,
        subjects: subjects,
        assignment: assignment,
        onSave: (value) => ref
            .read(assignmentManagementRepositoryProvider)
            .saveAssignment(value, create: assignment == null),
      ),
    );
    if (saved == true) ref.invalidate(managedTeachingAssignmentsProvider);
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(error.toString())));
  }
}

class _AssignmentDialog extends StatefulWidget {
  const _AssignmentDialog({
    required this.teachers,
    required this.classes,
    required this.subjects,
    required this.onSave,
    this.assignment,
  });

  final List<ManagedTeacher> teachers;
  final List<ManagedClassSection> classes;
  final List<ManagedSubject> subjects;
  final ManagedTeachingAssignment? assignment;
  final Future<void> Function(ManagedTeachingAssignment value) onSave;

  @override
  State<_AssignmentDialog> createState() => _AssignmentDialogState();
}

class _AssignmentDialogState extends State<_AssignmentDialog> {
  final _form = GlobalKey<FormState>();
  late int? _classId = widget.assignment?.classId ?? widget.classes.first.id;
  late int? _teacherId =
      widget.assignment?.teacherId ?? _firstOrNull(_teachersForClass)?.id;
  late int? _subjectId =
      widget.assignment?.subjectId ?? _firstOrNull(_subjectsForClass)?.id;
  late bool _isActive = widget.assignment?.isActive ?? true;
  bool _saving = false;

  List<ManagedTeacher> get _teachersForClass {
    if (_classId == null) return [];
    final selectedClass = widget.classes.firstWhere(
      (item) => item.id == _classId,
    );
    return widget.teachers
        .where(
          (item) =>
              item.departmentId == selectedClass.departmentId &&
              (item.isActive || item.id == widget.assignment?.teacherId),
        )
        .toList();
  }

  List<ManagedSubject> get _subjectsForClass {
    if (_classId == null) return [];
    final selectedClass = widget.classes.firstWhere(
      (item) => item.id == _classId,
    );
    return widget.subjects
        .where(
          (item) =>
              item.departmentId == selectedClass.departmentId &&
              item.semesterId == selectedClass.semesterId &&
              (item.isActive || item.id == widget.assignment?.subjectId),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final filteredTeachers = _teachersForClass;
    final filteredSubjects = _subjectsForClass;
    return AlertDialog(
      title: Text(
        widget.assignment == null ? 'Assign teacher' : 'Edit assignment',
      ),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: _classId,
                  decoration: const InputDecoration(
                    labelText: 'Class and section',
                  ),
                  items: [
                    for (final item in widget.classes.where(
                      (item) =>
                          item.isActive ||
                          item.id == widget.assignment?.classId,
                    ))
                      DropdownMenuItem(
                        value: item.id,
                        child: Text('${item.name} ${item.section}'),
                      ),
                  ],
                  validator: (value) => value == null ? 'Select a class' : null,
                  onChanged: (value) => setState(() {
                    _classId = value;
                    _teacherId = _firstOrNull(_teachersForClass)?.id;
                    _subjectId = _firstOrNull(_subjectsForClass)?.id;
                  }),
                ),
                DropdownButtonFormField<int>(
                  initialValue:
                      filteredTeachers.any((item) => item.id == _teacherId)
                      ? _teacherId
                      : _firstOrNull(filteredTeachers)?.id,
                  decoration: const InputDecoration(labelText: 'Teacher'),
                  items: [
                    for (final item in filteredTeachers)
                      DropdownMenuItem(
                        value: item.id,
                        child: Text(item.fullName),
                      ),
                  ],
                  validator: (value) => value == null
                      ? 'No active teacher for this department'
                      : null,
                  onChanged: (value) => setState(() => _teacherId = value),
                ),
                DropdownButtonFormField<int>(
                  initialValue:
                      filteredSubjects.any((item) => item.id == _subjectId)
                      ? _subjectId
                      : _firstOrNull(filteredSubjects)?.id,
                  decoration: const InputDecoration(labelText: 'Subject'),
                  items: [
                    for (final item in filteredSubjects)
                      DropdownMenuItem(
                        value: item.id,
                        child: Text('${item.code} · ${item.name}'),
                      ),
                  ],
                  validator: (value) => value == null
                      ? 'No active subject for this class term'
                      : null,
                  onChanged: (value) => setState(() => _subjectId = value),
                ),
                if (widget.assignment != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active assignment'),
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

  Future<void> _save() async {
    if (!_form.currentState!.validate() ||
        _classId == null ||
        _teacherId == null ||
        _subjectId == null) {
      return;
    }
    setState(() => _saving = true);
    final value = ManagedTeachingAssignment(
      id: widget.assignment?.id ?? 0,
      teacherId: _teacherId!,
      classId: _classId!,
      subjectId: _subjectId!,
      isActive: _isActive,
    );
    try {
      await widget.onSave(value);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}
