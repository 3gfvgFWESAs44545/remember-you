import 'package:material_ui/material_ui.dart';

import '../../app/date_style.dart';
import '../../app/design.dart';
import '../../app/ry_icons.dart';
import '../../data/keep_in_touch.dart';
import '../../data/occasion_calendar.dart';
import '../../data/shopping_database.dart';
import 'people_gifts.dart';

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

/// The year saved for a birthday whose year isn't known. Ages are only shown
/// for years after it.
const unknownBirthYear = 1900;

/// Adds a person, or changes one, in three short steps: who they are, which
/// occasions you buy them presents for, and whether to keep in touch. Returns the person's id once
/// saved, or null if nothing was saved.
Future<int?> setUpPerson(
  BuildContext context,
  ShoppingDatabase database, {
  HouseholdRecord? person,
  int step = 0,
}) async {
  final preferences = await loadPeoplePreferences(database);
  final keepPreferences = await loadKeepInTouchPreferences(database);
  final keep = person == null
      ? null
      : (await database.loadKeepInTouch())[person.id];
  if (!context.mounted) return null;
  final result = await Navigator.of(context).push<Map<String, String>>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PersonSetupPage(
        person: person,
        preferences: preferences,
        keepInTouch: keep,
        keepPreferences: keepPreferences,
        initialStep: person == null ? 0 : step,
      ),
    ),
  );
  if (result == null) return null;
  final fields = {
    for (final entry in result.entries)
      if (!entry.key.startsWith('_kit')) entry.key: entry.value,
  };
  Future<void> saveKeep(int id) async {
    final saved = (await database.loadRecords(
      RecordKind.people,
    )).where((record) => record.id == id).firstOrNull;
    if (saved == null) return;
    if (result['_kit'] != 'yes') {
      await database.stopKeepingInTouch(id);
      return;
    }
    await database.saveKeepInTouch(
      saved,
      gapDays: int.tryParse(result['_kitGap'] ?? '') ?? 30,
      counts: {
        for (final name in (result['_kitCounts'] ?? '').split(','))
          ?CatchUpWay.values.asNameMap()[name],
      },
      lastCatchUp: DateTime.tryParse(result['_kitLast'] ?? ''),
    );
  }

  if (person != null) {
    await database.saveRecord(
      RecordKind.people,
      {...person.fields, ...fields},
      id: person.id,
      expected: person.fields,
    );
    await saveKeep(person.id);
    await addDueGiftTasks(database);
    return person.id;
  }
  final before = {
    for (final record in await database.loadRecords(RecordKind.people))
      record.id,
  };
  await database.saveRecord(RecordKind.people, fields);
  final added = (await database.loadRecords(
    RecordKind.people,
  )).where((record) => !before.contains(record.id)).firstOrNull;
  if (added != null) await saveKeep(added.id);
  await addDueGiftTasks(database);
  return added?.id;
}

class PersonSetupPage extends StatefulWidget {
  const PersonSetupPage({
    super.key,
    this.person,
    required this.preferences,
    this.keepInTouch,
    this.keepPreferences,
    this.initialStep = 0,
  });

  /// Opens on a later step, such as Keep in touch, when editing.
  final int initialStep;

  final HouseholdRecord? person;
  final PeoplePreferences preferences;
  final KeepInTouch? keepInTouch;
  final KeepInTouchPreferences? keepPreferences;

  @override
  State<PersonSetupPage> createState() => _PersonSetupPageState();
}

class _PersonSetupPageState extends State<PersonSetupPage> {
  late final Map<String, String> _saved = widget.person?.fields ?? const {};
  late final _name = TextEditingController(text: _saved['title']);
  late final _relationship = TextEditingController(
    text: _saved['relationship'],
  );
  late final _interests = TextEditingController(text: _saved['interests']);
  late final _year = TextEditingController();
  late var _group = _saved['group'] ?? '';
  int? _day;
  int? _month;
  late var _occasions = widget.person == null
      ? {...widget.preferences.defaultOccasions}
      : giftOccasionsOf(_saved, widget.preferences.occasions);
  late var _step = widget.initialStep;
  late var _keep =
      widget.keepInTouch != null ||
      (widget.person == null && (widget.keepPreferences?.defaultOn ?? false));
  late var _gap =
      widget.keepInTouch?.gapDays ?? widget.keepPreferences?.defaultGap ?? 30;
  late var _counts = {
    ...?widget.keepInTouch?.counts,
    if (widget.keepInTouch == null) ...defaultCatchUpWays,
  };
  DateTime? _lastCatchUp;

