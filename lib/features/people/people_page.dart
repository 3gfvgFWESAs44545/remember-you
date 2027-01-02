import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../occasions/gift_art.dart';
import '../occasions/gift_sheet.dart';
import '../../app/painted_tile.dart';
import '../../app/date_style.dart';
import '../../app/design.dart';
import '../../app/festive_art.dart';
import '../../app/festive_cards.dart';
import '../../app/item_sheet.dart';
import '../../app/list_menu.dart';
import '../../app/palette.dart';
import '../../app/quick_add.dart';
import '../../app/ry_icons.dart';
import '../../data/keep_in_touch.dart';
import '../../data/app_database.dart';
import '../../data/extra_tools.dart';
import '../../data/gift_tick.dart';
import '../../data/milestones.dart';
import '../../log_error.dart';
import '../occasions/occasion_art.dart';
import 'milestone_editor.dart';
import '../lists/task_editor.dart';
import '../lists/optional_list_page.dart';
import '../lists/wish_editor.dart';
import 'about_you_page.dart';
import 'birthday_settings_page.dart';
import '../../data/task_repeat.dart';
import '../../data/occasion_rollover.dart';
import '../occasions/planning_page.dart';
import 'keep_in_touch_widgets.dart';
import 'people_gifts.dart';
import 'person_setup_page.dart';

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _shortDate(DateTime date) => shortDayDate(date);

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// "Turns 34 on Tuesday", "Birthday is today" or "Birthday Tue 16 Dec".
String? birthdayLine(
  Map<String, String> person,
  DateTime today, {
  bool showAge = true,
}) {
  final saved = DateTime.tryParse(person['date'] ?? '');
  final next = GiftOccasion.birthday.next(person, today);
  if (saved == null || next == null) return null;
  final days = DateTime.utc(
    next.year,
    next.month,
    next.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  final age = showAge && saved.year > unknownBirthYear
      ? next.year - saved.year
      : null;
  final when = switch (days) {
    0 => 'today',
    1 => 'tomorrow',
    < 7 => 'on ${_weekdayNames[next.weekday - 1]}',
    _ => 'on ${_shortDate(next)}',
  };
  return age == null ? 'Birthday $when' : 'Turns $age $when';
}

/// Someone's birthday plan: tasks, gifts, notes and history for this year.
Widget birthdayPlanPage({
  required AppDatabase database,
  required int personId,
  AppDatabase? reminderPreferences,
  Future<void> Function()? onRecordsChanged,
}) => PlanningPage(
  database: database,
  kind: RecordKind.people,
  title: 'People',
  icon: Icons.people_outline_rounded,
  tint: washFor(const Color(0xffffead6)),
  openBirthdayId: personId,
  reminderPreferences: reminderPreferences,
  onRecordsChanged: onRecordsChanged,
);

/// Everyone you buy for and celebrate, grouped by how you know them, with
/// their birthdays.
class PeoplePage extends StatefulWidget {
  const PeoplePage({
    super.key,
    required this.database,
    this.addOnOpen = false,
    this.embedded = false,
    this.openBirthdayId,
    this.reminderPreferences,
    this.onRecordsChanged,
  });

  final AppDatabase database;
  final bool addOnOpen;

  /// Shown as a tab, without its own app bar.
  final bool embedded;

  /// Opens straight onto this person's birthday plan.
  final int? openBirthdayId;
  final AppDatabase? reminderPreferences;
  final Future<void> Function()? onRecordsChanged;

  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

enum _PeopleFilter { all, family, friends, keepInTouch, giftsDue }

class _PeoplePageState extends State<PeoplePage> {
  late var _people = _load();
  var _occasionChoices = giftOccasionChoices(const []);
  var _filter = _PeopleFilter.all;
  var _showAges = true;

  /// Which person whoever uses this phone is, in a household.
  int? _me;
  StreamSubscription<void>? _sharedChanges;

  Future<(List<HouseholdRecord>, Set<int>, Map<int, KeepInTouch>)>
  _load() async {
    final people = await widget.database.loadRecords(RecordKind.people);
    final tasks = await widget.database.loadRecords(RecordKind.tasks);
    _occasionChoices = await loadGiftOccasionChoices(widget.database);
    _me = (await widget.database.loadMyself())?.id;
    _showAges = await widget.database.readSetting(birthdaysShowAgeKey) != 'no';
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
    final ids = {for (final person in people) person.id};
    final keep = {
      for (final entry in (await widget.database.loadKeepInTouch()).entries)
        if (ids.contains(entry.key)) entry.key: entry.value,
    };
    return (people, giftsDue, keep);
  }

  void _reload() => setState(() {
    _people = _load();
  });

  @override
  void initState() {
    super.initState();
    QuickAdd.register(
      this,
      () => QuickAddTarget(
        primaryLabel: 'Add a person',
        primaryLeading: const PaintedTile('person'),
        onPrimary: _add,
      ),
    );
    _sharedChanges = widget.database.sharedUpdates.listen((_) {
      if (mounted) _reload();
    });
    if (widget.addOnOpen && widget.openBirthdayId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _add();
      });
    }
  }

  @override
  void dispose() {
    QuickAdd.unregister(this);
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
        builder: (_) => PersonPage(
          database: widget.database,
          personId: id,
          reminderPreferences: widget.reminderPreferences,
          onRecordsChanged: widget.onRecordsChanged,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openOptions() => showListMenu(
    context,
    title: 'People options',
    actions: [
      (
        art: 'section-gifts',
        label: 'All gift ideas',
        detail: 'For everyone, in one place',
        run: _openGiftIdeas,
      ),
      (
        art: 'menu-settings',
        label: 'People settings',
        detail: 'Birthdays, gift tasks, keeping in touch',
        run: _openSettings,
      ),
    ],
  );

  Future<void> _openGiftIdeas() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlanningPage(
          database: widget.database,
          kind: RecordKind.gifts,
          title: 'All gift ideas',
          icon: Icons.card_giftcard_rounded,
          tint: AreaColour.birthdays.background,
          onRecordsChanged: widget.onRecordsChanged,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PeopleSettingsPage(
          database: widget.database,
          reminderPreferences: widget.reminderPreferences,
          onChanged: widget.onRecordsChanged,
        ),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => switch (widget.openBirthdayId) {
    final int id => birthdayPlanPage(
      database: widget.database,
      personId: id,
      reminderPreferences: widget.reminderPreferences,
      onRecordsChanged: widget.onRecordsChanged,
    ),
    null => _buildList(context),
  };

  Widget _buildList(BuildContext context) => Scaffold(
    backgroundColor: paper,
    appBar: widget.embedded ? null : AppBar(backgroundColor: paper),
    body: FutureBuilder(
      future: _people,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final today = _today();
        bool matches(HouseholdRecord person) => switch (_filter) {
          _PeopleFilter.all => true,
          _PeopleFilter.family => person.fields['group'] == 'Family',
          _PeopleFilter.friends => person.fields['group'] == 'Friend',
          _PeopleFilter.keepInTouch => false,
          _PeopleFilter.giftsDue => data!.$2.contains(person.id),
        };
        final keep = data?.$3 ?? const <int, KeepInTouch>{};
        final names = {
          for (final person in data?.$1 ?? const <HouseholdRecord>[])
            person.id: person.fields['title'] ?? '',
        };
        final showKeep =
            keep.isNotEmpty &&
            (_filter == _PeopleFilter.all ||
                _filter == _PeopleFilter.keepInTouch);
        final dueCount = keep.values
            .where((item) => (item.daysLeft(today) ?? 1) <= 0)
            .length;
        final visible = data?.$1.where(matches).toList() ?? const [];
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                18,
                // Embedded pages have no app bar, so keep clear of the
                // status bar.
                widget.embedded ? 14 + MediaQuery.paddingOf(context).top : 0,
                18,
                100,
              ),
              children: [
                PageHeader(
                  title: 'People',
                  subtitle: 'Everyone you buy for and keep up with',
                  actions: [
                    ListMenuButton(
                      label: 'People options',
                      onPressed: _openOptions,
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
                  FestiveEmptyCard(
                    picture: 'people',
                    title: 'No one here yet',
                    subtitle: 'Add the people you buy presents for.',
                    onTap: _add,
                    plain: Card(
                      child: ListTile(
                        leading: const RyIconTile('section-people'),
                        title: const Text('No one here yet'),
                        subtitle: const Text(
                          'Add the people you buy presents for.',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _add,
                      ),
                    ),
                  )
                else ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final filter in _PeopleFilter.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(switch (filter) {
                                _PeopleFilter.all => 'All',
                                _PeopleFilter.family => 'Family',
                                _PeopleFilter.friends => 'Friends',
                                _PeopleFilter.keepInTouch => 'Keep in touch',
                                _PeopleFilter.giftsDue => 'Gifts due',
                              }),
                              selected: _filter == filter,
                              onSelected: (_) =>
                                  setState(() => _filter = filter),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (showKeep) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Keep in touch',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (dueCount > 0)
                            Text(
                              '$dueCount due',
                              style: TextStyle(
                                color: muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    SettingsGroup(
                      children: [
                        for (final entry in byDue(keep, today))
                          KeepInTouchRow(
                            key: ValueKey('keep-${entry.key}'),
                            name: names[entry.key] ?? '',
                            keep: entry.value,
                            today: today,
                            onTap: () => _open(entry.key),
                          ),
                      ],
                    ),
                  ],
                  if (_filter == _PeopleFilter.keepInTouch && keep.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No one yet. Open someone and tap Keep in touch.',
                      ),
                    ),
                  if (visible.isEmpty && _filter != _PeopleFilter.keepInTouch)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No one in this view.'),
                    ),
                  for (final group in [_householdGroup, ...personGroups, ''])
                    if (visible.where((p) => _groupOf(p) == group).toList()
                        case final members when members.isNotEmpty) ...[
                      // "Everyone else" only reads well beside other groups.
                      if (group.isNotEmpty ||
                          visible.any((p) => _groupOf(p) != ''))
                        SettingsLabel(
                          group == _householdGroup
                              ? 'Your household'
                              : personGroupHeading(group),
                        )
                      else if (showKeep)
                        const SettingsLabel('Everyone')
                      else
                        const SizedBox(height: 12),
                      SettingsGroup(
                        children: [
                          for (final person in members)
                            _PersonRow(
                              person: person,
                              me: person.id == _me,
                              today: today,
                              showAge: _showAges,
                              giftDue: data.$2.contains(person.id),
                              // What they buy you is their business.
                              occasions: person.id == _me
                                  ? const {}
                                  : giftOccasionsOf(
                                      person.fields,
                                      _occasionChoices,
                                    ),
                              keepInTouch: keep.containsKey(person.id),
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

  /// Members have a heading of their own, above the other groups.
  static const _householdGroup = 'household';

  static String _groupOf(HouseholdRecord person) {
    if (isHouseholdMember(person)) return _householdGroup;
    final group = person.fields['group'] ?? '';
    return personGroups.contains(group) && group != 'Other' ? group : '';
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.person,
    required this.occasions,
    required this.today,
    required this.showAge,
    required this.giftDue,
    required this.onTap,
    this.keepInTouch = false,
    this.me = false,
  });

  final HouseholdRecord person;

  /// Whoever uses this phone.
  final bool me;
  final Set<GiftOccasion> occasions;
  final DateTime today;
  final bool showAge;
  final bool keepInTouch;
  final bool giftDue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final summary = [
      if ((person.fields['relationship'] ?? '').isNotEmpty)
        person.fields['relationship']!,
      ?birthdayLine(person.fields, today, showAge: showAge),
    ].join(' · ');
    return ListTile(
      key: ValueKey('person-${person.id}'),
      leading: _Initial(person.fields['title'] ?? ''),
      title: Text('${person.fields['title'] ?? ''}${me ? ' (you)' : ''}'),
      subtitle: summary.isEmpty && !giftDue
          ? null
          : Text(
              [
                if (summary.isNotEmpty) summary,
                if (giftDue) 'gift to sort',
              ].join(' · '),
            ),
      trailing: occasions.isEmpty && !keepInTouch
          ? const Icon(Icons.chevron_right_rounded)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (keepInTouch)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Tooltip(
                      message: 'Keeping in touch',
                      child: const PaintedTile('keep-in-touch', size: 24),
                    ),
                  ),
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
  const PersonPage({
    super.key,
    required this.database,
    required this.personId,
    this.reminderPreferences,
    this.onRecordsChanged,
  });

  final AppDatabase database;
  final int personId;
  final AppDatabase? reminderPreferences;
  final Future<void> Function()? onRecordsChanged;

  @override
  State<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends State<PersonPage> {
  late var _data = _load();
  var _occasionChoices = giftOccasionChoices(const []);
  var _showTasks = false;
  String? _name;

  /// This page is about whoever uses this phone.
  bool _me = false;
  bool _showAges = true;

  @override
  void initState() {
    super.initState();
    QuickAdd.register(
      this,
      () => _me
          ? QuickAddTarget(
              primaryLabel: 'Add a wish',
              primaryLeading: const PaintedTile('wish'),
              onPrimary: () => _openWishList(add: true),
            )
          : QuickAddTarget(
              forName: _name,
              onGift: () async {
                final person = (await _data).person;
                if (person != null && mounted) await _addGift(person);
              },
              onTask: _addTask,
            ),
    );
  }

  @override
  void dispose() {
    QuickAdd.unregister(this);
    super.dispose();
  }

  Future<
    ({
      HouseholdRecord? person,
      List<HouseholdRecord> gifts,
      List<HouseholdRecord> tasks,
      List<HouseholdRecord> milestones,
      List<HouseholdRecord> wishes,

      /// How many wishes are yours, or null when the Wish List is off or this
      /// isn't your page.
      int? myWishes,
      KeepInTouch? keep,
    })
  >
  _load() async {
    final id = '${widget.personId}';
    try {
      await moveOccasionsOn(widget.database);
    } catch (error, stack) {
      logError(error, stack);
    }
    final occasions = await widget.database.loadRecords(RecordKind.occasions);
    final people = await widget.database.loadRecords(RecordKind.people);
    final gifts = await widget.database.loadRecords(RecordKind.gifts);
    final tasks = await widget.database.loadRecords(RecordKind.tasks);
    _occasionChoices = await loadGiftOccasionChoices(widget.database);
    final keep = (await widget.database.loadKeepInTouch())[widget.personId];
    final person = people.where((p) => p.id == widget.personId).firstOrNull;
    _me = (await widget.database.loadMyself())?.id == widget.personId;
    _showAges = await widget.database.readSetting(birthdaysShowAgeKey) != 'no';
    return (
      keep: keep,
      wishes: _me || person == null
          ? const <HouseholdRecord>[]
          : await widget.database.loadWishesOf(person),
      myWishes:
          _me &&
              (await widget.database.readEnabledLists()).contains(
                AppList.wishes,
              )
          ? await _countMyWishes()
          : null,
      milestones:
          [
            for (final record in occasions)
              if (isMilestone(record.fields) &&
                  milestoneIsAbout(record.fields, widget.personId))
                record,
          ]..sort(
            (a, b) =>
                (a.fields['date'] ?? '').compareTo(b.fields['date'] ?? ''),
          ),
      person: person,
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

  Future<int> _countMyWishes() async {
    final login = await widget.database.readSetting(householdLoginKey) ?? '';
    return (await widget.database.loadRecords(RecordKind.wishes))
        .where(
          (wish) =>
              wish.fields['visibility'] != 'Household' ||
              wish.fields['addedBy']?.toLowerCase() == login.toLowerCase(),
        )
        .length;
  }

  Future<void> _openWishList({bool add = false}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => OptionalListPage(
          database: widget.database,
          list: AppList.wishes,
          addOnOpen: add,
          showAppBar: true,
          onChanged: () async => widget.onRecordsChanged?.call(),
        ),
      ),
    );
    if (mounted) _reload();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Saves one of their wishes as a private gift idea for them.
  Future<void> _planWish(HouseholdRecord person, HouseholdRecord wish) async {
    try {
      await widget.database.planWish(person, wish);
      _message('Added to your gifts. Only you can see it.');
    } catch (error, stack) {
      logError(error, stack);
      _message('Could not add the gift. Try again.');
    }
    if (mounted) _reload();
  }

  Future<void> _edit(HouseholdRecord person, {int step = 0}) async {
    if (_me) {
      await showAboutYou(context, widget.database);
    } else {
      await setUpPerson(context, widget.database, person: person, step: step);
    }
    if (mounted) {
      _reload();
      await widget.onRecordsChanged?.call();
    }
  }

  Future<void> _logCatchUp(
    HouseholdRecord person,
    KeepInTouch keep,
    CatchUpWay how,
  ) async {
    final logged = await showLogCatchUp(
      context,
      widget.database,
      person: person,
      keep: keep,
      how: how,
    );
    if (logged && mounted) {
      _reload();
      await widget.onRecordsChanged?.call();
    }
  }

  Future<void> _delete(HouseholdRecord person) async {
    final name = person.fields['title'];
    final confirmed = await confirmDelete(
      context,
      title: 'Delete $name?',
      detail: isHouseholdMember(person)
          ? 'If $name is still in your household, they’ll be asked to add '
                'themselves again. Their gift ideas and tasks stay in your '
                'lists.'
          : 'Their gift ideas and tasks stay in your lists.',
    );
    if (!confirmed || !mounted) return;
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
          tint: washFor(const Color(0xffeae2f5)),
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
          tint: washFor(const Color(0xffeae2f5)),
          giftRecipient: person,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openBirthdayPlan() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => birthdayPlanPage(
          database: widget.database,
          personId: widget.personId,
          reminderPreferences: widget.reminderPreferences,
          onRecordsChanged: widget.onRecordsChanged,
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

  /// Saves a change to one of their gifts or tasks, and shows it.
  Future<void> _change(Future<void> Function() change) async {
    try {
      await change();
      await widget.onRecordsChanged?.call();
    } catch (error, stack) {
      logError(error, stack);
      _message('Could not save the change. Try again.');
    }
    if (mounted) _reload();
  }

  Future<void> _openGift(HouseholdRecord gift, HouseholdRecord person) =>
      openGift(
        context,
        gift,
        recipient: person.fields['title'],
        onTick: () => _change(() => tickGift(widget.database, gift)),
        onEdit: () => _change(() => editGift(context, widget.database, gift)),
        onDelete: () => _change(
          () => widget.database.deleteRecord(
            RecordKind.gifts,
            gift.id,
            expected: gift.fields,
          ),
        ),
      );

  Future<void> _addMilestone(HouseholdRecord person) async {
    final saved = await editMilestone(
      context,
      widget.database,
      person: person,
      reminderPreferences: widget.reminderPreferences,
    );
    if (saved && mounted) {
      _reload();
      await widget.onRecordsChanged?.call();
    }
  }

  Future<void> _openMilestone(HouseholdRecord milestone) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlanningPage(
          database: widget.database,
          kind: RecordKind.occasions,
          title: 'Occasions',
          icon: Icons.event_outlined,
          tint: washFor(const Color(0xffffead6)),
          openOccasionId: milestone.id,
          reminderPreferences: widget.reminderPreferences,
          onRecordsChanged: widget.onRecordsChanged,
        ),
      ),
    );
    if (mounted) _reload();
  }

  /// "28 Jun · 2 years this time", or just the date when the year isn't known.
  String _milestoneLine(HouseholdRecord milestone, DateTime today) {
    final next = nextMilestoneDate(milestone.fields, today);
    if (next == null) return '';
    final years = milestoneYears(milestone.fields, next);
    final when = next == today ? 'Today' : _shortDate(next);
    return [
      when,
      if (years != null) '${years == 1 ? '1 year' : '$years years'} this time',
    ].join(' · ');
  }

  Widget _milestones(
    HouseholdRecord person,
    List<HouseholdRecord> milestones,
    DateTime today,
  ) => SettingsGroup(
    key: const ValueKey('person-milestones'),
    children: [
      for (final milestone in milestones)
        ListTile(
          key: ValueKey('person-milestone-${milestone.id}'),
          leading: OccasionArtwork(
            art: OccasionArt.forRecord(milestone.fields),
            plain: milestoneGentle(milestone.fields),
          ),
          title: Text(milestone.fields['title'] ?? ''),
          subtitle: Text(_milestoneLine(milestone, today)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => _openMilestone(milestone),
        ),
      ListTile(
        key: const ValueKey('add-milestone'),
        leading: const PaintedTile('milestone'),
        title: const Text('Add a milestone'),
        subtitle: milestones.isEmpty
            ? const Text('Graduations, anniversaries, the day you met')
            : null,
        trailing: const Icon(Icons.add_rounded),
        onTap: () => _addMilestone(person),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _data,
    builder: (context, snapshot) {
      final data = snapshot.data;
      final person = data?.person;
      _name = person?.fields['title'];
      return Scaffold(
        backgroundColor: paper,
        appBar: AppBar(
          backgroundColor: paper,
          actions: [
            if (person != null) ...[
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: ItemButtons(
                  title: person.fields['title']!,
                  menu: ItemMenu(
                    edit: () => _edit(person),
                    more: [
                      if (!_me)
                        (
                          art: 'section-gifts',
                          label: 'Gift ideas',
                          detail: 'All of theirs on one page',
                          run: () => _openGifts(person),
                        ),
                    ],
                    delete: _me ? null : () => _delete(person),
                  ),
                ),
              ),
            ],
          ],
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
            : _body(
                context,
                person,
                data.gifts,
                data.tasks,
                data.keep,
                data.milestones,
                data.wishes,
                data.myWishes,
              ),
      );
    },
  );

  /// Your own page: your birthday and what you're into, for the others to see,
  /// and the way to your Wish List.
  List<Widget> _aboutMe(
    HouseholdRecord person,
    String? birthday,
    DateTime? next,
    int? myWishes,
  ) => [
    if (birthday != null && next != null && festiveCards.value) ...[
      FestiveBirthdayCard(
        key: const ValueKey('my-birthday'),
        look: _birthdayLook(person, next),
        title: birthday.replaceFirst(' on ', '\non '),
        subtitle: 'Your household gets reminded',
        underneath: true,
        onTap: () => _edit(person),
      ),
      const SizedBox(height: 12),
    ],
    SettingsGroup(
      children: [
        if (birthday == null || next == null || !festiveCards.value)
          ListTile(
            key: const ValueKey('my-birthday'),
            leading: const RyIconTile('birthday'),
            title: Text(birthday ?? 'Add your birthday'),
            subtitle: const Text('Your household gets reminded'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _edit(person),
          ),
        ListTile(
          key: const ValueKey('my-interests'),
          leading: const PaintedTile('interests'),
          title: const Text('What you’re into'),
          subtitle: Text(
            (person.fields['interests'] ?? '').trim().isEmpty
                ? 'Give them something to go on'
                : person.fields['interests']!.trim(),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => _edit(person),
        ),
        if (myWishes != null)
          ListTile(
            key: const ValueKey('my-wish-list'),
            leading: const PaintedTile('wish'),
            title: const Text('Wish List'),
            subtitle: Text(
              myWishes == 0
                  ? 'Add what you’d like, for the others to see'
                  : '$myWishes ${myWishes == 1 ? 'wish' : 'wishes'}',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openWishList,
          ),
      ],
    ),
    const SizedBox(height: 12),
    const SurpriseNote(
      'You won’t see what anyone’s planning for you. It’s hidden from this '
      'phone.',
      title: 'No spoilers',
    ),
  ];

  /// What someone in the household has on their Wish List, ready to add to
  /// your gifts.
  List<Widget> _wishList(
    HouseholdRecord person,
    String firstName,
    List<HouseholdRecord> wishes,
    List<HouseholdRecord> gifts,
  ) => [
    SettingsLabel('$firstName’s Wish List'),
    WishGroup(
      key: const ValueKey('member-wishes'),
      wishes: wishes,
      gifts: gifts,
      name: firstName,
      onPlan: (wish) => _planWish(person, wish),
    ),
  ];

  /// Balloons, or a gold number when it's a big birthday and ages are on.
  FestiveLook _birthdayLook(HouseholdRecord person, DateTime next) {
    final born = DateTime.tryParse(person.fields['date'] ?? '')?.year;
    return FestiveLook.of(
      'birthday',
      age: _showAges && born != null && born > unknownBirthYear
          ? next.year - born
          : null,
    );
  }

  /// The way into the birthday plan, dressed up for the week before.
  Widget _birthdayWeekCard(
    HouseholdRecord person,
    String line,
    DateTime next,
    int daysToGo,
  ) {
    final firstName = (person.fields['title'] ?? '').trim().split(' ').first;
    return FestiveBirthdayCard(
      key: const ValueKey('person-birthday-plan'),
      look: _birthdayLook(person, next),
      title: line,
      subtitle: isHouseholdMember(person)
          ? 'Birthday plan, hidden from $firstName'
          : daysToGo > 1
          ? 'In $daysToGo days'
          : 'Open the birthday plan',
      onTap: _openBirthdayPlan,
    );
  }

  Widget _body(
    BuildContext context,
    HouseholdRecord person,
    List<HouseholdRecord> gifts,
    List<HouseholdRecord> tasks,
    KeepInTouch? keep,
    List<HouseholdRecord> milestones,
    List<HouseholdRecord> wishes,
    int? myWishes,
  ) {
    final today = _today();
    final firstName = (person.fields['title'] ?? '').trim().split(' ').first;
    final fields = person.fields;
    final name = fields['title'] ?? '';
    final occasions = giftOccasionsOf(fields, _occasionChoices);
    final line = birthdayLine(fields, today);
    final next = GiftOccasion.birthday.next(fields, today);
    final daysToGo = next == null
        ? null
        : DateTime.utc(
            next.year,
            next.month,
            next.day,
          ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    // The week before a birthday, and the day itself.
    final birthdayWeek =
        festiveCards.value && daysToGo != null && daysToGo <= 7;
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
          // The party hat needs some room above.
          padding: EdgeInsets.fromLTRB(18, birthdayWeek ? 30 : 0, 18, 100),
          children: [
            Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox.square(
                      dimension: 64,
                      child: FittedBox(child: _Initial(name)),
                    ),
                    if (birthdayWeek)
                      Positioned(
                        left: 31,
                        top: -32,
                        child: Transform.rotate(
                          angle: 25 * math.pi / 180,
                          child: const FestivePicture(
                            'party-hat',
                            width: 44,
                            still: true,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          _me ? '$name (you)' : name,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      // Yours are below, and how the others know you is
                      // theirs to say.
                      if (!_me && about.isNotEmpty)
                        Text(about, style: TextStyle(color: muted)),
                      if (!_me && (fields['interests'] ?? '').trim().isNotEmpty)
                        Text(
                          'Interests: ${fields['interests']!.trim()}',
                          style: TextStyle(color: muted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_me)
              ..._aboutMe(person, line, next, myWishes)
            else if (keep != null)
              KeepInTouchCard(
                firstName: firstName,
                keep: keep,
                today: today,
                onLog: (how) => _logCatchUp(person, keep, how),
                onEdit: () => _edit(person, step: 2),
              )
            else
              SettingsGroup(
                children: [
                  ListTile(
                    key: const ValueKey('turn-on-keep-in-touch'),
                    leading: const PaintedTile('keep-in-touch'),
                    title: Text('Keep in touch with $firstName'),
                    subtitle: const Text('Get a nudge when it’s been a while'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _edit(person, step: 2),
                  ),
                ],
              ),
            if (line != null && !_me) ...[
              const SizedBox(height: 10),
              if (birthdayWeek)
                _birthdayWeekCard(person, line, next!, daysToGo)
              else
                Material(
                  color: porcelain,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: rule),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const ValueKey('person-birthday-plan'),
                    onTap: _openBirthdayPlan,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const RyIconTile('birthday'),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  line,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  isHouseholdMember(person)
                                      ? 'Birthday plan, hidden from $firstName'
                                      : 'Birthday plan: tasks, gifts and notes',
                                  style: TextStyle(color: muted),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
            if (!_me && isHouseholdMember(person))
              ..._wishList(person, firstName, wishes, gifts),
            const SettingsLabel('Milestones'),
            _milestones(person, milestones, today),
            if (keep != null && keep.log.isNotEmpty) ...[
              const SettingsLabel('Recent catch-ups'),
              CatchUpHistory(entries: keep.log.take(3).toList()),
            ],
            if (!_me) ...[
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
                    child: Text('No gift ideas yet. Tap + to add one.'),
                  )
                else
                  SettingsGroup(
                    children: [
                      for (final gift in gifts)
                        ListTile(
                          leading: PaintedTile(giftArt(gift), size: 40),
                          title: Text(gift.fields['title'] ?? ''),
                          subtitle: (gift.fields['occasion'] ?? '').isEmpty
                              ? null
                              : Text(gift.fields['occasion']!),
                          trailing: GiftStatusLabel(gift),
                          onTap: () => _openGift(gift, person),
                        ),
                    ],
                  ),
              ] else ...[
                if (tasks.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('No tasks for them yet. Tap + to add one.'),
                  )
                else
                  SettingsGroup(
                    children: [
                      for (final task in tasks)
                        ListTile(
                          key: ValueKey('person-task-${task.id}'),
                          leading: Checkbox(
                            value: task.fields['complete'] == 'yes',
                            onChanged: (done) => _change(
                              () => setTaskDone(
                                widget.database,
                                task,
                                done == true,
                              ),
                            ),
                          ),
                          title: Text(
                            task.fields['title'] ?? '',
                            style: task.fields['complete'] == 'yes'
                                ? TextStyle(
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
                          onTap: () => openTask(
                            context,
                            widget.database,
                            task,
                            save: _change,
                          ),
                        ),
                    ],
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Settings for People: birthdays, the yearly gift tasks and default
/// occasions.
class PeopleSettingsPage extends StatefulWidget {
  const PeopleSettingsPage({
    super.key,
    required this.database,
    this.reminderPreferences,
    this.onChanged,
  });

  final AppDatabase database;
  final AppDatabase? reminderPreferences;
  final Future<void> Function()? onChanged;

  @override
  State<PeopleSettingsPage> createState() => _PeopleSettingsPageState();
}

class _PeopleSettingsPageState extends State<PeopleSettingsPage> {
  late var _preferences = loadPeoplePreferences(widget.database);
  late var _keep = loadKeepInTouchPreferences(widget.database);

  Future<void> _write(String key, String value) async {
    await widget.database.writeSetting(key, value);
    if (mounted) {
      setState(() {
        _preferences = loadPeoplePreferences(widget.database);
        _keep = loadKeepInTouchPreferences(widget.database);
      });
    }
    await widget.onChanged?.call();
  }

  static const _days = [
    'Mondays',
    'Tuesdays',
    'Wednesdays',
    'Thursdays',
    'Fridays',
    'Saturdays',
    'Sundays',
  ];

  Widget _keepInTouchSettings() => FutureBuilder(
    future: _keep,
    builder: (context, snapshot) {
      final keep = snapshot.data;
      if (keep == null) return const LinearProgressIndicator();
      final on = keep.notify != KeepInTouchNotify.off;
      final hours = MaterialLocalizations.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SettingsLabel('Keep in touch'),
          SettingsGroup(
            children: [
              SwitchListTile(
                key: const ValueKey('keep-in-touch-reminders'),
                title: const Text('Remind me'),
                subtitle: const Text('When someone’s due a catch-up'),
                value: on,
                onChanged: (value) => _write(
                  keepInTouchNotifyKey,
                  value ? KeepInTouchNotify.each.name : 'off',
                ),
              ),
              if (on) ...[
                ListTile(
                  title: const Text('How'),
                  trailing: DropdownButton<KeepInTouchNotify>(
                    key: const ValueKey('keep-in-touch-style'),
                    value: keep.notify,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(
                        value: KeepInTouchNotify.each,
                        child: Text('One per person'),
                      ),
                      DropdownMenuItem(
                        value: KeepInTouchNotify.weekly,
                        child: Text('Weekly round-up'),
                      ),
                    ],
                    onChanged: (value) =>
                        _write(keepInTouchNotifyKey, value!.name),
                  ),
                ),
                if (keep.notify == KeepInTouchNotify.weekly)
                  ListTile(
                    title: const Text('Day'),
                    trailing: DropdownButton<int>(
                      value: keep.weekday,
                      underline: const SizedBox.shrink(),
                      items: [
                        for (var day = 1; day <= 7; day++)
                          DropdownMenuItem(
                            value: day,
                            child: Text(_days[day - 1]),
                          ),
                      ],
                      onChanged: (day) => _write(keepInTouchDayKey, '$day'),
                    ),
                  ),
                ListTile(
                  title: const Text('Time'),
                  trailing: DropdownButton<int>(
                    value: keep.hour,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (var hour = 7; hour <= 21; hour++)
                        DropdownMenuItem(
                          value: hour,
                          child: Text(
                            hours.formatTimeOfDay(
                              TimeOfDay(hour: hour, minute: 0),
                            ),
                          ),
                        ),
                      if (keep.hour < 7 || keep.hour > 21)
                        DropdownMenuItem(
                          value: keep.hour,
                          child: Text(
                            hours.formatTimeOfDay(
                              TimeOfDay(hour: keep.hour, minute: 0),
                            ),
                          ),
                        ),
                    ],
                    onChanged: (hour) => _write(keepInTouchHourKey, '$hour'),
                  ),
                ),
              ],
              SwitchListTile(
                title: const Text('Keep in touch with new people'),
                subtitle: const Text('Turned on when you add someone'),
                value: keep.defaultOn,
                onChanged: (value) =>
                    _write(keepInTouchDefaultOnKey, value ? 'yes' : 'no'),
              ),
              ListTile(
                title: const Text('Usual gap'),
                trailing: DropdownButton<int>(
                  value: keep.defaultGap,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final days in {...keepInTouchGaps, keep.defaultGap})
                      DropdownMenuItem(
                        value: days,
                        child: Text(keepInTouchGapLabel(days)),
                      ),
                    const DropdownMenuItem(value: 0, child: Text('Other…')),
                  ],
                  onChanged: (days) async {
                    final chosen = days == 0
                        ? await pickKeepInTouchGap(context, keep.defaultGap)
                        : days;
                    if (chosen != null && mounted) {
                      _write(catchUpDefaultDaysKey, '$chosen');
                    }
                  },
                ),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              'Catch-ups stay on this phone, even in a shared household.',
              style: TextStyle(color: muted, fontSize: 13),
            ),
          ),
        ],
      );
    },
  );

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
                _keepInTouchSettings(),
                const SettingsLabel('Birthdays'),
                SettingsGroup(
                  children: [
                    ListTile(
                      leading: const RyIconTile('birthday', size: 32),
                      title: const Text('Birthday reminders and ages'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => BirthdaySettingsPage(
                            database: widget.database,
                            reminderPreferences:
                                widget.reminderPreferences ?? widget.database,
                            onChanged: widget.onChanged,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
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
                      if (widget.database.isHousehold)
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
                Padding(
                  padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                  child: Text(
                    'These are ticked when you add someone.',
                    style: TextStyle(color: muted),
                  ),
                ),
                SettingsGroup(
                  children: [
                    for (final occasion in prefs.occasions)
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
