import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../authentication/data/auth_repository.dart';
import 'student_repository.dart';

class StudentManagementScreen extends ConsumerStatefulWidget {
  const StudentManagementScreen({super.key});

  @override
  ConsumerState<StudentManagementScreen> createState() =>
      _StudentManagementScreenState();
}

class _StudentManagementScreenState
    extends ConsumerState<StudentManagementScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authenticatedProfileProvider);
    final students = profile.asData?.value.role == 'hod'
        ? ref.watch(managedStudentsProvider)
        : const AsyncValue<List<ManagedStudent>>.loading();
    return Scaffold(
      appBar: AppBar(title: const Text('Students')),
      floatingActionButton: profile.asData?.value.role == 'hod'
          ? FloatingActionButton.extended(
              key: const Key('student-add'),
              onPressed: _createStudent,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Add student'),
            )
          : null,
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            Center(child: Text('Profile unavailable: $error')),
        data: (user) {
          if (user.role != 'hod') {
            return const Center(
              child: Text('Student management is available to HOD users.'),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  key: const Key('student-search'),
                  decoration: const InputDecoration(
                    labelText: 'Search students',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) =>
                      setState(() => _search = value.trim().toLowerCase()),
                ),
              ),
              Expanded(
                child: students.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stackTrace) => Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(managedStudentsProvider),
                      child: Text('Could not load students. Retry: $error'),
                    ),
                  ),
                  data: (items) {
                    final filtered = items
                        .where(
                          (student) =>
                              '${student.fullName} ${student.studentId} ${student.rollNumber}'
                                  .toLowerCase()
                                  .contains(_search),
                        )
                        .toList();
                    if (filtered.isEmpty) {
                      return const Center(
                        child: Text('No students match this search.'),
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(managedStudentsProvider),
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final student = filtered[index];
                          return ListTile(
                            key: Key('student-${student.id}'),
                            leading: CircleAvatar(
                              child: Text(student.rollNumber),
                            ),
                            title: Text(student.fullName),
                            subtitle: Text(
                              '${student.studentId} · class ${student.classSectionId}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  student.isActive
                                      ? Icons.check_circle_outline
                                      : Icons.pause_circle_outline,
                                  color: student.isActive ? Colors.green : null,
                                ),
                                IconButton(
                                  key: Key('student-details-${student.id}'),
                                  tooltip: 'Student details',
                                  icon: const Icon(Icons.info_outline),
                                  onPressed: () => _showStudentDetails(student),
                                ),
                              ],
                            ),
                            onTap: () => _editStudent(student),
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

  Future<void> _createStudent() async => _showStudentForm();

  Future<void> _editStudent(ManagedStudent student) async =>
      _showStudentForm(student: student);

  Future<void> _showStudentDetails(ManagedStudent student) async {
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(student.fullName),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detail('USN / register number', student.studentId),
              _detail('Roll number', student.rollNumber),
              _detail('Class', 'Class ${student.classSectionId}'),
              _detail('Email', student.email),
              _detail('Phone', student.phone),
              _detail('Guardian', student.guardianName),
              _detail('Guardian phone', student.guardianPhone),
              _detail('Status', student.isActive ? 'Active' : 'Inactive'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          if (student.isActive)
            TextButton(
              key: const Key('student-deactivate'),
              onPressed: () => Navigator.pop(context, 'deactivate'),
              child: const Text('Deactivate'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'edit'),
            child: const Text('Edit'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      await _editStudent(student);
    } else if (action == 'deactivate') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Deactivate student?'),
          content: Text(
            '${student.fullName} will no longer be available for new attendance records.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm-student-deactivation'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Deactivate'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await ref
            .read(studentRepositoryProvider)
            .updateStudent(
              ManagedStudent(
                id: student.id,
                studentId: student.studentId,
                classSectionId: student.classSectionId,
                rollNumber: student.rollNumber,
                fullName: student.fullName,
                email: student.email,
                phone: student.phone,
                guardianName: student.guardianName,
                guardianPhone: student.guardianPhone,
                isActive: false,
              ),
            );
        ref.invalidate(managedStudentsProvider);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.toString())));
        }
      }
    }
  }

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text('$label: ${value.isEmpty ? '—' : value}'),
  );

  Future<void> _showStudentForm({ManagedStudent? student}) async {
    late final List<ManagedClass> classes;
    try {
      classes = await ref.read(studentRepositoryProvider).getClasses();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }
    if (!mounted) return;
    if (classes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create an active class before adding students.'),
        ),
      );
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _StudentFormDialog(
        classes: classes,
        student: student,
        onSave: (value) async {
          final repository = ref.read(studentRepositoryProvider);
          if (student == null) {
            await repository.createStudent(value);
          } else {
            await repository.updateStudent(value);
          }
        },
      ),
    );
    if (saved == true) {
      ref.invalidate(managedStudentsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(student == null ? 'Student saved.' : 'Student updated.'),
          ),
        );
      }
    }
  }
}