  @override
  void initState() {
    super.initState();
    if (DateTime.tryParse(_saved['date'] ?? '') case final date?) {
      _day = date.day;
      _month = date.month;
      if (date.year > unknownBirthYear) _year.text = '${date.year}';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _relationship.dispose();
    _interests.dispose();
    _year.dispose();
    super.dispose();
  }

  String get _firstName {
    final name = _name.text.trim();
    return name.isEmpty ? 'them' : name.split(RegExp(r'\s+')).first;
  }

  bool get _hasBirthday => _day != null && _month != null;

  String? get _birthday {
    if (!_hasBirthday) return null;
    final year = int.tryParse(_year.text.trim()) ?? unknownBirthYear;
    final lastDay = DateTime(year, _month! + 1, 0).day;
    return dateValue(
      DateTime(year, _month!, _day! > lastDay ? lastDay : _day!),
    );
  }

  void _next() {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Add their name first.')));
      return;
    }
    setState(() {
      _step = 1;
      if (!_hasBirthday) _occasions.remove(GiftOccasion.birthday);
    });
  }

  void _save() {
    Navigator.pop(context, {
      'title': _name.text.trim(),
      'group': _group,
      'relationship': _relationship.text.trim(),
      'interests': _interests.text.trim(),
      'date': _birthday ?? '',
      'giftOccasions': giftOccasionsValue(_occasions),
      '_kit': _keep ? 'yes' : 'no',
      '_kitGap': '$_gap',
      '_kitCounts': _counts.map((way) => way.name).join(','),
      if (_lastCatchUp != null) '_kitLast': dateValue(_lastCatchUp!),
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step <= widget.initialStep,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) setState(() => _step--);
    },
    child: Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        backgroundColor: paper,
        leading: _step <= widget.initialStep
            ? const CloseButton()
            : BackButton(onPressed: () => setState(() => _step--)),
        title: Text(
          '${widget.person == null ? 'New person' : 'Edit person'} · ${_step + 1} of 3',
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: switch (_step) {
              0 => _who(context),
              1 => _gifts(context),
              _ => _keepInTouch(context),
            },
          ),
        ),
      ),
    ),
  );

  Widget _heading(String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
    ),
  );

  Widget get _dayField => SizedBox(
    width: 92,
    child: DropdownButtonFormField<int>(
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

  Widget _who(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
    children: [
      _heading('Who are you adding?'),
      const SizedBox(height: 18),
      TextField(
        controller: _name,
        autofocus: widget.person == null,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Name'),
        onChanged: (_) => setState(() {}),
      ),
      const SettingsLabel('How do you know them?'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final group in personGroups)
            ChoiceChip(
              label: Text(group),
              selected: _group == group,
              onSelected: (selected) =>
                  setState(() => _group = selected ? group : ''),
            ),
        ],
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _relationship,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Relationship (optional)',
          hintText: 'For example, sister or best friend',
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _interests,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Interests (optional)',
          hintText: 'For example, gardening and crime novels',
        ),
      ),
      const SettingsLabel('Birthday (optional)'),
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
              controller: _year,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: const InputDecoration(
                labelText: 'Year',
                counterText: '',
              ),
            ),
          ),
        ],
      ),
      if (_hasBirthday)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() {
              _day = null;
              _month = null;
              _year.clear();
            }),
            child: const Text('Clear birthday'),
          ),
        ),
      const SizedBox(height: 24),
      CoralButton(label: 'Next', onPressed: _next),
    ],
  );

  Widget _gifts(BuildContext context) {
    final weeks = widget.preferences.leadDays % 7 == 0
        ? '${widget.preferences.leadDays ~/ 7} weeks'
        : '${widget.preferences.leadDays} days';
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        _heading('When do you buy $_firstName presents?'),
        const SizedBox(height: 6),
        Text(
          'Tick every occasion you get them something for.',
          style: TextStyle(color: muted),
        ),
        const SizedBox(height: 16),
        Wrap(
          key: const ValueKey('gift-occasions'),
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final occasion in widget.preferences.occasions)
              FilterChip(
                avatar: RyIconTile(occasion.iconKey, size: 24),
                label: Text(occasion.label),
                selected: _occasions.contains(occasion),
                onSelected: occasion == GiftOccasion.birthday && !_hasBirthday
                    ? null
                    : (ticked) => setState(() {
                        _occasions = {..._occasions};
                        ticked
                            ? _occasions.add(occasion)
                            : _occasions.remove(occasion);
                      }),
              ),
          ],
        ),
        if (!_hasBirthday) ...[
          const SizedBox(height: 10),
          Text(
            'To tick Birthday, go back a step and add their birthday.',
            style: TextStyle(color: muted),
          ),
        ],
        const SizedBox(height: 14),
        if (widget.preferences.autoGiftTasks)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: accentSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.auto_awesome_outlined, color: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Every year, $weeks before each one, we’ll add a task: '
                    '“Arrange and buy a gift for ${_name.text.trim()}”.',
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 24),
        CoralButton(label: 'Next', onPressed: () => setState(() => _step = 2)),
      ],
    );
  }

  Widget _keepInTouch(BuildContext context) {
    final last = _lastCatchUp ?? widget.keepInTouch?.last;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        _heading('Keep in touch with $_firstName?'),
        const SizedBox(height: 6),
        Text(
          'We’ll nudge you when it’s been a while, and show $_firstName on '
          'People and Home.',
          style: TextStyle(color: muted),
        ),
        const SizedBox(height: 16),
        SettingsGroup(
          children: [
            SwitchListTile(
              key: const ValueKey('keep-in-touch-switch'),
              secondary: AreaTile(
                icon: Icons.forum_outlined,
                size: 40,
                colour: AreaColour.lists,
              ),
              title: const Text('Keep in touch'),
              value: _keep,
              onChanged: (on) => setState(() => _keep = on),
            ),
          ],
        ),
        if (_keep) ...[
          const SettingsLabel('How often?'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final days in {...keepInTouchGaps, _gap})
                ChoiceChip(
                  label: Text(keepInTouchGapLabel(days)),
                  selected: _gap == days,
                  onSelected: (_) => setState(() => _gap = days),
                ),
            ],
          ),
          const SettingsLabel('What counts as keeping in touch?'),
          Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              'A quick message can count, or only seeing them in person.',
              style: TextStyle(color: muted),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final way in CatchUpWay.values)
                FilterChip(
                  label: Text(way.countsLabel),
                  selected: _counts.contains(way),
                  onSelected: (on) => setState(() {
                    final next = {..._counts};
                    on ? next.add(way) : next.remove(way);
                    if (next.isNotEmpty) _counts = next;
                  }),
                ),
            ],
          ),
          if (widget.keepInTouch == null) ...[
            const SettingsLabel('When did you last catch up?'),
            SettingsGroup(
              children: [
                ListTile(
                  title: Text(
                    last == null
                        ? 'Not sure, start from today'
                        : MaterialLocalizations.of(
                            context,
                          ).formatMediumDate(last),
                  ),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: () async {
                    final today = DateUtils.dateOnly(DateTime.now());
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: last ?? today,
                      firstDate: DateTime(today.year - 5),
                      lastDate: today,
                    );
                    if (picked != null) setState(() => _lastCatchUp = picked);
                  },
                ),
              ],
            ),
          ],
        ],
        const SizedBox(height: 24),
        CoralButton(
          label: widget.person == null ? 'Save person' : 'Save changes',
          onPressed: _save,
        ),
      ],
    );
  }
}
