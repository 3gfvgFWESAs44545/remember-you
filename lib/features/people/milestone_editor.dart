import 'package:material_ui/material_ui.dart';

import '../../app/date_style.dart';
import '../../app/design.dart';
import '../../app/ry_icons.dart';
import '../../data/app_database.dart';
import '../../data/milestones.dart';
import '../../data/occasion_calendar.dart';
import '../occasions/occasion_art.dart';
import '../reminders/notification_settings_page.dart';
import '../reminders/reminder_rules.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Adds a milestone for [person], or changes [milestone]. A milestone is
/// saved as an occasion; see milestones.dart. Returns true once saved.
Future<bool> editMilestone(
  BuildContext context,
  AppDatabase database, {
  HouseholdRecord? person,
  HouseholdRecord? milestone,
  AppDatabase? reminderPreferences,
}) async {
  assert(person != null || milestone != null);
  final people = await database.loadRecords(RecordKind.people);
  final personId =
      person?.id ?? int.tryParse(milestone?.fields['personId'] ?? '');
  final main =
      person ?? people.where((record) => record.id == personId).firstOrNull;
  if (!context.mounted) return false;
  final result = await Navigator.of(context).push<Map<String, String>>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => MilestoneEditorPage(
        personName:
            main?.fields['title'] ?? milestone?.fields['person'] ?? 'Them',
        personId: main?.id,
        people: [
          for (final record in people)
            if (record.id != main?.id) record,
        ],
        initial: milestone?.fields,
        loadStages: (fields) => reminderStages(
          reminderPreferences ?? database,
          RecordKind.occasions,
          fields,
        ),
      ),
    ),
  );
  if (result == null) return false;
  await database.saveRecord(
    RecordKind.occasions,
    result,
    id: milestone?.id,
    expected: milestone?.fields,
  );
  return true;
}

class MilestoneEditorPage extends StatefulWidget {
  const MilestoneEditorPage({
    super.key,
    required this.personName,
    required this.personId,
    required this.people,
    required this.loadStages,
    this.initial,
    this.today,
  });

  /// The person whose page this milestone is on.
  final String personName;
  final int? personId;

  /// Everyone else, who can share the milestone.
  final List<HouseholdRecord> people;

  /// The milestone being changed, or null for a new one.
  final Map<String, String>? initial;

  /// The reminder schedule these fields would use.
  final Future<List<int>> Function(Map<String, String>) loadStages;

  /// Today, for tests.
  final DateTime? today;

  @override
  State<MilestoneEditorPage> createState() => _MilestoneEditorPageState();
}

class _MilestoneEditorPageState extends State<MilestoneEditorPage> {
  late final Map<String, String> _saved = widget.initial ?? const {};
  late MilestoneStarter? _starter = widget.initial == null
      ? null
      : MilestoneStarter.of(_saved);
  late var _who = MilestoneWho.of(_saved);
  late final _phrase = TextEditingController(text: _saved['phrase']);
  late final _otherName = TextEditingController(
    text: _saved['withPersonId'] == null ? _saved['withPerson'] : null,
  );
  late final _year = TextEditingController();

  /// Who shares it: someone's local id, or -1 for a name typed in.
  late int? _withId =
      int.tryParse(_saved['withPersonId'] ?? '') ??
      ((_saved['withPerson'] ?? '').isNotEmpty ? -1 : null);
  int? _day;
  int? _month;
  late var _gentle = milestoneGentle(_saved);
  late String? _stages = _saved['reminderStages'];