class _StudentFormDialog extends StatefulWidget {
  const _StudentFormDialog({
    required this.classes,
    required this.onSave,
    this.student,
  });

  final List<ManagedClass> classes;
  final ManagedStudent? student;
  final Future<void> Function(ManagedStudent student) onSave;

  @override
  State<_StudentFormDialog> createState() => _StudentFormDialogState();
}

class _StudentFormDialogState extends State<_StudentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _studentId = TextEditingController(
    text: widget.student?.studentId,
  );
  late final _rollNumber = TextEditingController(
    text: widget.student?.rollNumber,
  );
  late final _fullName = TextEditingController(text: widget.student?.fullName);
  late final _email = TextEditingController(text: widget.student?.email);
  late final _phone = TextEditingController(text: widget.student?.phone);
  late final _guardianName = TextEditingController(
    text: widget.student?.guardianName,
  );
  late final _guardianPhone = TextEditingController(
    text: widget.student?.guardianPhone,
  );
  int? _classId;
  bool _isActive = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _classId = widget.student?.classSectionId ?? widget.classes.first.id;
    _isActive = widget.student?.isActive ?? true;
  }

  @override
  void dispose() {
    _studentId.dispose();
    _rollNumber.dispose();
    _fullName.dispose();
    _email.dispose();
    _phone.dispose();
    _guardianName.dispose();
    _guardianPhone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.student == null ? 'Add student' : 'Edit student'),
    content: SizedBox(
      width: 480,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(_studentId, 'USN / Register number'),
              DropdownButtonFormField<int>(
                initialValue: _classId,
                decoration: const InputDecoration(
                  labelText: 'Department · Year · Semester · Section',
                  helperText: 'Choose the student’s department and class details.',
                ),
                items: [
                  for (final item in widget.classes)
                    DropdownMenuItem(
                      value: item.id,
                      child: SizedBox(
                        width: 340,
                        child: Text(item.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _classId = value),
              ),
              _field(_rollNumber, 'Roll number'),
              _field(_fullName, 'Student full name'),
              _field(_email, 'Email', required: false),
              _field(_phone, 'Student phone number', required: false, phone: true),
              _field(_guardianName, 'Parent/Guardian name', required: false),
              _field(
                _guardianPhone,
                'Parent/Guardian phone number',
                required: false,
                phone: true,
              ),
              if (widget.student != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active student'),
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
        child: Text(_saving ? 'Saving…' : 'Save Student'),
      ),
    ],
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = true,
    bool phone = false,
  }) => TextFormField(
    controller: controller,
    keyboardType: phone ? TextInputType.phone : TextInputType.text,
    decoration: InputDecoration(
      labelText: label,
      helperText: phone
          ? 'Use international format, for example +919876543210.'
          : null,
    ),
    validator: (value) {
      final input = value?.trim() ?? '';
      if (required && input.isEmpty) return 'Required';
      if (phone &&
          input.isNotEmpty &&
          !RegExp(r'^\+[1-9]\d{7,14}$')
              .hasMatch(input.replaceAll(RegExp(r'[\s().-]'), ''))) {
        return 'Enter a valid international phone number';
      }
      return null;
    },
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _classId == null) return;
    setState(() => _saving = true);
    final old = widget.student;
    final student = ManagedStudent(
      id: old?.id ?? 0,
      studentId: _studentId.text.trim(),
      classSectionId: _classId!,
      rollNumber: _rollNumber.text.trim(),
      fullName: _fullName.text.trim(),
      email: _email.text.trim(),
      phone: _phone.text.trim(),
      guardianName: _guardianName.text.trim(),
      guardianPhone: _guardianPhone.text.trim(),
      isActive: _isActive,
    );
    try {
      await widget.onSave(student);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}
