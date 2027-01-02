import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import '../settings/about_page.dart';
import '../updates/app_updates.dart';
import '../updates/updates_page.dart';
import 'debug_page.dart';
import 'home_sections.dart';
import '../../app/ry_icons.dart';
import '../../app/sheet.dart';
import '../../app/quick_add.dart';
import '../lists/task_editor.dart';
import '../people/about_you_page.dart';
import '../people/add_chooser.dart';
import '../people/people_gifts.dart';
import '../people/people_page.dart';
import '../people/keep_in_touch_widgets.dart';
import '../../data/milestones.dart';
import '../../data/keep_in_touch.dart';
import '../people/person_setup_page.dart' show unknownBirthYear;
import '../people/birthday_settings_page.dart' show birthdaysShowAgeKey;

import '../../app/back.dart';
import '../../app/date_style.dart';
import '../../app/design.dart';
import '../../app/festive_art.dart';
import '../../app/festive_cards.dart';
import '../../app/painted_tile.dart';
import '../../app/palette.dart';
import '../../data/extra_tools.dart';
import '../../data/app_database.dart';
import '../backup/backup_page.dart';
import '../household/household_workspace.dart';
import '../household/household_settings_page.dart';
import '../household/personal_lists_page.dart';
import '../lists/list_platform.dart';
import '../lists/optional_list_page.dart';
import '../occasions/planning_page.dart';
import '../occasions/occasion_art.dart';
import '../life_admin/life_admin_artwork.dart';
import '../life_admin/life_admin_settings_page.dart';
import '../occasions/occasion_settings_page.dart';
import '../settings/look_settings_page.dart';
import '../life_admin/life_admin_steps.dart';
import '../reminders/reminder_messages.dart' show firstName;
import '../reminders/reminder_notifications.dart';
import '../reminders/notification_settings_page.dart';
import '../recommendations/recommendations_page.dart';
import '../settings/dock_editor_page.dart';
import '../settings/more_page.dart';
import '../lists/wish_settings_page.dart';
import '../lists/task_settings_page.dart';
import '../shopping/shopping_settings_page.dart';
import '../settings/backup_settings_page.dart';
import '../settings/help_pages.dart';
import '../shopping/shopping_page.dart';
import '../../log_error.dart';
import '../../data/occasion_gift_people.dart';
import '../../data/occasion_plans.dart';
import '../../data/occasion_rollover.dart';

part 'home_navigation.dart';
part 'home_dashboard.dart';
part 'home_widgets.dart';
part 'home_dock.dart';

enum Area {
  people(
    'People',
    'Everyone you buy for and celebrate, with their birthdays.',
    Icons.people_outline_rounded,
    Color(0xffffead6),
  ),
  occasions(
    'Occasions',
    'Holidays, anniversaries and your own dates.',
    Icons.cake_outlined,
    Color(0xfff8e1e4),
  ),
  gifts(
    'Gift ideas',
    'Save gift ideas and keep surprises private.',
    Icons.card_giftcard,
    Color(0xffeae2f5),
  ),
  shopping(
    'Shopping List',
    'Shop by aisle and re-add your usual items.',
    Icons.shopping_basket_outlined,
    Color(0xffdeece1),
    list: AppList.shopping,
  ),
  admin(
    'Life Admin',
    'Track renewals, reminders and what you paid.',
    Icons.event_repeat,
    Color(0xffe3edf5),
    list: AppList.lifeAdmin,
  ),
  recommendations(
    'Recommendations',
    'Save suggestions from friends.',
    Icons.movie_outlined,
    Color(0xffe6eee7),
    list: AppList.recommendations,
  ),
  tasks(
    'Task List',
    'To-dos with due dates and assignments.',
    Icons.checklist_rounded,
    Color(0xffe6eee7),
    list: AppList.tasks,
  ),
  wishes(
    'Wish List',
    'Gift ideas for yourself.',
    Icons.redeem_outlined,
    Color(0xffe6eee7),
    list: AppList.wishes,
  ),
  more(
    'More',
    'People, your lists, and anything not on the bottom bar.',
    Icons.more_horiz_rounded,
    Color(0xffe6eee7),
  );

