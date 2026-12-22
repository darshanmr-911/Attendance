import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../authentication/data/auth_repository.dart';
import 'term_management_repository.dart';

class TermManagementScreen extends ConsumerWidget {
  const TermManagementScreen({super.key, this.localSetup = false});

  final bool localSetup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authenticatedProfileProvider);
    final canManage = localSetup || profile.asData?.value.role == 'hod';
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Academic calendar'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Academic years'),
              Tab(text: 'Semesters'),
            ],
          ),
        ),
        floatingActionButton: canManage
            ? Builder(
                builder: (buttonContext) => FloatingActionButton.extended(
                  key: const Key('term-add'),
                  onPressed: () => _add(buttonContext, ref),
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              )
            : null,
        body: profile.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) =>
              Center(child: Text('Profile unavailable: $error')),
          data: (user) => localSetup || user.role == 'hod'
              ? const TabBarView(children: [_YearList(), _SemesterList()])
              : const Center(
                  child: Text('Academic calendar management is for HOD users.'),
                ),
        ),
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final tab = DefaultTabController.of(context).index;
    if (tab == 0) {
      await _editYear(context, ref);
    } else {
      final years = await ref.read(academicYearsProvider.future);
      if (!context.mounted) return;
      if (years.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Create an academic year first.')),
        );
        return;
      }
      await _editSemester(context, ref, years: years);
    }
  }
}

class _YearList extends ConsumerWidget {
  const _YearList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(academicYearsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) =>
              Center(child: Text('Could not load years: $error')),
          data: (years) => years.isEmpty
              ? const Center(child: Text('No academic years yet.'))
              : RefreshIndicator(
                  onRefresh: () async => ref.invalidate(academicYearsProvider),
                  child: ListView(
                    children: [
                      for (final year in years)
                        ListTile(
                          key: Key('academic-year-${year.id}'),
                          title: Text(year.name),
                          subtitle: Text(
                            '${year.startDate} to ${year.endDate}',
                          ),
                          trailing: year.isCurrent
                              ? const Chip(label: Text('Current'))
                              : const Icon(Icons.chevron_right),
                          onTap: () => _editYear(context, ref, year: year),
                        ),
                    ],
                  ),
                ),
        );
  }
}

class _SemesterList extends ConsumerWidget {
  const _SemesterList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(semestersProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) =>
              Center(child: Text('Could not load semesters: $error')),
          data: (semesters) => semesters.isEmpty
              ? const Center(child: Text('No semesters yet.'))
              : RefreshIndicator(
                  onRefresh: () async => ref.invalidate(semestersProvider),
                  child: ListView(
                    children: [
                      for (final semester in semesters)
                        ListTile(
                          key: Key('semester-${semester.id}'),
                          title: Text(
                            '${semester.name} · ${semester.academicYearName.isEmpty ? 'Year ${semester.academicYearId}' : semester.academicYearName}',
                          ),
                          subtitle: Text(
                            '${semester.startDate} to ${semester.endDate}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            final years = await ref.read(
                              academicYearsProvider.future,
                            );
                            if (!context.mounted) return;
                            await _editSemester(
                              context,
                              ref,
                              years: years,
                              semester: semester,
                            );
                          },
                        ),
                    ],
                  ),
                ),
        );
  }
}

Future<void> _editYear(
  BuildContext context,
  WidgetRef ref, {
  ManagedAcademicYear? year,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => _AcademicYearDialog(year: year),
  );
  if (saved != true) return;
  ref.invalidate(academicYearsProvider);
}

// Dialogs submit directly through the repository to keep validation and saving
// errors next to the form.
Future<void> _editSemester(
  BuildContext context,
  WidgetRef ref, {
  required List<ManagedAcademicYear> years,
  ManagedSemester? semester,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => _SemesterDialog(years: years, semester: semester),
  );
  if (saved == true) {
    ref.invalidate(semestersProvider);
  }
}

