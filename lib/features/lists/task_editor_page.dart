import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../app/face_picker.dart';
import '../../data/occasion_calendar.dart';
import '../../data/app_database.dart';
import '../../data/task_repeat.dart';
import '../people/people_gifts.dart';

/// Adds or edits a task on its own page, laid out like New gift. Saves or
/// deletes it, and returns true when something changed.
Future<bool> editTask(
  BuildContext context,
  AppDatabase database, {
  HouseholdRecord? record,
  int? personId,
}) async {
  final household = database.isHousehold;
  final login = household
      ? await database.readSetting(householdLoginKey) ?? ''
      : '';
  var members = <String>[];
  if (household) {
    try {
      final parsed = jsonDecode(
        await database.readSetting(householdMembersKey) ?? '[]',
      );
      if (parsed is List) members = parsed.whereType<String>().toList();
    } on FormatException {
      // A later sync refreshes the roster.
    }
  }
  final preferences = await loadTaskPreferences(database);
  final people = await database.loadRecords(RecordKind.people);
  final me = (await database.loadMyself())?.id;
  if (!context.mounted) return false;
  final result = await Navigator.of(context).push<_TaskEdit>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => TaskEditorPage(
        record: record,
        people: people,
        members: members,
        login: login,
        myId: me,
        allowRepeats: preferences.allowRepeats,
        assignToMe: preferences.assignToMe,
        personId: personId,
      ),
    ),
  );
  switch (result) {
    case null:
      return false;
    case _TaskEdit(delete: true):
      if (record!.fields['autoGift'] case final key? when key.isNotEmpty) {
        await skipGiftTask(database, key);
      }
      await database.deleteRecord(
        RecordKind.tasks,
        record.id,
        expected: record.fields,
      );
    case _TaskEdit(:final fields?):
      await database.saveRecord(
        RecordKind.tasks,
        fields,
        id: record?.id,
        expected: record?.fields,
      );
    case _TaskEdit():
      return false;
  }
  return true;
}

class _TaskEdit {
  const _TaskEdit.save(Map<String, String> this.fields) : delete = false;
  const _TaskEdit.delete() : fields = null, delete = true;

  final Map<String, String>? fields;
  final bool delete;
}

enum _When { none, today, tomorrow, weekend, pick }

class TaskEditorPage extends StatefulWidget {
  const TaskEditorPage({
    super.key,
    this.record,
    required this.people,
    required this.members,
    required this.login,
    required this.allowRepeats,
    required this.assignToMe,
    this.personId,
    this.myId,
  });

  /// Which of [people] is whoever uses this phone.
  final int? myId;

  final HouseholdRecord? record;
  final List<HouseholdRecord> people;
  final List<String> members;
  final String login;
  final bool allowRepeats;
  final bool assignToMe;
  final int? personId;

  @override
  State<TaskEditorPage> createState() => _TaskEditorPageState();
}

class _TaskEditorPageState extends State<TaskEditorPage> {
  final _form = GlobalKey<FormState>();
  Map<String, String> get _fields => widget.record?.fields ?? const {};
  late final _title = TextEditingController(text: _fields['title']);
  late final _notes = TextEditingController(text: _fields['notes']);
  late String _assignee = widget.record == null
      ? (widget.assignToMe ? widget.login : '')
      : _fields['assignedTo'] ?? '';
  late int? _person =
      widget.personId ?? int.tryParse(_fields['personId'] ?? '');
  late DateTime? _date = DateTime.tryParse(_fields['date'] ?? '');
  late TaskRepeat? _repeat = TaskRepeat.parse(_fields['repeat']);

  /// Whether to keep the task from the household member it's about, once
  /// they've chosen.
  bool? _hide;

  /// The member this task is about, when it could be a surprise for them. Not
  /// when it's you, or when they're the one doing it.
  HouseholdRecord? get _surpriseFor {
    final person = widget.people.where((p) => p.id == _person).firstOrNull;
    return person == null ||
            person.id == widget.myId ||
            !isHouseholdMember(person) ||
            person.fields[memberField]!.toLowerCase() == _assignee.toLowerCase()
        ? null
        : person;
  }

  /// Automatic gift tasks are always kept from whoever they're for.
  bool get _automatic => (_fields['autoGift'] ?? '').isNotEmpty;