  const Area(this.title, this.description, this.icon, this._tint, {this.list});
  final String title;
  final String description;
  final IconData icon;
  final Color _tint;
  Color get tint => washFor(_tint);

  /// The list this area shows, if it is one of the Lists.
  final AppList? list;

  /// Its painted icon.
  String get art => switch (this) {
    Area.people => 'section-people',
    Area.occasions => 'section-occasions',
    Area.gifts => 'section-gifts',
    Area.more => 'section-household',
    _ => appListArt(list!),
  };

  static Area forAppList(AppList list) =>
      values.firstWhere((area) => area.list == list);
}

typedef _Upcoming = ({
  Area area,
  String title,
  DateTime due,
  int recordId,
  OccasionArt art,
  OccasionProgress? progress,
  String? nextStep,

  /// Remembering someone, so its card stays quiet on the day.
  bool gentle,

  /// The age a birthday reaches, when it's known and ages are on.
  int? age,
});

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.database,
    this.householdRepository,
    this.notificationSettingsDatabase,
    this.onSync,
    this.syncStatus,
    this.onStopAutomaticSync,
    this.onForgetToken,
    this.onLeaveHousehold,
    this.onOpenHousehold,
    this.onRestored,
  });

  final AppDatabase database;
  final AppDatabase? notificationSettingsDatabase;
  final String? householdRepository;
  final Future<void> Function()? onSync;
  final ValueListenable<HouseholdSyncStatus>? syncStatus;
  final VoidCallback? onStopAutomaticSync;
  final VoidCallback? onForgetToken;
  final Future<void> Function()? onLeaveHousehold;
  final Future<void> Function(String repository, {bool movePersonal})?
  onOpenHousehold;

  /// Loads the look, theme and date style that came with a restored backup.
  final VoidCallback? onRestored;

  @override
  State<HomePage> createState() => _HomePageState();
}