  DateTime get _today {
    final now = widget.today ?? DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  String get _firstName {
    final first = widget.personName.trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? widget.personName : first;
  }

  @override
  void initState() {
    super.initState();
    if (milestoneSince(_saved) case final since?) {
      _day = since.day;
      _month = since.month;
      if (since.year > unknownMilestoneYear) _year.text = '${since.year}';
    }
  }

  @override
  void dispose() {
    _phrase.dispose();
    _otherName.dispose();
    _year.dispose();
    super.dispose();
  }

  void _pickStarter(MilestoneStarter starter) => setState(() {
    final previous = _starter?.phrase ?? '';
    if (_phrase.text.trim().isEmpty || _phrase.text.trim() == previous) {
      _phrase.text = starter.phrase;
    }
    _starter = starter;
    _who = starter.who;
    _gentle = starter.gentle;
  });

  String? get _withName => switch (_withId) {
    null => null,
    -1 => _otherName.text.trim(),
    final id =>
      widget.people
          .where((person) => person.id == id)
          .firstOrNull
          ?.fields['title'],
  };

  /// The day it happened, or null until a day and month are chosen.
  DateTime? get _since {
    if (_day == null || _month == null) return null;
    final year = int.tryParse(_year.text.trim()) ?? unknownMilestoneYear;
    final lastDay = DateTime(year, _month! + 1, 0).day;
    return DateTime(year, _month!, _day! > lastDay ? lastDay : _day!);
  }

  /// Everything that goes into the record, as far as it's filled in.
  Map<String, String> get _fields {
    final who = _who;
    final withName = _withName;
    final fields = {
      ..._saved,
      'milestone': 'yes',
      'starter': (_starter ?? MilestoneStarter.other).name,
      'phrase': _phrase.text.trim(),
      'who': who.value,
      'person': widget.personName,
      if (widget.personId != null) 'personId': '${widget.personId}',
      'tone': _gentle ? 'gentle' : 'celebrate',
      'recurrence': 'Yearly',
      if (_since case final since?) 'since': dateValue(since),
    };
    fields.remove('withPerson');
    fields.remove('withPersonId');
    fields.remove('withPersonRef');
    if (who == MilestoneWho.withSomeone && (withName ?? '').isNotEmpty) {
      fields['withPerson'] = withName!;
      if (_withId case final id? when id >= 0) fields['withPersonId'] = '$id';
    }
    if (_stages case final stages?) {
      fields['reminderStages'] = stages;
    }
    fields['title'] = milestoneSentence(fields);
    return fields;
  }

  String? get _problem {
    if (_phrase.text.trim().isEmpty) {
      return 'Say what happened, such as “graduated uni”.';
    }
    if (_who == MilestoneWho.withSomeone && (_withName ?? '').isEmpty) {
      return 'Choose who else it’s about.';
    }
    final since = _since;
    if (since == null) return 'Choose the day and month it happened.';
    final typedYear = _year.text.trim();
    if (typedYear.isNotEmpty) {
      final year = int.tryParse(typedYear);
      if (year == null || year <= unknownMilestoneYear) {
        return 'Check the year, or leave it blank.';
      }
      if (since.isAfter(_today)) {
        return 'Milestones are for days that have happened. Add an occasion '
            'for a day still to come.';
      }
    }
    return null;
  }

  void _save() {
    final problem = _problem;
    if (problem != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    final fields = _fields;
    final next = nextMilestoneDate(fields, _today)!;
    fields['date'] = dateValue(next);
    fields['occasionOccurrence'] = '${next.year}';
    Navigator.pop(context, fields);
  }

  Future<void> _editStages() async {
    final initial = await widget.loadStages(_fields);
    if (!mounted) return;
    final selected = await showReminderStagesEditor(
      context,
      title: 'Reminder schedule',
      initial: initial,
      inheritLabel: 'Use the Milestones default',
    );
    if (selected != null && mounted) {
      setState(() => _stages = selected == 'inherit' ? null : selected);
    }
  }

  String get _stagesSummary {
    final stages = parseReminderStages(_stages);
    if (stages == null) return 'Uses the Milestones schedule';
    if (stages.isEmpty) return 'Off';
    return stages
        .map((days) => days == 0 ? 'On the day' : '$days days before')
        .join(' · ');
  }

  Widget get _dayField => SizedBox(
    width: 92,
    child: DropdownButtonFormField<int>(
      key: const ValueKey('milestone-day'),
      initialValue: _day,
      decoration: const InputDecoration(labelText: 'Day'),
      items: [
        for (var day = 1; day <= 31; day++)
          DropdownMenuItem(value: day, child: Text('$day')),
      ],
      onChanged: (value) => setState(() => _day = value),
    ),
  );

  Widget get _monthField => Expanded(
    child: DropdownButtonFormField<int>(
      key: const ValueKey('milestone-month'),
      initialValue: _month,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Month'),
      items: [
        for (final (index, month) in _months.indexed)
          DropdownMenuItem(value: index + 1, child: Text(month)),
      ],
      onChanged: (value) => setState(() => _month = value),
    ),
  );

  Widget _heading(String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final fields = _fields;
    final starter = _starter;
    final subject = milestoneSubject(fields);
    final next = nextMilestoneDate(fields, _today);
    final preview = next == null || fields['phrase']!.isEmpty
        ? null
        : '${milestoneHeadline(fields, next)} · '
              '${MaterialLocalizations.of(context).formatMediumDate(next)}';
    return Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        backgroundColor: paper,
        leading: const CloseButton(),
        title: Text(
          widget.initial == null ? 'New milestone' : 'Edit milestone',
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                _heading('What happened?'),
                const SizedBox(height: 6),
                Text(
                  'Pick one to start, then make the words your own.',
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 14),
                Wrap(
                  key: const ValueKey('milestone-starters'),
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in MilestoneStarter.values)
                      ChoiceChip(
                        avatar: RyIconTile(
                          OccasionArt.forMilestone(option).iconKey,
                          size: 24,
                        ),
                        label: Text(option.label),
                        selected: starter == option,
                        onSelected: (_) => _pickStarter(option),
                      ),
                  ],
                ),
                const SettingsLabel('Who’s it about?'),
                SegmentedButton<MilestoneWho>(
                  key: const ValueKey('milestone-who'),
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: MilestoneWho.person,
                      label: Text(_firstName),
                    ),
                    ButtonSegment(
                      value: MilestoneWho.withSomeone,
                      label: Text('$_firstName and…'),
                    ),
                    ButtonSegment(
                      value: MilestoneWho.withYou,
                      label: Text('You and $_firstName'),
                    ),
                  ],
                  selected: {_who},
                  onSelectionChanged: (value) =>
                      setState(() => _who = value.first),
                ),
                if (_who == MilestoneWho.withSomeone) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    key: const ValueKey('milestone-with'),
                    initialValue: _withId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'And'),
                    items: [
                      for (final person in widget.people)
                        DropdownMenuItem(
                          value: person.id,
                          child: Text(person.fields['title'] ?? ''),
                        ),
                      const DropdownMenuItem(
                        value: -1,
                        child: Text('Someone not in People'),
                      ),
                    ],
                    onChanged: (value) => setState(() => _withId = value),
                  ),
                  if (_withId == -1) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _otherName,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Their name',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ],
                const SizedBox(height: 18),
                TextField(
                  key: const ValueKey('milestone-phrase'),
                  controller: _phrase,
                  textCapitalization: TextCapitalization.none,
                  decoration: InputDecoration(
                    labelText: 'Finish the sentence',
                    prefixText: '$subject ',
                    hintText: starter?.hint ?? 'graduated uni',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SettingsLabel('When did it happen?'),
                Row(
                  children: [
                    // Day first, or month first with American dates.
                    ...?(americanDates.value
                        ? null
                        : [_dayField, const SizedBox(width: 10)]),
                    _monthField,
                    ...?(americanDates.value
                        ? [const SizedBox(width: 10), _dayField]
                        : null),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 96,
                      child: TextField(
                        key: const ValueKey('milestone-year'),
                        controller: _year,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        decoration: const InputDecoration(
                          labelText: 'Year',
                          counterText: '',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Leave the year blank if you’re not sure. With a year, '
                  'reminders count the years.',
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 14),
                SettingsGroup(
                  children: [
                    SwitchListTile(
                      key: const ValueKey('milestone-gentle'),
                      title: const Text('Gentle reminders'),
                      subtitle: const Text(
                        'For a hard day, such as remembering someone. No '
                        'celebrating, hurrying or gift ideas.',
                      ),
                      value: _gentle,
                      onChanged: (value) => setState(() => _gentle = value),
                    ),
                    ListTile(
                      leading: const Icon(Icons.notifications_outlined),
                      title: const Text('Reminder schedule'),
                      subtitle: Text(_stagesSummary),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _editStages,
                    ),
                  ],
                ),
                if (preview != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    key: const ValueKey('milestone-preview'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: accentSoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        OccasionArtwork(
                          art: OccasionArt.forRecord(fields),
                          plain: milestoneGentle(fields),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Next time',
                                style: TextStyle(
                                  color: muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                preview,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                CoralButton(
                  label: widget.initial == null
                      ? 'Add milestone'
                      : 'Save milestone',
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