class _AcademicYearDialog extends ConsumerStatefulWidget {
  const _AcademicYearDialog({this.year});
  final ManagedAcademicYear? year;

  @override
  ConsumerState<_AcademicYearDialog> createState() =>
      _AcademicYearDialogState();
}

class _AcademicYearDialogState extends ConsumerState<_AcademicYearDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.year?.name);
  late final _start = TextEditingController(text: widget.year?.startDate);
  late final _end = TextEditingController(text: widget.year?.endDate);
  late bool _current = widget.year?.isCurrent ?? false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.year == null ? 'Add academic year' : 'Edit academic year',
    ),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _required(_name, 'Name'),
            _date(_start, 'Start date'),
            _date(_end, 'End date'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Current academic year'),
              value: _current,
              onChanged: (value) => setState(() => _current = value),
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

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final year = ManagedAcademicYear(
      id: widget.year?.id ?? 0,
      name: _name.text.trim(),
      startDate: _start.text.trim(),
      endDate: _end.text.trim(),
      isCurrent: _current,
    );
    setState(() => _saving = true);
    try {
      await ref
          .read(termManagementRepositoryProvider)
          .saveAcademicYear(year, create: widget.year == null);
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

class _SemesterDialog extends ConsumerStatefulWidget {
  const _SemesterDialog({required this.years, this.semester});
  final List<ManagedAcademicYear> years;
  final ManagedSemester? semester;

  @override
  ConsumerState<_SemesterDialog> createState() => _SemesterDialogState();
}

class _SemesterDialogState extends ConsumerState<_SemesterDialog> {
  final _form = GlobalKey<FormState>();
  late final _number = TextEditingController(
    text: widget.semester?.number.toString(),
  );
  late final _name = TextEditingController(text: widget.semester?.name);
  late final _start = TextEditingController(text: widget.semester?.startDate);
  late final _end = TextEditingController(text: widget.semester?.endDate);
  late int? _yearId = widget.semester?.academicYearId ?? widget.years.first.id;
  bool _saving = false;

  @override
  void dispose() {
    _number.dispose();
    _name.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.semester == null ? 'Add semester' : 'Edit semester'),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<int>(
              initialValue: _yearId,
              decoration: const InputDecoration(labelText: 'Academic year'),
              items: [
                for (final year in widget.years)
                  DropdownMenuItem(value: year.id, child: Text(year.name)),
              ],
              onChanged: (value) => setState(() => _yearId = value),
            ),
            TextFormField(
              controller: _number,
              decoration: const InputDecoration(labelText: 'Semester number'),
              keyboardType: TextInputType.number,
              validator: (value) {
                final number = int.tryParse(value ?? '');
                return number == null || number < 1
                    ? 'Enter a positive number'
                    : null;
              },
            ),
            _required(_name, 'Name'),
            _date(_start, 'Start date'),
            _date(_end, 'End date'),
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

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _yearId == null) return;
    setState(() => _saving = true);
    final semester = ManagedSemester(
      id: widget.semester?.id ?? 0,
      academicYearId: _yearId!,
      academicYearName: '',
      number: int.parse(_number.text),
      name: _name.text.trim(),
      startDate: _start.text.trim(),
      endDate: _end.text.trim(),
    );
    try {
      await ref
          .read(termManagementRepositoryProvider)
          .saveSemester(semester, create: widget.semester == null);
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

TextFormField _required(TextEditingController controller, String label) =>
    TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: label),
      validator: (value) =>
          value == null || value.trim().isEmpty ? 'Required' : null,
    );

TextFormField _date(TextEditingController controller, String label) =>
    TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: '$label (YYYY-MM-DD)'),
      validator: (value) {
        final parsed = DateTime.tryParse(value ?? '');
        return parsed == null ||
                parsed.toIso8601String().substring(0, 10) != value
            ? 'Enter a valid date as YYYY-MM-DD'
            : null;
      },
    );