/// What's left on the lists Home can show: shopping still to get, and tasks
/// not ticked off, with how many are due today or earlier.
typedef _ListsToDo = ({int? shopping, int? tasks, int tasksDue});

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  /// setState for the parts of this screen kept in other files.
  void _update(VoidCallback change) => setState(change);

  late var _upcoming = _loadUpcoming();

  /// The day [_upcoming] was last loaded for.
  DateTime? _loadedFor;
  _ListsToDo _listsToDo = (shopping: null, tasks: null, tasksDue: 0);

  /// People due a catch-up within a week, most overdue first.
  List<({HouseholdRecord person, KeepInTouch keep})> _catchUps = const [];

  /// The personal lists on this phone while a household is open.
  AppDatabase? get _personal =>
      _household ? widget.notificationSettingsDatabase : null;

  /// Something is still in the personal lists, where it can't be seen.
  bool _personalListsLeft = false;

  /// Home asks what to do with them, until they're dealt with.
  bool _askAboutPersonalLists = false;

  /// Whoever uses this phone isn't on the household's People list yet.
  bool _askAboutYou = false;

  /// Which person they are, once they've said.
  int? _me;
  late final _notifications = ReminderNotifications(
    widget.database,
    settingsDatabase: widget.notificationSettingsDatabase,
    workspaceId: widget.householdRepository ?? "personal",
  );
  bool _syncing = false;
  final _sectionNavigator = GlobalKey<NavigatorState>();
  final _sectionObserver = _SectionObserver();
  Area? _activeArea;
  List<DockDestination> _dock = defaultDock;
  final _homeChanges = ValueNotifier(0);
  late final _homeLooks = Listenable.merge([_homeChanges, festiveCards]);
  bool get _household => widget.householdRepository != null;
  StreamSubscription<void>? _sharedChanges;
  StreamSubscription<ReminderLink>? _reminderTaps;
  StreamSubscription<AppList>? _listTaps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshDock());
    if (_household) {
      _sharedChanges = widget.database.sharedUpdates.listen((_) {
        if (!mounted) return;
        _refreshHome(() => _upcoming = _loadUpcoming());
        unawaited(_refreshNotifications());
      });
    }
    unawaited(_refreshNotifications());
    festiveCards.addListener(_refreshNotifications);
    _reminderTaps = ReminderNotifications.taps.listen(_openReminder);
    unawaited(_openLaunchReminder());
    _listTaps = ListPlatform.opened.listen(_openListFromHomeScreen);
    unawaited(_openLaunchList());
    unawaited(_addGiftTasks());
  }

  /// Adds this year's "Arrange and buy a gift" tasks once they are due.
  Future<void> _addGiftTasks() async {
    try {
      if (await addDueGiftTasks(widget.database) > 0 && mounted) {
        await _refreshNotifications();
      }
    } catch (error, stack) {
      logError(error, stack);
      // Gift tasks are added again next time Home opens.
    }
  }

  /// Phones keep the app open in the background for days, so on coming back
  /// to it on a new day, whatever has passed is moved on.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed ||
        _loadedFor == DateUtils.dateOnly(DateTime.now())) {
      return;
    }
    _refreshHome(() => _upcoming = _loadUpcoming());
    unawaited(_refreshNotifications());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    festiveCards.removeListener(_refreshNotifications);
    _reminderTaps?.cancel();
    _listTaps?.cancel();
    _sharedChanges?.cancel();
    _homeChanges.dispose();
    super.dispose();
  }

  void _refreshHome(VoidCallback change) {
    // A block body, so a change that assigns a Future doesn't return it.
    setState(() {
      change();
    });
    _homeChanges.value++;
  }

  Future<void> _syncHousehold() async {
    if (_syncing || widget.onSync == null) return;
    _refreshHome(() => _syncing = true);
    try {
      await widget.onSync!();
    } finally {
      if (mounted) {
        _refreshHome(() {
          _syncing = false;
          _upcoming = _loadUpcoming();
        });
      }
    }
  }

  Future<void> _refreshNotifications() async {
    try {
      await _notifications.refresh();
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Phone reminders could not be updated. Your in-app reminders are available.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _openLaunchReminder() async {
    final link = await _notifications.launchLink();
    if (link != null && mounted) _openReminder(link);
  }

  /// Opens the birthday, occasion, renewal, task or catch-up a reminder is about.
  void _openReminder(ReminderLink link) {
    if (!mounted) return;
    final here = widget.householdRepository ?? 'personal';
    if (link.workspace != here) {
      if (link.workspace == 'personal' && _personalListsLeft) {
        unawaited(_openPersonalLists());
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            link.workspace == 'personal'
                ? 'That reminder is from your personal lists, not this household.'
                : 'That reminder is from a household. Open the household to see it.',
          ),
        ),
      );
      return;
    }
    final area = switch (link.kind) {
      RecordKind.people => Area.people,
      RecordKind.occasions => Area.occasions,
      RecordKind.renewals => Area.admin,
      RecordKind.tasks => Area.tasks,
      RecordKind.catchUp => Area.people,
      _ => null,
    };
    final navigator = _sectionNavigator.currentState;
    if (area == null) return;
    if (navigator == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openReminder(link));
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
    navigator.popUntil((route) => route.isFirst);
    if (link.kind == RecordKind.catchUp) {
      // A nudge about one person opens them; a round-up opens People.
      if (link.recordId > 0) {
        unawaited(_openPerson(link.recordId));
      } else {
        unawaited(_open(Area.people));
      }
      return;
    }
    unawaited(_open(area, recordId: link.recordId));
  }

  Future<void> _openLaunchList() async {
    final list = await ListPlatform.launchedWith();
    if (list != null && mounted) await _openListFromHomeScreen(list);
  }

  /// Opens the list whose own icon on the phone's home screen was tapped.
  Future<void> _openListFromHomeScreen(AppList list) async {
    final bool on;
    try {
      on = (await widget.database.readEnabledLists()).contains(list);
    } catch (error, stack) {
      logError(error, stack);
      return;
    }
    if (!mounted) return;
    if (!on) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${list.label} is turned off. Turn it on in Settings, under Lists.',
          ),
        ),
      );
      return;
    }
    if (_sectionNavigator.currentState == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_openListFromHomeScreen(list)),
      );
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
    await _open(Area.forAppList(list), replaceStack: true);
  }

  Future<_ListsToDo> _loadListsToDo(DateTime today) async {
    try {
      final enabled = await widget.database.readEnabledLists();
      int? shopping;
      if (enabled.contains(AppList.shopping)) {
        shopping = (await widget.database.loadItems())
            .where((item) => !item.checked)
            .length;
      }
      int? tasks;
      var due = 0;
      if (enabled.contains(AppList.tasks)) {
        final open = (await widget.database.loadRecords(
          RecordKind.tasks,
        )).where((task) => task.fields['complete'] != 'yes').toList();
        tasks = open.length;
        due = open.where((task) {
          final date = DateTime.tryParse(task.fields['date'] ?? '');
          return date != null && !DateUtils.dateOnly(date).isAfter(today);
        }).length;
      }
      return (shopping: shopping, tasks: tasks, tasksDue: due);
    } catch (error, stack) {
      logError(error, stack);
      return (shopping: null, tasks: null, tasksDue: 0);
    }
  }

  /// Whether personal lists are left over from before the household. Waits
  /// until the household has something to compare them with, so joining one
  /// doesn't offer to add everyone twice.
  Future<void> _checkPersonalLists() async {
    final personal = _personal;
    if (personal == null) return;
    try {
      final left = !(await personal.leftoversBeside(widget.database)).isEmpty;
      final ready =
          await widget.database.readSetting(lastHouseholdSyncKey) != null ||
          (await widget.database.loadRecords(RecordKind.people)).isNotEmpty ||
          (await widget.database.loadRecords(RecordKind.occasions)).isNotEmpty;
      _personalListsLeft = left;
      _askAboutPersonalLists =
          left && ready && !await personal.personalListsKeptApart();
    } catch (error, stack) {
      logError(error, stack);
      // Home works without them, and checks again next time it loads.
    }
  }

  Future<List<_Upcoming>> _loadUpcoming() async {
    _loadedFor = DateUtils.dateOnly(DateTime.now());
    await _checkPersonalLists();
    try {
      await moveOccasionsOn(widget.database);
    } catch (error, stack) {
      logError(error, stack);
    }
    final records = await Future.wait([
      widget.database.loadRecords(RecordKind.occasions),
      widget.database.loadRecords(RecordKind.renewals),
      widget.database.loadPeopleToBuyFor(),
      widget.database.loadRecords(RecordKind.gifts),
      widget.database.loadRecords(RecordKind.tasks),
    ]);
    final upcoming = <_Upcoming>[];
    final today = DateUtils.dateOnly(DateTime.now());
    _askAboutYou = await widget.database.needsMyself();
    final me = await widget.database.loadMyself();
    _me = me?.id;
    // Your own birthday only shows on the day, with nothing to plan.
    if (me != null && birthdayPlanDate(me, today) == today) {
      upcoming.add((
        area: Area.people,
        recordId: me.id,
        title: 'Happy birthday, ${firstName(me.fields['title'] ?? '')}!',
        due: today,
        art: OccasionArt.birthday,
        progress: null,
        nextStep: null,
        gentle: false,
        age: null,
      ));
    }
    final showLifeAdmin =
        (await widget.database.readEnabledLists()).contains(
          AppList.lifeAdmin,
        ) &&
        await widget.database.readSetting(lifeAdminOnHomeKey) != 'no';
    _listsToDo = await _loadListsToDo(today);
    try {
      final keep = await widget.database.loadKeepInTouch();
      final people = {for (final person in records[2]) person.id: person};
      _catchUps = [
        for (final entry in byDue(keep, today))
          if (people[entry.key] case final person?)
            if ((entry.value.daysLeft(today) ?? 99) <= 7)
              (person: person, keep: entry.value),
      ];
    } catch (error, stack) {
      logError(error, stack);
      _catchUps = const [];
    }
    final showAges =
        await widget.database.readSetting(birthdaysShowAgeKey) != 'no';
    for (final person in records[2]) {
      final due = birthdayPlanDate(person, today);
      if (due == null) continue;
      final born = DateTime.tryParse(person.fields['date'] ?? '')?.year;
      final gifts = records[3].where(
        (gift) => plannedBirthdayGiftYear(gift, person.id) == due.year,
      );
      final age = showAges && born != null && born > unknownBirthYear
          ? due.year - born
          : null;
      upcoming.add((
        area: Area.people,
        recordId: person.id,
        title: age != null
            ? '${person.fields['title']} turns $age'
            : "${person.fields['title']}'s birthday",
        due: due,
        art: OccasionArt.birthday,
        progress: occasionProgress(
          readBirthdayTasks(person, due.year),
          gifts: gifts.length,
          bought: gifts.where((gift) => !isGiftOutstanding(gift)).length,
        ),
        nextStep: null,
        gentle: false,
        age: age,
      ));
    }
    for (var index = 0; index < 2; index++) {
      for (final record in records[index]) {
        final fields = record.fields;
        final due = DateTime.tryParse(fields['date'] ?? '');
        if (due == null || fields['complete'] == 'yes') {
          continue;
        }
        if (index == 1 && !showLifeAdmin) continue;
        upcoming.add((
          area: index == 0 ? Area.occasions : Area.admin,
          recordId: record.id,
          title: index == 0 && isMilestone(fields)
              ? milestoneHeadline(fields, due)
              : fields['title']!,
          due: due,
          art: OccasionArt.forRecord(fields),
          progress: index == 0
              ? occasionPlanProgress(
                  record,
                  people: records[2],
                  gifts: records[3],
                  tasks: records[4],
                )
              : null,
          nextStep: index == 1
              ? lifeAdminStepPlan(
                  await lifeAdminStepsFor(widget.database, fields),
                  fields,
                ).now
              : null,
          gentle: index == 0 && isMilestone(fields) && milestoneGentle(fields),
          age: null,
        ));
      }
    }
    upcoming.sort((left, right) => left.due.compareTo(right.due));
    return upcoming;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_syncing,
    child: Scaffold(
      body: NavigatorPopHandler(
        onPopWithResult: (result) =>
            _sectionNavigator.currentState!.maybePop(result),
        child: BackClosesMenusFirst(
          child: HeroControllerScope.none(
            child: Navigator(
              key: _sectionNavigator,
              observers: [_sectionObserver],
              onGenerateRoute: (settings) => MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => ListenableBuilder(
                  listenable: _homeLooks,
                  builder: (context, _) => _buildHome(context),
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: _BottomDock(
        layout: _dock,
        current: _dockSelection,
        enabled: !_syncing,
        onSelect: _selectDock,
      ),
    ),
  );

  Widget _buildHome(BuildContext context) => _HomeBackdrop(
    child: SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: FutureBuilder(
            future: _upcoming,
            builder: (context, snapshot) {
              final padding = EdgeInsets.fromLTRB(
                18,
                14,
                18,
                24 + MediaQuery.paddingOf(context).bottom,
              );
              final today = DateUtils.dateOnly(DateTime.now());
              // Only Life Admin can be overdue. A day that has passed is over.
              final upcoming = snapshot.data
                  ?.where(
                    (item) =>
                        item.area == Area.admin || !item.due.isBefore(today),
                  )
                  .toList();
              final header = _homeHeader();
              if (snapshot.hasError || upcoming == null || upcoming.isEmpty) {
                return ListView(
                  padding: padding,
                  children: [
                    header,
                    if (_askAboutYou) _aboutYouCard(),
                    if (_askAboutPersonalLists) _personalListsCard(),
                    if (snapshot.hasError)
                      OutlinedButton(
                        onPressed: () =>
                            _refreshHome(() => _upcoming = _loadUpcoming()),
                        child: const Text(
                          'Could not load upcoming items. Retry',
                        ),
                      )
                    else if (upcoming == null)
                      const LinearProgressIndicator()
                    else ...[
                      FestiveEmptyCard(
                        picture: 'nothing-coming-up',
                        title: 'Nothing coming up yet',
                        subtitle: 'Add an occasion to start planning.',
                        onTap: _syncing
                            ? null
                            : () => _open(Area.occasions, add: true),
                        plain: Card(
                          child: ListTile(
                            leading: Icon(
                              Icons.event_available_outlined,
                              color: coral,
                            ),
                            title: const Text('Nothing coming up yet'),
                            subtitle: const Text(
                              'Add an occasion to start planning.',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: _syncing
                                ? null
                                : () => _open(Area.occasions, add: true),
                          ),
                        ),
                      ),
                      ?_keepInTouch(today),
                      ?_yourLists(),
                    ],
                  ],
                );
              }
              // Everything happening today gets a card of its own at the top.
              // On other days that's the one thing that comes next.
              final happening = upcoming
                  .where(
                    (item) =>
                        item.area != Area.admin && _daysUntil(item.due) == 0,
                  )
                  .toList();
              final top = happening.isEmpty ? [upcoming.first] : happening;
              final rest = upcoming
                  .where((item) => !top.contains(item))
                  .toList();
              final headsUp = _headsUp(upcoming, except: top.first);
              final lists = _yourLists();
              final rows = <Widget>[
                header,
                if (_askAboutYou) _aboutYouCard(),
                if (_askAboutPersonalLists) _personalListsCard(),
                for (final (index, item) in top.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: index == 0 ? 0 : 12),
                    child: _topCard(item, index),
                  ),
                ?headsUp,
                ?_keepInTouch(today),
                // Lists with things to do sit above the dates, so they're in view
                // without scrolling past every birthday.
                ?lists,
                if (rest.isNotEmpty) const _HomeHeading('Coming up'),
              ];
              // Grouped by Up next, Next week, Next month and so on.
              final sections = <String, List<_Upcoming>>{};
              for (final item in rest) {
                sections
                    .putIfAbsent(homeSectionFor(item.due, today), () => [])
                    .add(item);
              }
              for (final (index, MapEntry(key: label, value: items))
                  in sections.entries.indexed) {
                rows
                  ..add(_SectionDivider(label, first: index == 0))
                  ..add(
                    Container(
                      decoration: BoxDecoration(
                        color: porcelain,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: rule),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final (index, item) in items.indexed) ...[
                            if (index > 0) Divider(height: 1, color: rule),
                            _comingUpRow(item),
                          ],
                        ],
                      ),
                    ),
                  );
              }
              return ListView.builder(
                padding: padding,
                itemCount: rows.length,
                itemBuilder: (context, index) => rows[index],
              );
            },
          ),
        ),
      ),
    ),
  );
}

