import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../attendance/data/attendance_repository.dart';
import '../dashboard/dashboard_controller.dart';
import 'student_repository.dart';

class StudentManagementScreen extends ConsumerStatefulWidget {
  const StudentManagementScreen({super.key, this.startInCreateMode = false});

  final bool startInCreateMode;

  @override
  ConsumerState<StudentManagementScreen> createState() =>
      _StudentManagementScreenState();
}

class _StudentManagementScreenState
    extends ConsumerState<StudentManagementScreen> {
  final _searchController = TextEditingController();
  String _search = '';

  @override
  void initState() {
    super.initState();
    if (widget.startInCreateMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _createStudent());
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshStudents() {
    ref.invalidate(managedStudentsProvider);
    ref.invalidate(dashboardSummaryProvider);
    ref.invalidate(attendanceRosterProvider);
  }

  @override
  Widget build(BuildContext context) {
    final students = ref.watch(managedStudentsProvider(_search));
    return Scaffold(
      appBar: AppBar(title: const Text('Students')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('student-add'),
        onPressed: _createStudent,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add student'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              key: const Key('student-search'),
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Search by name, USN or roll number',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.isEmpty
                    ? null
                    : IconButton(
                        key: const Key('student-search-clear'),
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _search = '');
                        },
                      ),
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) =>
                  setState(() => _search = value.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: students.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Could not load students: $error',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () =>
                            ref.invalidate(managedStudentsProvider(_search)),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (items) {
                final activeItems = items
                    .where((student) => student.isActive)
                    .toList();
                final filtered = activeItems
                    .where(
                      (student) =>
                          '${student.fullName} ${student.studentId} ${student.rollNumber}'
                              .toLowerCase()
                              .contains(_search),
                    )
                    .toList();
                if (filtered.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: () async =>
                        ref.invalidate(managedStudentsProvider(_search)),
                    child: ListView(
                      children: [
                        const SizedBox(height: 140),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Text(
                              _search.isEmpty
                                  ? 'No students registered yet. Tap "Add student" to register one.'
                                  : 'No students match this search.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(managedStudentsProvider(_search)),
                  child: ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final student = filtered[index];
                      final guardianCount = student.effectiveGuardians.length;
                      final guardianLabel = guardianCount == 0
                          ? 'No guardian'
                          : guardianCount == 1
                          ? '1 guardian'
                          : '$guardianCount guardians';
                      return ListTile(
                        key: Key('student-${student.id}'),
                        leading: CircleAvatar(child: Text(student.rollNumber)),
                        title: Text(student.fullName),
                        subtitle: Text(
                          '${student.studentId} · Roll ${student.rollNumber} · $guardianLabel',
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
      ),
    );
  }

  Future<void> _createStudent() async => _showStudentForm();

  Future<void> _editStudent(ManagedStudent student) async =>
      _showStudentForm(student: student);

  Future<void> _showStudentDetails(ManagedStudent student) async {
    final guardians = student.effectiveGuardians;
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
              _detail(
                'Guardian',
                guardians.isNotEmpty
                    ? guardians.first.name
                    : student.guardianName,
              ),
              _detail(
                'Guardian phone',
                guardians.isNotEmpty
                    ? guardians.first.phone
                    : student.guardianPhone,
              ),
              if (guardians.length > 1)
                for (var index = 1; index < guardians.length; index++)
                  _detail(
                    guardians[index].relationship.isEmpty
                        ? 'Guardian ${index + 1}'
                        : 'Guardian ${index + 1} (${guardians[index].relationship})',
                    '${guardians[index].name} · ${guardians[index].phone}',
                  )
              else if (student.additionalGuardianPhone.isNotEmpty)
                _detail(
                  'Additional guardian phone',
                  student.additionalGuardianPhone,
                ),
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
              key: const Key('student-delete'),
              onPressed: () => Navigator.pop(context, 'delete'),
              child: const Text('Delete'),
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
    } else if (action == 'delete') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete student?'),
          content: Text(
            '${student.fullName} will be removed from active lists. Existing attendance history will be preserved.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm-student-delete'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await ref.read(studentRepositoryProvider).deleteStudent(student.id);
        _refreshStudents();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Student removed. Attendance history was preserved.',
              ),
            ),
          );
        }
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
    var classes = <ManagedClass>[];
    try {
      classes = (await ref.read(studentRepositoryProvider).getClasses())
          .where((classSection) => classSection.isActive)
          .toList();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }
    if (!mounted) return;
    if (classes.isEmpty) {
      final shouldSetup = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('No active class yet'),
          content: const Text(
            'Set up a department, academic year, semester, and class before adding students.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              key: const Key('student-setup-classes'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Set up classes'),
            ),
          ],
        ),
      );
      if (shouldSetup != true || !mounted) return;
      await context.push<void>('/setup');
      if (!mounted) return;
      try {
        classes = (await ref.read(studentRepositoryProvider).getClasses())
            .where((classSection) => classSection.isActive)
            .toList();
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.toString())));
        }
        return;
      }
    }
    if (!mounted) return;
    if (classes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No active class is available. Finish class setup, then try again.',
          ),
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
      _refreshStudents();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              student == null ? 'Student saved.' : 'Student updated.',
            ),
          ),
        );
      }
    }
  }
}