  bool get _hidden =>
      _surpriseFor != null &&
      (_automatic ||
          (_hide ??
              (widget.record == null ||
                  '$_person' != _fields['personId'] ||
                  _fields[surpriseField] == 'yes')));

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  DateTime get _today => DateUtils.dateOnly(DateTime.now());

  _When get _when {
    final date = _date;
    if (date == null) return _When.none;
    final today = _today;
    if (DateUtils.isSameDay(date, today)) return _When.today;
    if (DateUtils.isSameDay(date, DateUtils.addDaysToDate(today, 1))) {
      return _When.tomorrow;
    }
    if (DateUtils.isSameDay(date, _weekend)) return _When.weekend;
    return _When.pick;
  }

  /// The coming Saturday, or today if it is the weekend.
  DateTime get _weekend {
    final today = _today;
    if (today.weekday >= DateTime.saturday) return today;
    return DateUtils.addDaysToDate(today, DateTime.saturday - today.weekday);
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      helpText: 'When is it due?',
      firstDate: DateTime(1900),
      initialDate: _date ?? _today,
      lastDate: DateTime(2101),
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final person = widget.people.where((p) => p.id == _person).firstOrNull;
    Navigator.pop(
      context,
      _TaskEdit.save({
        ..._fields,
        'title': _title.text.trim(),
        'notes': _notes.text.trim(),
        'date': _date == null ? '' : dateValue(_date!),
        'assignedTo': _assignee,
        'personId': person == null ? '' : '${person.id}',
        'person': person?.fields['title'] ?? '',
        'repeat': _repeat?.value ?? '',
        if (_hidden || _fields.containsKey(surpriseField))
          surpriseField: _hidden ? 'yes' : '',
      }),
    );
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this task?'),
        content: Text(_fields['title'] ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      Navigator.pop(context, const _TaskEdit.delete());
    }
  }

