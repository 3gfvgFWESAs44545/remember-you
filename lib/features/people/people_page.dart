import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../app/ry_icons.dart';
import '../../data/shopping_database.dart';
import '../lists/task_editor_page.dart';
import '../planning/occasion_plan_page.dart' show isGiftOutstanding;
import '../planning/planning_page.dart';
import 'add_chooser.dart';
import 'people_gifts.dart';
import 'person_setup_page.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _monthsShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _shortDate(DateTime date) =>
    '${_weekdays[date.weekday - 1]} ${date.day} ${_monthsShort[date.month - 1]}';

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// "Sister · birthday Tue 16 Dec", or just the relationship.
String personSummary(Map<String, String> person, DateTime today) {
  final birthday = GiftOccasion.birthday.next(person, today);
  return [
    if ((person['relationship'] ?? '').isNotEmpty) person['relationship']!,
    if (birthday != null) 'birthday ${_shortDate(birthday)}',
  ].join(' · ');
}

/// "Turns 34 on Tuesday", "Birthday is today" or "Birthday Tue 16 Dec".
String? birthdayLine(Map<String, String> person, DateTime today) {
  final saved = DateTime.tryParse(person['date'] ?? '');
  final next = GiftOccasion.birthday.next(person, today);
  if (saved == null || next == null) return null;
  final days = DateTime.utc(
    next.year,
    next.month,
    next.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  final age = saved.year > unknownBirthYear ? next.year - saved.year : null;
  final when = switch (days) {
    0 => 'today',
    1 => 'tomorrow',
    < 7 => 'on ${_weekdayNames[next.weekday - 1]}',
    _ => 'on ${_shortDate(next)}',
  };
  return age == null ? 'Birthday $when' : 'Turns $age $when';
}

/// Everyone you buy for and celebrate, grouped by how you know them.
class PeoplePage extends StatefulWidget {
  const PeoplePage({super.key, required this.database, this.addOnOpen = false});

  final ShoppingDatabase database;
  final bool addOnOpen;

  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

enum _PeopleFilter { all, family, friends, giftsDue }

class _PeoplePageState extends State<PeoplePage> {
  late var _people = _load();
  var _filter = _PeopleFilter.all;
  StreamSubscription<void>? _sharedChanges;

  Future<(List<HouseholdRecord>, Set<int>)> _load() async {
    final people = await widget.database.loadRecords(RecordKind.people);
    final tasks = await widget.database.loadRecords(RecordKind.tasks);
    final giftsDue = {
      for (final task in tasks)
        if ((task.fields['autoGift'] ?? '').isNotEmpty &&
            task.fields['complete'] != 'yes')
          ?int.tryParse(task.fields['personId'] ?? ''),
    };
    final today = _today();
    people.sort((a, b) {
      final left = GiftOccasion.birthday.next(a.fields, today);
      final right = GiftOccasion.birthday.next(b.fields, today);
      if (left != null && right != null && left != right) {
        return left.compareTo(right);
      }
      if ((left == null) != (right == null)) return left == null ? 1 : -1;
      return (a.fields['title'] ?? '').toLowerCase().compareTo(
        (b.fields['title'] ?? '').toLowerCase(),
      );
    });
    return (people, giftsDue);
  }

  void _reload() => setState(() {
    _people = _load();
  });

  @override
  void initState() {
    super.initState();
    _sharedChanges = widget.database.sharedUpdates.listen((_) {
      if (mounted) _reload();
    });
    if (widget.addOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _add();
      });
    }
  }

  @override
  void dispose() {
    _sharedChanges?.cancel();
    super.dispose();
  }

  Future<void> _add() async {
    final id = await setUpPerson(context, widget.database);
    if (!mounted) return;
    _reload();
    if (id != null) await _open(id);
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PersonPage(database: widget.database, personId: id),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PeopleSettingsPage(database: widget.database),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: paper,
    appBar: AppBar(backgroundColor: paper),
    floatingActionButton: FloatingActionButton(
      tooltip: 'Add a person',
      onPressed: _add,
      backgroundColor: ink,
      foregroundColor: Colors.white,
      shape: const CircleBorder(),
      child: const Icon(Icons.person_add_alt_1_outlined),
    ),
    body: FutureBuilder(
      future: _people,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final today = _today();
        bool matches(HouseholdRecord person) => switch (_filter) {
          _PeopleFilter.all => true,
          _PeopleFilter.family => person.fields['group'] == 'Family',
          _PeopleFilter.friends => person.fields['group'] == 'Friend',
          _PeopleFilter.giftsDue => data!.$2.contains(person.id),
        };
        final visible = data?.$1.where(matches).toList() ?? const [];
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 100),
              children: [
                PageHeader(
                  title: 'People',
                  subtitle: 'Everyone you buy for and celebrate',
                  actions: [
                    CircleIconButton(
                      icon: Icons.settings_outlined,
                      tooltip: 'People settings: gift tasks and occasions',
                      onPressed: _openSettings,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (snapshot.hasError)
                  OutlinedButton(
                    onPressed: _reload,
                    child: const Text('Could not load people. Retry'),
                  )
                else if (data == null)
                  const LinearProgressIndicator()
                else if (data.$1.isEmpty)
                  Card(
                    child: ListTile(
                      leading: const RyIconTile('section-people'),
                      title: const Text('No one here yet'),
                      subtitle: const Text(
                        'Add the people you buy presents for.',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _add,
                    ),
                  )
                else ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final filter in _PeopleFilter.values)
                        ChoiceChip(
                          label: Text(switch (filter) {
                            _PeopleFilter.all => 'All',
                            _PeopleFilter.family => 'Family',
                            _PeopleFilter.friends => 'Friends',
                            _PeopleFilter.giftsDue => 'Gifts due',
                          }),
                          selected: _filter == filter,
                          onSelected: (_) => setState(() => _filter = filter),
                        ),
                    ],
                  ),
                  if (visible.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No one in this view.'),
                    ),
                  for (final group in [...personGroups, ''])
                    if (visible.where((p) => _groupOf(p) == group).toList()
                        case final members when members.isNotEmpty) ...[
                      SettingsLabel(personGroupHeading(group)),
                      SettingsGroup(
                        children: [
                          for (final person in members)
                            _PersonRow(
                              person: person,
                              today: today,
                              giftDue: data.$2.contains(person.id),
                              onTap: () => _open(person.id),
                            ),
                        ],
                      ),
                    ],
                ],
              ],
            ),
          ),
        );
      },
    ),
  );

  static String _groupOf(HouseholdRecord person) {
    final group = person.fields['group'] ?? '';
    return personGroups.contains(group) && group != 'Other' ? group : '';
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.person,
    required this.today,
    required this.giftDue,
    required this.onTap,
  });

  final HouseholdRecord person;
  final DateTime today;
  final bool giftDue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final summary = personSummary(person.fields, today);
    final occasions = giftOccasionsOf(person.fields);
    return ListTile(
      key: ValueKey('person-${person.id}'),
      leading: _Initial(person.fields['title'] ?? ''),
      title: Text(person.fields['title'] ?? ''),
      subtitle: summary.isEmpty && !giftDue
          ? null
          : Text(
              [
                if (summary.isNotEmpty) summary,
                if (giftDue) 'gift to sort',
              ].join(' · '),
            ),
      trailing: occasions.isEmpty
          ? const Icon(Icons.chevron_right_rounded)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final occasion in occasions.take(3))
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: RyIconTile(occasion.iconKey, size: 24),
                  ),
              ],
            ),
      onTap: onTap,
    );
  }
}

