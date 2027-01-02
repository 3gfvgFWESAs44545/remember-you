import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/face_picker.dart';
import '../../app/item_sheet.dart';
import '../../app/repeat_options.dart';
import '../../data/occasion_calendar.dart';
import '../../data/app_database.dart';
import '../../data/task_assignment.dart';
import '../../data/task_repeat.dart';
import '../people/people_gifts.dart';
import 'assignee.dart';

/// Opens a task's panel. Whatever is picked there goes through [save], so the
/// page behind can wait for it and show what changed.
Future<void> openTask(
  BuildContext context,
  AppDatabase database,
  HouseholdRecord task, {
  required Future<void> Function(Future<void> Function() change) save,
}) async {
  final roster = await loadHouseholdRoster(database);
  if (!context.mounted) return;
  final fields = task.fields;
  final title = fields['title'] ?? '';
  final done = fields['complete'] == 'yes';
  final due = DateTime.tryParse(fields['date'] ?? '');
  final assigned = fields['assignedTo'] ?? '';
  final automatic = (fields['autoGift'] ?? '').isNotEmpty;
  await showItemSheet(
    context,
    title: title,
    detail: done ? 'Ticked off' : 'Task List',
    facts: [
      (
        label: 'Due',
        value: due == null
            ? ''
            : MaterialLocalizations.of(context).formatFullDate(due),
        run: null,
      ),
      (
        label: 'Repeats',
        value: TaskRepeat.parse(fields['repeat'])?.label ?? '',
        run: null,
      ),
      (label: 'Who it’s for', value: fields['person'] ?? '', run: null),
      assigneeFact(roster, assigned: assigned, done: done),
      (label: 'Notes', value: fields['notes'] ?? '', run: null),
    ],
    menu: ItemMenu(
      edit: () => save(() => editTask(context, database, record: task)),
      delete: () async {
        final confirmed = await confirmDelete(
          context,
          title: 'Delete this task?',
          detail: automatic
              ? '$title was added from People. It won’t be added again this '
                    'year.'
              : title,
        );
        if (!confirmed) return;
        await save(() async {
          if (automatic) await skipGiftTask(database, fields['autoGift']!);
          await database.deleteRecord(
            RecordKind.tasks,
            task.id,
            expected: fields,
          );
        });
      },
    ),
    main: (
      label: done ? 'Put it back on the list' : 'Tick off',
      icon: done ? Icons.undo_rounded : Icons.check_rounded,
      run: () => save(() => setTaskDone(database, task, !done)),
    ),
  );
}

/// Adds or edits a task in a panel. Saves it, and returns true when something
/// changed.
Future<bool> editTask(
  BuildContext context,
  AppDatabase database, {
  HouseholdRecord? record,
  int? personId,
}) async {
  final roster = await loadHouseholdRoster(database);
  final preferences = await loadTaskPreferences(database);
  final people = await database.loadRecords(RecordKind.people);
  final me = (await database.loadMyself())?.id;
  if (!context.mounted) return false;
  final fields = await showEditSheet<Map<String, String>>(
    context,
    builder: (_) => TaskEditor(
      record: record,
      people: people,
      roster: roster,
      myId: me,
      allowRepeats: preferences.allowRepeats,
      repeatFromDone: preferences.repeatFromDone,
      assignToMe: preferences.assignToMe,
      personId: personId,
    ),
  );
  if (fields == null) return false;
  await database.saveRecord(
    RecordKind.tasks,
    fields,
    id: record?.id,
    expected: record?.fields,
  );
  return true;
}

enum _When { none, today, tomorrow, weekend, pick }

class TaskEditor extends StatefulWidget {
  const TaskEditor({
    super.key,
    this.record,
    required this.people,
    required this.roster,
    required this.allowRepeats,
    this.repeatFromDone = false,
    required this.assignToMe,
    this.personId,
    this.myId,
  });

  /// Which of [people] is whoever uses this phone.
  final int? myId;

  final HouseholdRecord? record;
  final List<HouseholdRecord> people;
  final HouseholdRoster roster;
  final bool allowRepeats;

  /// How repeats are counted until a task says otherwise.
  final bool repeatFromDone;
  final bool assignToMe;
  final int? personId;