class _GuardianDraft {
  _GuardianDraft({
    String name = '',
    String phone = '',
    String relationship = '',
  }) : name = TextEditingController(text: name),
       phone = TextEditingController(text: phone),
       relationship = TextEditingController(text: relationship);

  final TextEditingController name;
  final TextEditingController phone;
  final TextEditingController relationship;

  void dispose() {
    name.dispose();
    phone.dispose();
    relationship.dispose();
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
  final List<_GuardianDraft> _guardians = [];
  int? _classId;
  bool _isActive = true;
  bool _saving = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    final existingClassId = widget.student?.classSectionId;
    _classId =
        existingClassId != null &&
            widget.classes.any((item) => item.id == existingClassId)
        ? existingClassId
        : widget.classes.first.id;
    _isActive = widget.student?.isActive ?? true;

    final initialGuardians =
        widget.student?.effectiveGuardians ?? const <StudentGuardianContact>[];
    if (initialGuardians.isEmpty) {
      _guardians.add(_GuardianDraft());
    } else {
      for (final guardian in initialGuardians) {
        _guardians.add(
          _GuardianDraft(
            name: guardian.name,
            phone: guardian.phone,
            relationship: guardian.relationship,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _studentId.dispose();
    _rollNumber.dispose();
    _fullName.dispose();
    _email.dispose();
    _phone.dispose();
    for (final guardian in _guardians) {
      guardian.dispose();
    }
    super.dispose();
  }

  void _addGuardian() {
    setState(() {
      _guardians.add(_GuardianDraft());
      _submitError = null;
    });
  }

  void _removeGuardian(int index) {
    if (_guardians.length <= 1) return;
    setState(() {
      final removed = _guardians.removeAt(index);
      removed.dispose();
      _submitError = null;
    });
  }

  String _normalizedPhone(String raw) =>
      raw.trim().replaceAll(RegExp(r'[\s().-]'), '');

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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_submitError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Material(
                    key: const Key('student-form-error'),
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
              _field(_studentId, 'USN / Register number'),
              DropdownButtonFormField<int>(
                initialValue: _classId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Department · Year · Semester · Section',
                  helperText:
                      'Choose the student’s department and class details.',
                ),
                items: [
                  for (final item in widget.classes)
                    DropdownMenuItem(
                      value: item.id,
                      child: SizedBox(
                        width: double.infinity,
                        child: Text(
                          item.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _classId = value),
              ),
              _field(_rollNumber, 'Roll number'),
              _field(_fullName, 'Student full name'),
              _field(_email, 'Email', required: false, email: true),
              _field(_phone, 'Student phone number', phone: true),
              const SizedBox(height: 8),
              Text(
                'Parents / guardians (${_guardians.length})',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              for (var index = 0; index < _guardians.length; index++)
                _buildGuardianCard(context, index),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('add-guardian'),
                  onPressed: _saving ? null : _addGuardian,
                  icon: const Icon(Icons.person_add_outlined),
                  label: const Text('Add guardian'),
                ),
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

  Widget _buildGuardianCard(BuildContext context, int index) {
    final draft = _guardians[index];
    final heading = index == 0 ? 'Primary guardian' : 'Guardian ${index + 1}';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    heading,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                if (_guardians.length > 1)
                  IconButton(
                    key: Key('remove-guardian-$index'),
                    tooltip: 'Remove guardian',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _saving ? null : () => _removeGuardian(index),
                  ),
              ],
            ),
            TextFormField(
              key: Key('guardian-name-$index'),
              controller: draft.name,
              decoration: InputDecoration(
                labelText: index == 0
                    ? 'Parent / guardian name'
                    : 'Guardian ${index + 1} name',
              ),
              validator: (value) => (value?.trim() ?? '').isEmpty
                  ? 'Guardian name is required'
                  : null,
            ),
            TextFormField(
              key: Key('guardian-phone-$index'),
              controller: draft.phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: index == 0
                    ? 'Parent / guardian phone number'
                    : 'Guardian ${index + 1} phone number',
                helperText:
                    'Use international format, for example +919876543210.',
              ),
              validator: (value) {
                final normalized = _normalizedPhone(value ?? '');
                if (normalized.isEmpty) return 'Guardian phone is required';
                if (normalized.startsWith('+91') && normalized.length != 13) {
                  return 'Enter 10 digits after +91';
                }
                if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(normalized)) {
                  return 'Enter a valid international phone number';
                }
                final duplicateExists = _guardians.asMap().entries.any(
                  (entry) =>
                      entry.key < index &&
                      _normalizedPhone(entry.value.phone.text) == normalized,
                );
                if (duplicateExists) {
                  return 'Each guardian must have a distinct phone number';
                }
                return null;
              },
            ),
            TextFormField(
              key: Key('guardian-relationship-$index'),
              controller: draft.relationship,
              decoration: const InputDecoration(
                labelText: 'Relationship (optional, e.g. Mother, Father)',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = true,
    bool phone = false,
    bool email = false,
  }) => TextFormField(
    controller: controller,
    keyboardType: phone
        ? TextInputType.phone
        : email
        ? TextInputType.emailAddress
        : TextInputType.text,
    decoration: InputDecoration(
      labelText: label,
      helperText: phone
          ? 'Use international format, for example +919876543210.'
          : null,
    ),
    validator: (value) {
      final input = value?.trim() ?? '';
      if (required && input.isEmpty) return 'Required';
      if (email &&
          input.isNotEmpty &&
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(input)) {
        return 'Enter a valid email address';
      }
      if (phone &&
          input.isNotEmpty &&
          !RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(_normalizedPhone(input))) {
        return 'Enter a valid international phone number';
      }
      return null;
    },
  );

  Future<void> _save() async {
    setState(() => _submitError = null);
    if (!_formKey.currentState!.validate() || _classId == null) return;
    setState(() => _saving = true);
    final old = widget.student;
    final guardianContacts = [
      for (var index = 0; index < _guardians.length; index++)
        StudentGuardianContact(
          name: _guardians[index].name.text.trim(),
          phone: _normalizedPhone(_guardians[index].phone.text),
          relationship: _guardians[index].relationship.text.trim(),
          isPrimary: index == 0,
        ),
    ];
    final student = ManagedStudent(
      id: old?.id ?? 0,
      studentId: _studentId.text.trim().toUpperCase(),
      classSectionId: _classId!,
      rollNumber: _rollNumber.text.trim(),
      fullName: _fullName.text.trim(),
      email: _email.text.trim(),
      phone: _normalizedPhone(_phone.text),
      guardianName: guardianContacts.first.name,
      guardianPhone: guardianContacts.first.phone,
      additionalGuardianPhone: guardianContacts.length > 1
          ? guardianContacts[1].phone
          : '',
      guardians: guardianContacts,
      isActive: _isActive,
    );
    try {
      await widget.onSave(student);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _submitError = error.toString();
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}