  Widget _question(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    ),
  );

  Widget _choice(String label, bool selected, VoidCallback onTap) => ChoiceChip(
    label: Text(label),
    selected: selected,
    showCheckmark: false,
    onSelected: (_) => onTap(),
  );

  @override
  Widget build(BuildContext context) {
    final editing = widget.record != null;
    final members = {
      if (widget.login.isNotEmpty) widget.login,
      ...widget.members,
      if (_assignee.isNotEmpty) _assignee,
    };
    final people = [...widget.people]
      ..sort(
        (a, b) => (a.fields['title'] ?? '').toLowerCase().compareTo(
          (b.fields['title'] ?? '').toLowerCase(),
        ),
      );
    final when = _when;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(editing ? 'Edit task' : 'New task'),
        actions: [
          if (editing)
            TextButton.icon(
              onPressed: _delete,
              style: TextButton.styleFrom(
                foregroundColor: inkFor(const Color(0xffb42318)),
              ),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete'),
            ),
        ],
      ),
      body: Form(
        key: _form,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
              children: [
                TextFormField(
                  controller: _title,
                  autofocus: !editing,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'What needs doing?',
                  ),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Say what needs doing.'
                      : null,
                ),
                if (members.isNotEmpty) ...[
                  _question('Who’s doing it?'),
                  FacePicker(
                    options: [
                      for (final member in members)
                        FaceOption(
                          label: member == widget.login ? 'Me' : '@$member',
                          colour: member == widget.login
                              ? AreaColour.ink
                              : AreaColour.occasions,
                          selected: _assignee == member,
                          onTap: () => setState(() => _assignee = member),
                        ),
                      FaceOption(
                        label: 'Anyone',
                        icon: Icons.groups_outlined,
                        colour: AreaColour.admin,
                        selected: _assignee.isEmpty,
                        onTap: () => setState(() => _assignee = ''),
                      ),
                    ],
                  ),
                ],
                if (people.isNotEmpty) ...[
                  _question('Is it for someone?'),
                  FacePicker(
                    options: [
                      for (final person in people)
                        FaceOption(
                          label: person.fields['title'] ?? '',
                          selected: _person == person.id,
                          onTap: () => setState(() => _person = person.id),
                        ),
                      FaceOption(
                        label: 'Just a task',
                        icon: Icons.checklist_rounded,
                        colour: AreaColour.ink,
                        selected: _person == null,
                        onTap: () => setState(() => _person = null),
                      ),
                    ],
                  ),
                ],
                if (_surpriseFor case final person? when !_automatic) ...[
                  const SizedBox(height: 14),
                  SettingsGroup(
                    children: [
                      SwitchListTile(
                        key: const ValueKey('task-surprise'),
                        secondary: Icon(
                          _hidden
                              ? Icons.lock_outline_rounded
                              : Icons.group_outlined,
                        ),
                        title: Text('Keep it from ${person.fields['title']}'),
                        subtitle: Text(
                          _hidden
                              ? 'Only on this phone, for you'
                              : 'Your whole household can see it',
                        ),
                        value: _hidden,
                        onChanged: (on) => setState(() => _hide = on),
                      ),
                    ],
                  ),
                ],
                _question('When'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _choice(
                      'Today',
                      when == _When.today,
                      () => setState(() => _date = _today),
                    ),
                    _choice(
                      'Tomorrow',
                      when == _When.tomorrow,
                      () => setState(
                        () => _date = DateUtils.addDaysToDate(_today, 1),
                      ),
                    ),
                    _choice(
                      'Weekend',
                      when == _When.weekend,
                      () => setState(() => _date = _weekend),
                    ),
                    _choice(
                      when == _When.pick
                          ? MaterialLocalizations.of(
                              context,
                            ).formatMediumDate(_date!)
                          : 'Pick a date',
                      when == _When.pick,
                      _pickDate,
                    ),
                    _choice(
                      'No date',
                      when == _When.none,
                      () => setState(() => _date = null),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SettingsGroup(
                  children: [
                    if (widget.allowRepeats || _repeat != null)
                      ListTile(
                        leading: const Icon(Icons.repeat_rounded),
                        title: const Text('Repeat'),
                        trailing: DropdownButton<String>(
                          value: switch (_repeat) {
                            null => 'none',
                            EveryDays(days: 1) => 'daily',
                            EveryDays() => 'none',
                            Weekly() => 'weekly',
                            Monthly() => 'monthly',
                            Yearly() => 'yearly',
                          },
                          underline: const SizedBox.shrink(),
                          items: const [
                            DropdownMenuItem(
                              value: 'none',
                              child: Text('Doesn’t repeat'),
                            ),
                            DropdownMenuItem(
                              value: 'daily',
                              child: Text('Daily'),
                            ),
                            DropdownMenuItem(
                              value: 'weekly',
                              child: Text('Weekly'),
                            ),
                            DropdownMenuItem(
                              value: 'monthly',
                              child: Text('Monthly'),
                            ),
                            DropdownMenuItem(
                              value: 'yearly',
                              child: Text('Yearly'),
                            ),
                          ],
                          onChanged: (value) => setState(() {
                            _repeat = switch (value) {
                              'daily' => const EveryDays(1),
                              'weekly' => Weekly({(_date ?? _today).weekday}),
                              'monthly' => const Monthly(),
                              'yearly' => const Yearly(),
                              _ => null,
                            };
                          }),
                        ),
                      ),
                    if (_repeat case Weekly(:final weekdays))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (var day = 1; day <= 7; day++)
                              FilterChip(
                                label: Text(
                                  Weekly.names[day - 1].substring(0, 3),
                                ),
                                tooltip: Weekly.names[day - 1],
                                selected: weekdays.contains(day),
                                showCheckmark: false,
                                onSelected: (on) => setState(() {
                                  final next = {...weekdays};
                                  on ? next.add(day) : next.remove(day);
                                  if (next.isNotEmpty) _repeat = Weekly(next);
                                }),
                              ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: TextField(
                        controller: _notes,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Notes (optional)',
                        ),
                      ),
                    ),
                  ],
                ),
                if (_fields['autoGift'] case final key? when key.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.fromLTRB(4, 10, 4, 0),
                    child: Text(
                      'Added automatically from People. Deleting it won’t add '
                      'it again this year.',
                      style: TextStyle(color: muted),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: FilledButton(
            onPressed: _save,
            child: Text(editing ? 'Save changes' : 'Save task'),
          ),
        ),
      ),
    );
  }
}