  @override
  State<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<TaskEditor> {
  final _form = GlobalKey<FormState>();
  Map<String, String> get _fields => widget.record?.fields ?? const {};
  late final _title = TextEditingController(text: _fields['title']);
  late final _notes = TextEditingController(text: _fields['notes']);
  late String _assignee = widget.record == null
      ? (widget.assignToMe ? widget.roster.me : '')
      : _fields['assignedTo'] ?? '';
  late int? _person =
      widget.personId ?? int.tryParse(_fields['personId'] ?? '');
  late DateTime? _date = DateTime.tryParse(_fields['date'] ?? '');
  late TaskRepeat? _repeat = _counted(TaskRepeat.parse(_fields['repeat']));

  /// [repeat] saying how it's counted, where it was left to the setting. Set
  /// weekdays are a schedule whatever the setting says.
  TaskRepeat? _counted(TaskRepeat? repeat) {
    if (repeat == null || repeat.fromDone != null) return repeat;
    return TaskRepeat.parse(
      '${repeat.value};'
      '${widget.repeatFromDone && (repeat is! Weekly || repeat.weekdays.isEmpty) ? 'done' : 'due'}',
    );
  }

  /// Whether the date was filled in because the task repeats, not picked.
  bool _dateFromRepeat = false;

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
  void initState() {
    super.initState();
    // Repeating tasks used to be saved without a date, so never came due.
    if (_fields['complete'] != 'yes' && _date == null) _startRepeat();
  }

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

  void _setDate(DateTime? date) {
    _date = date;
    _dateFromRepeat = false;
    // Without a date there's nothing to count the next one from.
    if (date == null) _repeat = null;
  }

  void _setRepeat(TaskRepeat? repeat) {
    _repeat = repeat;
    if (repeat != null) {
      _startRepeat();
    } else if (_dateFromRepeat) {
      _setDate(null);
    }
  }

  /// A repeating task needs a first date to be due and send reminders. Until
  /// one is picked, it's today, or the first day it can fall on from today.
  /// A picked date moves on to the first that fits the days chosen since.
  void _startRepeat() {
    final repeat = _repeat;
    if (repeat == null) return;
    if (_date == null) _dateFromRepeat = true;
    _date = _dateFromRepeat
        ? repeat.firstFrom(_today)
        : repeat.fit(_date!, _today);
  }

  /// Whether Daily, Weekly, Monthly or Yearly says it all. Set weekdays are
  /// chosen right under Weekly.
  bool get _simpleRepeat => switch (_repeat) {
    null => true,
    TaskRepeat(every: > 1) => false,
    Weekly(fromDone: false) => true,
    TaskRepeat(:final fromDone) when fromDone != widget.repeatFromDone => false,
    Monthly(on: OnDate(:final day)) => day == _date?.day,
    Monthly(:final on) => on == null,
    Yearly(on: OnDate(:final day), :final month) =>
      day == _date?.day && month == _date?.month,
    Yearly(:final on) => on == null,
    _ => true,
  };

  Future<void> _customRepeat() async {
    final repeat = await showCustomRepeat(
      context,
      repeat: _repeat ?? _counted(const Weekly({}))!,
      date: _dateFromRepeat ? _today : _date ?? _today,
      today: _today,
    );
    if (repeat != null && mounted) setState(() => _setRepeat(repeat));
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      helpText: 'When is it due?',
      firstDate: DateTime(1900),
      initialDate: _date ?? _today,
      lastDate: DateTime(2101),
    );
    if (date != null && mounted) setState(() => _setDate(date));
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final person = widget.people.where((p) => p.id == _person).firstOrNull;
    Navigator.pop(context, {
      ..._fields,
      'title': _title.text.trim(),
      'notes': _notes.text.trim(),
      'date': _date == null ? '' : dateValue(_date!),
      'assignedTo': _assignee,
      'personId': person == null ? '' : '${person.id}',
      'person': person?.fields['title'] ?? '',
      'repeat': switch ((_repeat, _date)) {
        (final repeat?, final date?) => repeat.withDayOf(date).value,
        _ => '',
      },
      if (_hidden || _fields.containsKey(surpriseField))
        surpriseField: _hidden ? 'yes' : '',
    });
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
    final people = [...widget.people]
      ..sort(
        (a, b) => (a.fields['title'] ?? '').toLowerCase().compareTo(
          (b.fields['title'] ?? '').toLowerCase(),
        ),
      );
    final when = _when;
    return EditSheet(
      title: editing ? 'Edit task' : 'New task',
      save: editing ? 'Save changes' : 'Save task',
      onSave: _save,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _title,
              autofocus: !editing,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'What needs doing?'),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Say what needs doing.' : null,
            ),
            if (widget.roster.choices(_assignee).isNotEmpty) ...[
              _question('Who’s doing it?'),
              FacePicker(
                options: assigneeOptions(
                  widget.roster,
                  assigned: _assignee,
                  onChanged: (member) => setState(() => _assignee = member),
                ),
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
                          ? _assignee.isEmpty || widget.roster.isMe(_assignee)
                                ? 'Only on this phone, for you'
                                : 'Only on this phone, so '
                                      '${widget.roster.nameOf(_assignee)} '
                                      'won’t see it either'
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
                  () => setState(() => _setDate(_today)),
                ),
                _choice(
                  'Tomorrow',
                  when == _When.tomorrow,
                  () => setState(
                    () => _setDate(DateUtils.addDaysToDate(_today, 1)),
                  ),
                ),
                _choice(
                  'Weekend',
                  when == _When.weekend,
                  () => setState(() => _setDate(_weekend)),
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
                  () => setState(() => _setDate(null)),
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
                        _ when !_simpleRepeat => 'custom',
                        EveryDays() => 'daily',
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
                        DropdownMenuItem(value: 'daily', child: Text('Daily')),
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
                        DropdownMenuItem(
                          value: 'custom',
                          child: Text('Custom…'),
                        ),
                      ],
                      onChanged: (value) => value == 'custom'
                          ? _customRepeat()
                          : setState(
                              () =>
                                  _setRepeat(_counted(TaskRepeat.parse(value))),
                            ),
                    ),
                  ),
                if ((_repeat, _date) case (final repeat?, final date?)) ...[
                  if (repeat case Weekly(weeks: 1, fromDone: false))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: RepeatWeekdays(
                        repeat: repeat,
                        date: date,
                        onChanged: (repeat) =>
                            setState(() => _setRepeat(repeat)),
                      ),
                    ),
                  RepeatSummary(
                    repeat: repeat,
                    first: date,
                    onTap: _customRepeat,
                  ),
                ],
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
    );
  }
}