Future<void> _showModes(
  BuildContext context, {
  Future<void> Function(String repository, {bool movePersonal})? open,
  required AppDatabase personal,
}) async {
  final shouldOpenHousehold = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('How you use Remember You'),
      content: const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Personal mode', style: TextStyle(fontWeight: FontWeight.bold)),
          Text(
            'Active. Your shopping list stays on this device. No sign-in required.',
          ),
          SizedBox(height: 16),
          Text('Household mode', style: TextStyle(fontWeight: FontWeight.bold)),
          Text(
            'Use a separate offline workspace and sync it through a private GitHub data repository.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Open household'),
        ),
      ],
    ),
  );
  if (shouldOpenHousehold != true || !context.mounted) return;
  if (open == null) {
    await openHousehold(context);
    return;
  }
  final choice = await requestHouseholdRepository(context);
  if (choice == null || !context.mounted) return;
  // A household you join may already have the same people and occasions, so
  // Home asks about your lists once it has synced and can compare them.
  var movePersonal = false;
  if (choice.started && await personal.hasPersonalLists()) {
    if (!context.mounted) return;
    final answer = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Bring your things with you?'),
        content: const Text(
          'Move your people, occasions, gifts, Life Admin, tasks and shopping '
          'list into the household. Everyone in it will see them, except gifts '
          'marked Private surprise and anything else you’ve kept private.\n\n'
          'They won’t be in your personal lists any more. If you’d rather '
          'choose what to bring, decide later and Home will ask you.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Decide later'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Move them in'),
          ),
        ],
      ),
    );
    if (answer == null) return;
    movePersonal = answer;
  }
  if (!context.mounted) return;
  try {
    await open(choice.repository, movePersonal: movePersonal);
  } catch (error, stack) {
    logError(error, stack);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the household. Try again.'),
        ),
      );
    }
  }
}
