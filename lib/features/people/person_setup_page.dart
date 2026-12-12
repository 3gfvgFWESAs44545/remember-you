import 'package:flutter/material.dart';

import '../../app/date_style.dart';
import '../../app/design.dart';
import '../../app/ry_icons.dart';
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

/// Adds a person, or changes one, in two short steps: who they are, then
/// which occasions you buy them presents for. Returns the person's id once
/// saved, or null if nothing was saved.
Future<int?> setUpPerson(
  BuildContext context,
  ShoppingDatabase database, {
  HouseholdRecord? person,
}) async {
  final preferences = await loadPeoplePreferences(database);
  if (!context.mounted) return null;
  final fields = await Navigator.of(context).push<Map<String, String>>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PersonSetupPage(person: person, preferences: preferences),
    ),
  );
  if (fields == null) return null;
  if (person != null) {
    await database.saveRecord(
      RecordKind.people,
      {...person.fields, ...fields},
      id: person.id,
      expected: person.fields,
    );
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
  await addDueGiftTasks(database);
  return added?.id;
}

class PersonSetupPage extends StatefulWidget {
  const PersonSetupPage({super.key, this.person, required this.preferences});

  final HouseholdRecord? person;
  final PeoplePreferences preferences;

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
      : giftOccasionsOf(_saved);
  var _step = 0;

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
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) setState(() => _step = 0);
    },
    child: Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        backgroundColor: paper,
        leading: _step == 0
            ? const CloseButton()
            : BackButton(onPressed: () => setState(() => _step = 0)),
        title: Text(
          '${widget.person == null ? 'New person' : 'Edit person'} · ${_step + 1} of 2',
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: _step == 0 ? _who(context) : _gifts(context),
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
        const Text(
          'Tick every occasion you get them something for.',
          style: TextStyle(color: muted),
        ),
        const SizedBox(height: 16),
        SettingsGroup(
          children: [
            for (final occasion in GiftOccasion.values)
              CheckboxListTile(
                secondary: RyIconTile(occasion.iconKey, size: 36),
                title: Text(occasion.label),
                subtitle: occasion == GiftOccasion.birthday && !_hasBirthday
                    ? const Text('Add their birthday on the last step first')
                    : null,
                value: _occasions.contains(occasion),
                onChanged: occasion == GiftOccasion.birthday && !_hasBirthday
                    ? null
                    : (ticked) => setState(() {
                        _occasions = {..._occasions};
                        ticked == true
                            ? _occasions.add(occasion)
                            : _occasions.remove(occasion);
                      }),
              ),
          ],
        ),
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
                const Icon(Icons.auto_awesome_outlined, color: accent),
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
        CoralButton(
          label: widget.person == null ? 'Save person' : 'Save changes',
          onPressed: _save,
        ),
      ],
    );
  }
}