class _Initial extends StatelessWidget {
  const _Initial(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    backgroundColor: AreaColour.birthdays.background,
    foregroundColor: AreaColour.birthdays.foreground,
    child: Text(
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
      style: const TextStyle(fontWeight: FontWeight.w800),
    ),
  );
}

/// One person: their birthday, the occasions you buy for, and their gifts
/// and tasks.
class PersonPage extends StatefulWidget {
  const PersonPage({super.key, required this.database, required this.personId});

  final ShoppingDatabase database;
  final int personId;

  @override
  State<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends State<PersonPage> {
  late var _data = _load();
  var _showTasks = false;

  Future<
    ({
      HouseholdRecord? person,
      List<HouseholdRecord> gifts,
      List<HouseholdRecord> tasks,
    })
  >
  _load() async {
    final id = '${widget.personId}';
    final people = await widget.database.loadRecords(RecordKind.people);
    final gifts = await widget.database.loadRecords(RecordKind.gifts);
    final tasks = await widget.database.loadRecords(RecordKind.tasks);
    return (
      person: people.where((p) => p.id == widget.personId).firstOrNull,
      gifts: gifts.where((g) => g.fields['personId'] == id).toList(),
      tasks:
          [
            for (final task in tasks)
              if (task.fields['personId'] == id) task,
          ]..sort((a, b) {
            final done = (a.fields['complete'] ?? '').compareTo(
              b.fields['complete'] ?? '',
            );
            if (done != 0) return done;
            return (a.fields['date'] ?? '9999').compareTo(
              b.fields['date'] ?? '9999',
            );
          }),
    );
  }

  void _reload() => setState(() {
    _data = _load();
  });

  Future<void> _edit(HouseholdRecord person) async {
    await setUpPerson(context, widget.database, person: person);
    if (mounted) _reload();
  }

  Future<void> _delete(HouseholdRecord person) async {
    final name = person.fields['title'];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete $name?'),
        content: const Text('Their gift ideas and tasks stay in your lists.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: coral),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.database.deleteRecord(
      RecordKind.people,
      person.id,
      expected: person.fields,
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _addGift(HouseholdRecord person) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlanningPage(
          database: widget.database,
          kind: RecordKind.gifts,
          title: 'Gift ideas',
          icon: Icons.card_giftcard_rounded,
          tint: const Color(0xffeae2f5),
          giftRecipient: person,
          addOnOpen: true,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openGifts(HouseholdRecord person) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlanningPage(
          database: widget.database,
          kind: RecordKind.gifts,
          title: 'Gift ideas',
          icon: Icons.card_giftcard_rounded,
          tint: const Color(0xffeae2f5),
          giftRecipient: person,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _addTask() async {
    await editTask(context, widget.database, personId: widget.personId);
    if (mounted) {
      setState(() => _showTasks = true);
      _reload();
    }
  }

  Future<void> _editTask(HouseholdRecord task) async {
    await editTask(context, widget.database, record: task);
    if (mounted) _reload();
  }

  Future<void> _toggleTask(HouseholdRecord task) async {
    await widget.database.saveRecord(
      RecordKind.tasks,
      {
        ...task.fields,
        'complete': task.fields['complete'] == 'yes' ? '' : 'yes',
      },
      id: task.id,
      expected: task.fields,
    );
    if (mounted) _reload();
  }

  Future<void> _chooseAdd(HouseholdRecord person) async {
    final choice = await showAddChooser(
      context,
      forName: person.fields['title'],
    );
    if (!mounted) return;
    switch (choice) {
      case 'gift':
        await _addGift(person);
      case 'task':
        await _addTask();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _data,
    builder: (context, snapshot) {
      final data = snapshot.data;
      final person = data?.person;
      return Scaffold(
        backgroundColor: paper,
        appBar: AppBar(
          backgroundColor: paper,
          actions: [
            if (person != null) ...[
              IconButton(
                tooltip: 'Edit ${person.fields['title']}',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(person),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (_) => _delete(person),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('Delete person')),
                ],
              ),
            ],
          ],
        ),
        floatingActionButton: person == null
            ? null
            : FloatingActionButton(
                tooltip: 'Add for ${person.fields['title']}',
                onPressed: () => _chooseAdd(person),
                backgroundColor: ink,
                foregroundColor: Colors.white,
                shape: const CircleBorder(),
                child: const Icon(Icons.add),
              ),
        body: snapshot.hasError
            ? Center(
                child: OutlinedButton(
                  onPressed: _reload,
                  child: const Text('Could not load this person. Retry'),
                ),
              )
            : data == null
            ? const Center(child: CircularProgressIndicator())
            : person == null
            ? const Center(child: Text('This person has been removed.'))
            : _body(context, person, data.gifts, data.tasks),
      );
    },
  );

  Widget _body(
    BuildContext context,
    HouseholdRecord person,
    List<HouseholdRecord> gifts,
    List<HouseholdRecord> tasks,
  ) {
    final today = _today();
    final fields = person.fields;
    final name = fields['title'] ?? '';
    final occasions = giftOccasionsOf(fields);
    final line = birthdayLine(fields, today);
    final about = [
      if ((fields['relationship'] ?? '').isNotEmpty) fields['relationship']!,
      if ((fields['group'] ?? '').isNotEmpty &&
          fields['group']!.toLowerCase() !=
              (fields['relationship'] ?? '').toLowerCase())
        fields['group']!,
    ].join(' · ');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 100),
          children: [
            Row(
              children: [
                SizedBox.square(
                  dimension: 64,
                  child: FittedBox(child: _Initial(name)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          name,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (about.isNotEmpty)
                        Text(about, style: const TextStyle(color: muted)),
                    ],
                  ),
                ),
              ],
            ),
            if (line != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: porcelain,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: rule),
                ),
                child: Row(
                  children: [
                    const RyIconTile('birthday', size: 36),
                    const SizedBox(width: 12),
                    Text(
                      line,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SettingsLabel('I buy presents for'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final occasion in occasions)
                  Chip(
                    avatar: RyIconTile(occasion.iconKey, size: 22),
                    label: Text(occasion.label),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(
                    occasions.isEmpty ? 'Choose occasions' : 'Change',
                  ),
                  onPressed: () => _edit(person),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text('Gifts (${gifts.length})'),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(
                    'Tasks (${tasks.where((t) => t.fields['complete'] != 'yes').length})',
                  ),
                ),
              ],
              selected: {_showTasks},
              showSelectedIcon: false,
              onSelectionChanged: (value) =>
                  setState(() => _showTasks = value.first),
            ),
            const SizedBox(height: 12),
            if (!_showTasks) ...[
              if (gifts.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No gift ideas yet.'),
                )
              else
                SettingsGroup(
                  children: [
                    for (final gift in gifts)
                      ListTile(
                        leading: const RyIconTile('section-gifts', size: 36),
                        title: Text(gift.fields['title'] ?? ''),
                        subtitle: Text(
                          [
                            if ((gift.fields['occasion'] ?? '').isNotEmpty)
                              gift.fields['occasion']!,
                            isGiftOutstanding(gift) ? 'Idea' : 'Bought',
                          ].join(' · '),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _openGifts(person),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _addGift(person),
                icon: const Icon(Icons.card_giftcard_rounded),
                label: const Text('Add gift'),
              ),
            ] else ...[
              if (tasks.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No tasks for them yet.'),
                )
              else
                SettingsGroup(
                  children: [
                    for (final task in tasks)
                      ListTile(
                        key: ValueKey('person-task-${task.id}'),
                        leading: Checkbox(
                          value: task.fields['complete'] == 'yes',
                          onChanged: (_) => _toggleTask(task),
                        ),
                        title: Text(
                          task.fields['title'] ?? '',
                          style: task.fields['complete'] == 'yes'
                              ? const TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                  color: muted,
                                )
                              : null,
                        ),
                        subtitle: Text(
                          [
                            if (DateTime.tryParse(task.fields['date'] ?? '')
                                case final date?)
                              'Due ${_shortDate(date)}',
                            if ((task.fields['autoGift'] ?? '').isNotEmpty)
                              'Auto',
                          ].join(' · '),
                        ),
                        onTap: () => _editTask(task),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _addTask,
                icon: const Icon(Icons.add_task_rounded),
                label: const Text('Add task'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Settings for People: the yearly gift tasks and default occasions.
class PeopleSettingsPage extends StatefulWidget {
  const PeopleSettingsPage({super.key, required this.database});

  final ShoppingDatabase database;

  @override
  State<PeopleSettingsPage> createState() => _PeopleSettingsPageState();
}

class _PeopleSettingsPageState extends State<PeopleSettingsPage> {
  late var _preferences = loadPeoplePreferences(widget.database);

  Future<void> _write(String key, String value) async {
    await widget.database.writeSetting(key, value);
    if (mounted) {
      setState(() {
        _preferences = loadPeoplePreferences(widget.database);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: paper,
    appBar: AppBar(backgroundColor: paper, title: const Text('People')),
    body: FutureBuilder(
      future: _preferences,
      builder: (context, snapshot) {
        final prefs = snapshot.data;
        if (prefs == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 40),
              children: [
                const SettingsLabel('Gift tasks'),
                SettingsGroup(
                  children: [
                    SwitchListTile(
                      title: const Text('Add gift tasks automatically'),
                      subtitle: const Text(
                        '“Arrange and buy a gift” for each occasion you tick '
                        'on a person',
                      ),
                      value: prefs.autoGiftTasks,
                      onChanged: (on) =>
                          _write(peopleAutoGiftTasksKey, on ? 'yes' : 'no'),
                    ),
                    if (prefs.autoGiftTasks) ...[
                      ListTile(
                        title: const Text('Add them'),
                        trailing: DropdownButton<int>(
                          value: prefs.leadDays,
                          underline: const SizedBox.shrink(),
                          items: [
                            for (final days in {
                              14,
                              21,
                              28,
                              42,
                              56,
                              prefs.leadDays,
                            })
                              DropdownMenuItem(
                                value: days,
                                child: Text(
                                  days % 7 == 0
                                      ? '${days ~/ 7} weeks before'
                                      : '$days days before',
                                ),
                              ),
                          ],
                          onChanged: (days) =>
                              _write(peopleGiftLeadDaysKey, '$days'),
                        ),
                      ),
                      ListTile(
                        title: const Text('Due'),
                        trailing: DropdownButton<int>(
                          value: prefs.dueDays,
                          underline: const SizedBox.shrink(),
                          items: [
                            for (final days in {0, 3, 5, 7, 14, prefs.dueDays})
                              DropdownMenuItem(
                                value: days,
                                child: Text(
                                  days == 0
                                      ? 'On the day'
                                      : '$days days before',
                                ),
                              ),
                          ],
                          onChanged: (days) =>
                              _write(peopleGiftDueDaysKey, '$days'),
                        ),
                      ),
                      if (widget.database.sharedShopping)
                        SwitchListTile(
                          title: const Text('Assign to me'),
                          value: prefs.assignToMe,
                          onChanged: (on) =>
                              _write(peopleGiftAssignKey, on ? 'me' : 'nobody'),
                        ),
                    ],
                  ],
                ),
                const SettingsLabel('New people'),
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                  child: Text(
                    'These are ticked when you add someone.',
                    style: TextStyle(color: muted),
                  ),
                ),
                SettingsGroup(
                  children: [
                    for (final occasion in GiftOccasion.values)
                      CheckboxListTile(
                        secondary: RyIconTile(occasion.iconKey, size: 32),
                        title: Text(occasion.label),
                        value: prefs.defaultOccasions.contains(occasion),
                        onChanged: (ticked) => _write(
                          peopleDefaultOccasionsKey,
                          giftOccasionsValue({
                            ...prefs.defaultOccasions.where(
                              (o) => o != occasion,
                            ),
                            if (ticked == true) occasion,
                          }),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
