import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../settings/about_page.dart';
import 'debug_page.dart';
import 'home_sections.dart';
import '../../app/ry_icons.dart';
import '../../app/quick_add.dart';
import '../lists/task_editor_page.dart';
import '../people/add_chooser.dart';
import '../people/people_gifts.dart';
import '../people/people_page.dart';
import '../people/keep_in_touch_widgets.dart';
import '../../data/keep_in_touch.dart';
import '../people/person_setup_page.dart' show unknownBirthYear;
import '../planning/birthday_settings_page.dart' show birthdaysShowAgeKey;

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../data/extra_tools.dart';
import '../../data/shopping_database.dart';
import '../backup/backup_page.dart';
import '../household/household_shopping_page.dart';
import '../household/household_settings_page.dart';
import '../lists/optional_list_page.dart';
import '../planning/planning_page.dart';
import '../planning/occasion_plan_page.dart';
import '../planning/occasion_art.dart';
import '../planning/life_admin_artwork.dart';
import '../planning/life_admin_settings_page.dart';
import '../planning/occasion_settings_page.dart';
import '../settings/look_settings_page.dart';
import '../planning/life_admin_steps.dart';
import '../planning/reminder_notifications.dart';
import '../planning/notification_settings_page.dart';
import '../recommendations/recommendations_page.dart';
import '../settings/dock_editor_page.dart';
import '../settings/more_page.dart';
import '../lists/list_settings_page.dart';
import '../lists/task_settings_page.dart';
import '../shopping/shopping_settings_page.dart';
import '../settings/sync_settings_page.dart';
import '../shopping/shopping_page.dart';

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
  ),
  admin(
    'Life Admin',
    'Track renewals, reminders and what you paid.',
    Icons.event_repeat,
    Color(0xffe3edf5),
  ),
  recommendations(
    'Recommendations',
    'Save suggestions from friends.',
    Icons.movie_outlined,
    Color(0xffe6eee7),
    optionalList: OptionalList.recommendations,
  ),
  tasks(
    'Task List',
    'To-dos with due dates and assignments.',
    Icons.checklist_rounded,
    Color(0xffe6eee7),
    optionalList: OptionalList.tasks,
  ),
  wishes(
    'Wish List',
    'Gift ideas for yourself.',
    Icons.redeem_outlined,
    Color(0xffe6eee7),
    optionalList: OptionalList.wishes,
  ),
  more(
    'More',
    'People, your lists, and anything not on the bottom bar.',
    Icons.more_horiz_rounded,
    Color(0xffe6eee7),
  );

  const Area(
    this.title,
    this.description,
    this.icon,
    this._tint, {
    this.optionalList,
  });
  final String title;
  final String description;
  final IconData icon;
  final Color _tint;
  Color get tint => washFor(_tint);
  final OptionalList? optionalList;

  static Area forList(OptionalList list) =>
      values.firstWhere((area) => area.optionalList == list);

  static Area forAppList(AppList list) => switch (list) {
    AppList.shopping => shopping,
    AppList.lifeAdmin => admin,
    _ => forList(list.optionalList!),
  };
}

/// A heading with a rule after it, between Home's time groups.
class _SectionDivider extends StatelessWidget {
  const _SectionDivider(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Row(
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: muted,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(height: 1)),
        ],
      ),
    ),
  );
}

typedef _Upcoming = ({
  Area area,
  String title,
  DateTime due,
  int recordId,
  OccasionArt art,
  OccasionProgress? progress,
  String? nextStep,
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
    this.onLeaveHousehold,
    this.onOpenHousehold,
  });

  final ShoppingDatabase database;
  final ShoppingDatabase? notificationSettingsDatabase;
  final String? householdRepository;
  final Future<void> Function()? onSync;
  final ValueListenable<HouseholdSyncStatus>? syncStatus;
  final VoidCallback? onStopAutomaticSync;
  final Future<void> Function()? onLeaveHousehold;
  final Future<void> Function(String repository)? onOpenHousehold;

  @override
  State<HomePage> createState() => _HomePageState();
}

/// What's left on the lists Home can show: shopping still to get, and tasks
/// not ticked off, with how many are due today or earlier.
typedef _ListsToDo = ({int? shopping, int? tasks, int tasksDue});

class _HomePageState extends State<HomePage> {
  late var _upcoming = _loadUpcoming();
  _ListsToDo _listsToDo = (shopping: null, tasks: null, tasksDue: 0);

  /// People due a catch-up within a week, most overdue first.
  List<({HouseholdRecord person, KeepInTouch keep})> _catchUps = const [];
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
  bool get _household => widget.householdRepository != null;
  StreamSubscription<void>? _sharedChanges;
  StreamSubscription<ReminderLink>? _reminderTaps;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshDock());
    if (_household) {
      _sharedChanges = widget.database.sharedUpdates.listen((_) {
        if (!mounted) return;
        _refreshHome(() => _upcoming = _loadUpcoming());
        unawaited(_refreshNotifications());
      });
    }
    unawaited(_refreshNotifications());
    _reminderTaps = ReminderNotifications.taps.listen(_openReminder);
    unawaited(_openLaunchReminder());
    unawaited(_addGiftTasks());
  }

  /// Adds this year's "Arrange and buy a gift" tasks once they are due.
  Future<void> _addGiftTasks() async {
    try {
      if (await addDueGiftTasks(widget.database) > 0 && mounted) {
        await _refreshNotifications();
      }
    } catch (_) {
      // Gift tasks are added again next time Home opens.
    }
  }

  @override
  void dispose() {
    _reminderTaps?.cancel();
    _sharedChanges?.cancel();
    _homeChanges.dispose();
    super.dispose();
  }

  void _refreshHome(VoidCallback change) {
    setState(change);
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
    } catch (_) {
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

  void _notificationSettings() {
    _sectionNavigator.currentState!.push<void>(
      MaterialPageRoute(
        builder: (_) => NotificationSettingsPage(
          database: _notifications.settingsDatabase,
          notifications: _notifications,
        ),
      ),
    );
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
    } catch (_) {
      return (shopping: null, tasks: null, tasksDue: 0);
    }
  }

  Future<List<_Upcoming>> _loadUpcoming() async {
    final records = await Future.wait([
      widget.database.loadRecords(RecordKind.occasions),
      widget.database.loadRecords(RecordKind.renewals),
      widget.database.loadRecords(RecordKind.people),
      widget.database.loadRecords(RecordKind.gifts),
    ]);
    final upcoming = <_Upcoming>[];
    final today = DateUtils.dateOnly(DateTime.now());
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
    } catch (_) {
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
      upcoming.add((
        area: Area.people,
        recordId: person.id,
        title: showAges && born != null && born > unknownBirthYear
            ? '${person.fields['title']} turns ${due.year - born}'
            : "${person.fields['title']}'s birthday",
        due: due,
        art: OccasionArt.birthday,
        progress: occasionProgress(
          readBirthdayTasks(person, due.year),
          gifts: gifts.length,
          bought: gifts.where((gift) => !isGiftOutstanding(gift)).length,
        ),
        nextStep: null,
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
        final gifts = index == 0
            ? records[3]
                  .where((gift) => isCurrentOccasionGift(gift, record))
                  .toList()
            : const <HouseholdRecord>[];
        upcoming.add((
          area: index == 0 ? Area.occasions : Area.admin,
          recordId: record.id,
          title: fields['title']!,
          due: due,
          art: OccasionArt.forRecord(fields),
          progress: index == 0
              ? occasionProgress(
                  readOccasionTasks(fields['tasks']),
                  gifts: gifts.length,
                  bought: gifts
                      .where((gift) => !isGiftOutstanding(gift))
                      .length,
                )
              : null,
          nextStep: index == 1
              ? lifeAdminStepPlan(
                  await lifeAdminStepsFor(widget.database, fields),
                  fields,
                ).now
              : null,
        ));
      }
    }
    upcoming.sort((left, right) => left.due.compareTo(right.due));
    return upcoming;
  }

  Future<void> _open(
    Area area, {
    int? recordId,
    bool add = false,
    bool replaceStack = false,
  }) async {
    final navigator = _sectionNavigator.currentState!;
    final settings = RouteSettings(arguments: recordId == null ? area : null);
    setState(() => _activeArea = area);
    Widget buildArea(BuildContext context) => switch (area) {
      Area.shopping => ShoppingPage(
        database: widget.database,
        title: _household ? 'Household shopping' : 'Shopping List',
        onSync: _household ? _syncHousehold : null,
        addOnOpen: add,
        showAddButton: false,
        showAppBar: false,
      ),
      Area.recommendations => RecommendationsPage(
        database: widget.database,
        addOnOpen: add,
      ),
      Area.tasks || Area.wishes => OptionalListPage(
        database: widget.database,
        list: area.optionalList!,
        addOnOpen: add,
        highlightRecordId: recordId,
        onChanged: _refreshNotifications,
      ),
      Area.people => PeoplePage(
        database: widget.database,
        addOnOpen: add,
        embedded: true,
        openBirthdayId: recordId,
        reminderPreferences: _notifications.settingsDatabase,
        onRecordsChanged: _refreshNotifications,
      ),
      Area.more => ListsPage(
        database: widget.database,
        openList: (list) => _open(Area.forAppList(list)),
        openListSettings: _openListSettings,
        offTheBar: [
          for (final (destination, area, colour) in [
            (DockDestination.occasions, Area.occasions, AreaColour.occasions),
            (DockDestination.people, Area.people, AreaColour.birthdays),
            (DockDestination.gifts, Area.gifts, AreaColour.birthdays),
          ])
            if (!_dock.contains(destination))
              (
                label: destination.label,
                icon: destination.icon,
                colour: colour,
                open: () => _open(area),
              ),
        ],
      ),
      _ => PlanningPage(
        database: widget.database,
        kind: switch (area) {
          Area.occasions => RecordKind.occasions,
          Area.gifts => RecordKind.gifts,
          Area.admin => RecordKind.renewals,
          Area.people ||
          Area.shopping ||
          Area.recommendations ||
          Area.tasks ||
          Area.wishes ||
          Area.more => throw StateError('This area opens its own page'),
        },
        title: area.title,
        icon: area.icon,
        tint: area.tint,
        addOnOpen: add,
        showAddButton: false,
        showAppBar: recordId != null,
        openOccasionId: area == Area.occasions ? recordId : null,
        openRenewalId: area == Area.admin ? recordId : null,
        onRecordsChanged: _refreshNotifications,
        reminderPreferences: _notifications.settingsDatabase,
      ),
    };
    final route = replaceStack
        ? navigator.pushAndRemoveUntil<void>(
            PageRouteBuilder<void>(
              settings: settings,
              pageBuilder: (context, _, _) => buildArea(context),
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
            ),
            (route) => route.isFirst,
          )
        : navigator.push<void>(
            MaterialPageRoute(builder: buildArea, settings: settings),
          );
    await route;
    if (mounted) {
      _refreshHome(() {
        if (!navigator.canPop()) _activeArea = null;
        _upcoming = _loadUpcoming();
      });
    }
  }

  void _select(Area? area) {
    if (area == null) {
      _sectionNavigator.currentState!.popUntil((route) => route.isFirst);
    } else {
      unawaited(_open(area, replaceStack: true));
    }
  }

  Future<void> _refreshDock() async {
    try {
      final layout = await loadDock(
        widget.database,
        optionalLists: await widget.database.readOptionalLists(),
      );
      if (mounted) setState(() => _dock = layout);
    } catch (_) {
      // Keep the available dock when local preference storage is unavailable.
    }
  }

  Future<void> _editDock() async {
    try {
      final enabled = await widget.database.readOptionalLists();
      if (!mounted) return;
      final layout = await _sectionNavigator.currentState!
          .push<List<DockDestination>>(
            MaterialPageRoute(
              builder: (_) =>
                  DockEditorPage(layout: _dock, optionalLists: enabled),
            ),
          );
      if (!mounted || layout == null) return;
      await saveDock(widget.database, layout);
      if (mounted) setState(() => _dock = layout);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not change bottom navigation.')),
        );
      }
    }
  }

  DockDestination get _dockSelection {
    final active = switch (_activeArea) {
      null => DockDestination.home,
      Area.occasions => DockDestination.occasions,
      Area.shopping => DockDestination.shopping,
      Area.more => DockDestination.more,
      Area.people => DockDestination.people,
      Area.gifts => DockDestination.gifts,
      Area.admin => DockDestination.lifeAdmin,
      Area.recommendations => DockDestination.recommendations,
      Area.tasks => DockDestination.tasks,
      Area.wishes => DockDestination.wishes,
    };
    return _dock.contains(active) ? active : DockDestination.more;
  }

  void _selectDock(DockDestination destination) {
    if (destination == DockDestination.add) {
      unawaited(_showQuickAdd());
      return;
    }
    _select(switch (destination) {
      DockDestination.home => null,
      DockDestination.occasions => Area.occasions,
      DockDestination.shopping => Area.shopping,
      DockDestination.more => Area.more,
      DockDestination.people => Area.people,
      DockDestination.gifts => Area.gifts,
      DockDestination.lifeAdmin => Area.admin,
      DockDestination.recommendations => Area.recommendations,
      DockDestination.tasks => Area.tasks,
      DockDestination.wishes => Area.wishes,
      DockDestination.add => throw StateError('Quick add opens a menu'),
    });
  }

  Future<void> _showQuickAdd() async {
    ScaffoldMessenger.of(context).clearSnackBars();
    Set<AppList> enabled = {AppList.shopping, AppList.lifeAdmin};
    try {
      enabled = await widget.database.readEnabledLists();
    } catch (_) {
      // Core destinations remain available if the setting cannot load.
    }
    if (!mounted) return;
    final options = [
      (Area.occasions, 'Occasion'),
      (Area.gifts, 'Gift idea'),
      if (enabled.contains(AppList.shopping)) (Area.shopping, 'Shopping item'),
      if (enabled.contains(AppList.tasks)) (Area.tasks, 'Task'),
      if (enabled.contains(AppList.lifeAdmin)) (Area.admin, 'Life Admin item'),
      if (enabled.contains(AppList.wishes)) (Area.wishes, 'Wish'),
      if (enabled.contains(AppList.recommendations))
        (Area.recommendations, 'Recommendation'),
    ];
    // The screen you're on gets its own big button at the bottom, and a
    // screen such as an occasion plan or a person can change what the gift
    // and task buttons add.
    final target = QuickAdd.current;
    final here = options
        .where(
          (option) =>
              option.$1 == _sectionObserver.area &&
              option.$1 != Area.gifts &&
              option.$1 != Area.tasks,
        )
        .firstOrNull;
    final AddOption? primary = target?.onPrimary != null
        ? (
            key: 'here',
            label: target!.primaryLabel!,
            leading:
                target.primaryLeading ??
                (here == null
                    ? const Icon(Icons.add_rounded)
                    : _AreaIcon(area: here.$1)),
          )
        : here == null || target?.onGift != null || target?.onTask != null
        ? null
        : (
            key: here.$1.name,
            label: _addLabel(here.$1, here.$2),
            leading: _AreaIcon(area: here.$1),
          );
    final choice = await showAddChooser(
      context,
      forName: target?.forName,
      showTask: enabled.contains(AppList.tasks) || target?.onTask != null,
      primary: primary,
      others: [
        if (primary?.label != 'Add a person')
          (
            key: 'person',
            label: 'Person',
            leading: const RyIconTile('section-people', size: 36),
          ),
        for (final option in options)
          if (option.$1 != Area.gifts &&
              option.$1 != Area.tasks &&
              !(primary != null && option == here))
            (
              key: option.$1.name,
              label: option.$2,
              leading: _AreaIcon(area: option.$1),
            ),
      ],
    );
    if (choice == null || !mounted) return;
    final onHere = switch (choice) {
      'here' => target?.onPrimary,
      'gift' => target?.onGift,
      'task' => target?.onTask,
      _ => null,
    };
    if (onHere != null) {
      await onHere();
      if (mounted) {
        _refreshHome(() => _upcoming = _loadUpcoming());
        await _refreshNotifications();
      }
      return;
    }
    _sectionNavigator.currentState!.popUntil((route) => route.isFirst);
    switch (choice) {
      case 'gift':
        await _open(Area.gifts, add: true);
      case 'task':
        if (await editTask(context, widget.database) && mounted) {
          await _refreshNotifications();
        }
      case 'person':
        await _open(Area.people, add: true);
      default:
        await _open(Area.values.byName(choice), add: true);
    }
  }

  static String _addLabel(Area area, String label) => switch (area) {
    Area.occasions => 'Add an occasion',
    Area.people => 'Add a person',
    Area.admin => 'Add a Life Admin item',
    Area.recommendations => 'Add a recommendation',
    _ => 'Add a ${label.toLowerCase()}',
  };

  Future<void> _showBackups({bool startBackup = false}) async {
    final restored = await _sectionNavigator.currentState!.push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            BackupPage(database: widget.database, startBackup: startBackup),
      ),
    );
    if (restored == true && mounted) {
      _refreshHome(() {
        _upcoming = _loadUpcoming();
      });
    }
  }

  void _showDebug() {
    final navigator = _sectionNavigator.currentState!;
    navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => DebugPage(
          database: widget.database,
          notifications: _notifications,
          onDataChanged: () {
            if (!mounted) return;
            _refreshHome(() => _upcoming = _loadUpcoming());
            unawaited(_refreshNotifications());
          },
        ),
      ),
    );
  }

  void _openListSettings(AppList list) {
    final navigator = _sectionNavigator.currentState!;
    switch (list) {
      case AppList.shopping:
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => ShoppingSettingsPage(database: widget.database),
          ),
        );
      case AppList.lifeAdmin:
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => LifeAdminSettingsPage(
              database: widget.database,
              reminderPreferences: _notifications.settingsDatabase,
              onChanged: () async {
                if (!mounted) return;
                _refreshHome(() => _upcoming = _loadUpcoming());
                await _refreshNotifications();
              },
            ),
          ),
        );
      case AppList.tasks:
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => TaskSettingsPage(database: widget.database),
          ),
        );
      case AppList.wishes:
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => ListSettingsPage(
              database: widget.database,
              list: OptionalList.wishes,
            ),
          ),
        );
      default:
        unawaited(_open(Area.forAppList(list)));
    }
  }

  void _pushSettings(Widget page) => _sectionNavigator.currentState!.push<void>(
    MaterialPageRoute(builder: (_) => page),
  );

  void _showAppSettings() => _sectionNavigator.currentState!.push<void>(
    MaterialPageRoute(
      builder: (_) => AppSettingsPage(
        household: _household,
        openSync: _showSyncSettings,
        openWorkspace: _showWorkspaceSettings,
        openNotifications: _notificationSettings,
        editDock: _editDock,
        openOccasionSettings: () => _pushSettings(
          OccasionSettingsPage(
            reminderPreferences: _notifications.settingsDatabase,
            onChanged: _refreshNotifications,
          ),
        ),
        openBirthdaySettings: () => _pushSettings(
          PeopleSettingsPage(
            database: widget.database,
            reminderPreferences: _notifications.settingsDatabase,
            onChanged: _refreshNotifications,
          ),
        ),
        openListsSettings: () => _pushSettings(
          ListsSettingsPage(
            database: widget.database,
            openListSettings: _openListSettings,
          ),
        ),
        openLook: () => _pushSettings(
          LookSettingsPage(database: _notifications.settingsDatabase),
        ),
        openAbout: () => _pushSettings(const AboutRememberYouPage()),
        openDebug: _household || !debugToolsEnabled ? null : _showDebug,
      ),
    ),
  );

  void _showSyncSettings() => _sectionNavigator.currentState!.push<void>(
    MaterialPageRoute(
      builder: (_) => SyncSettingsPage(
        database: widget.database,
        backupNow: () => _showBackups(startBackup: true),
        openBackups: _showBackups,
        repository: widget.householdRepository,
        syncStatus: widget.syncStatus,
        onSync: _household ? _syncHousehold : null,
        stopAutomaticSync: widget.onStopAutomaticSync,
      ),
    ),
  );

  Future<void> _showWorkspaceSettings() async {
    if (_household) {
      final leave = await _sectionNavigator.currentState!.push<bool>(
        MaterialPageRoute(
          builder: (_) => HouseholdSettingsPage(
            repository: widget.householdRepository!,
            status: widget.syncStatus!,
            onSync: _syncHousehold,
            onStopAutomaticSync: widget.onStopAutomaticSync!,
          ),
        ),
      );
      if (leave != true || !mounted) return;
      if (widget.onLeaveHousehold case final onLeave?) {
        try {
          await onLeave();
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not leave. Try again.')),
            );
          }
        }
      } else {
        Navigator.pop(context);
      }
      return;
    }
    await _showModes(context, open: widget.onOpenHousehold);
  }

  static int _daysUntil(DateTime due) {
    final today = DateUtils.dateOnly(DateTime.now());
    return DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  }

  static String _kindLabel(_Upcoming item) => switch (item.area) {
    Area.people => 'Birthday',
    Area.admin => 'Life Admin',
    _ => 'Occasion',
  };

  static String? _tickedOff(OccasionProgress? progress) =>
      progress == null || progress.total == 0
      ? null
      : '${progress.total - progress.left} of ${progress.total} ticked off';

  static String? _giftStatus(OccasionProgress? progress) {
    if (progress == null || progress.gifts == 0) return null;
    if (progress.bought == progress.gifts) {
      return progress.gifts == 1 ? 'Gift bought' : 'All gifts bought';
    }
    if (progress.gifts == 1) return 'Gift not bought yet';
    return '${progress.bought} of ${progress.gifts} gifts bought';
  }

  Widget _artFor(_Upcoming item, double size) => item.area == Area.admin
      ? LifeAdminArtwork(title: item.title, size: size)
      : OccasionArtwork(art: item.art, size: size);

  /// Adds a gift idea straight onto a birthday or occasion plan.
  Future<void> _addGiftTo(_Upcoming item) async {
    unawaited(_open(item.area, recordId: item.recordId));
    // Let the plan open and offer its own gift button.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await QuickAdd.current?.onGift?.call();
  }

  /// The big card at the top: the next thing to plan for.
  Widget _nextUpCard(_Upcoming item) {
    final days = _daysUntil(item.due);
    final when = switch (days) {
      < 0 => '${-days} ${days == -1 ? 'DAY' : 'DAYS'} OVERDUE',
      0 => 'TODAY',
      1 => 'TOMORROW',
      _ => 'IN $days DAYS',
    };
    final colour = switch (item.area) {
      Area.admin => AreaColour.admin,
      Area.occasions => AreaColour.occasions,
      _ => AreaColour.birthdays,
    };
    final progress = item.progress;
    final ticked = _tickedOff(progress);
    final gifts = _giftStatus(progress);
    final name = item.area == Area.people
        ? item.title
              .replaceFirst(RegExp(r"( turns \d+|'s birthday)$"), '')
              .split(' ')
              .first
        : null;
    final open = _syncing
        ? null
        : () => _open(item.area, recordId: item.recordId);
    return Container(
      key: const ValueKey('home-next-up'),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: porcelain,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: rule),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0f1e2433),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _artFor(item, 52),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'NEXT UP · $when',
                            style: TextStyle(
                              color: days < 0 ? coral : colour.foreground,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.title,
                            style: const TextStyle(
                              fontSize: 22,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (item.area == Area.admin && item.nextStep != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Next: ${item.nextStep}',
                    style: TextStyle(color: muted),
                  ),
                ],
                if (ticked != null) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(ticked, style: TextStyle(color: muted)),
                      ),
                      if (gifts != null)
                        Text(gifts, style: TextStyle(color: muted)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: progress!.completedFraction,
                    semanticsLabel:
                        'Plan progress, ${progress.total - progress.left} of ${progress.total} done',
                    borderRadius: BorderRadius.circular(8),
                    minHeight: 7,
                    backgroundColor: track,
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      flex: 6,
                      child: FilledButton(
                        onPressed: open,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: FittedBox(
                          child: Text(
                            name != null
                                ? 'Open $name’s page'
                                : item.area == Area.admin
                                ? 'What to do now'
                                : 'Open plan',
                          ),
                        ),
                      ),
                    ),
                    if (item.area != Area.admin) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 5,
                        child: OutlinedButton(
                          onPressed: _syncing ? null : () => _addGiftTo(item),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            foregroundColor: ink,
                            side: BorderSide(color: rule, width: 1.5),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const FittedBox(child: Text('Add gift idea')),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One row under Coming up: a date block, what it is, and its icon.
  Widget _comingUpRow(_Upcoming item) {
    final days = _daysUntil(item.due);
    const weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    final weekday = weekdays[item.due.weekday - 1];
    const months = [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    final now = DateTime.now();
    // The month shows once a date leaves this month, and the year once it
    // leaves this year, such as "JAN ’27".
    final short = (item.due.year % 100).toString().padLeft(2, '0');
    final month = item.due.year == now.year && item.due.month == now.month
        ? null
        : item.due.year != now.year
        ? '${months[item.due.month - 1]} ’$short'
        : months[item.due.month - 1];
    final progress = item.progress;
    final detail = [
      if (days < 0)
        '${-days} ${days == -1 ? 'day' : 'days'} overdue'
      else
        _kindLabel(item),
      if (item.area == Area.admin && item.nextStep != null)
        'Next: ${item.nextStep}'
      else if (_tickedOff(progress) case final ticked?)
        ticked,
    ].join(' · ');
    return InkWell(
      onTap: _syncing ? null : () => _open(item.area, recordId: item.recordId),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Column(
                key: ValueKey('date-block-${item.recordId}'),
                children: [
                  Text(
                    weekday,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: muted,
                    ),
                  ),
                  Text(
                    '${item.due.day}',
                    style: TextStyle(
                      fontSize: 24,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      color: days < 0 ? coral : ink,
                    ),
                  ),
                  if (month != null)
                    Text(
                      month,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: days < 0 ? coral : muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _artFor(item, 36),
          ],
        ),
      ),
    );
  }

  Future<void> _openPerson(int id) async {
    await _sectionNavigator.currentState!.push<void>(
      MaterialPageRoute(
        builder: (_) => PersonPage(
          database: widget.database,
          personId: id,
          reminderPreferences: _notifications.settingsDatabase,
          onRecordsChanged: _refreshNotifications,
        ),
      ),
    );
    if (mounted) _refreshHome(() => _upcoming = _loadUpcoming());
  }

  /// Faces of the people due a catch-up, with a nudge for the first.
  Widget? _keepInTouch(DateTime today) {
    if (_catchUps.isEmpty) return null;
    final first = _catchUps.first;
    final firstName = (first.person.fields['title'] ?? '').split(' ').first;
    final last = first.keep.lastEntry;
    final nudge = last == null
        ? 'Time to catch up with $firstName.'
        : 'It’s been ${agoLabel(last.date, today).replaceFirst(' ago', '')} '
              'since you ${switch (last.how) {
                CatchUpWay.saw => 'saw',
                CatchUpWay.called => 'called',
                CatchUpWay.messaged => 'messaged',
                CatchUpWay.video => 'video called',
              }} $firstName.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HomeHeading(
          'Keep in touch',
          action: 'See all',
          onAction: _syncing ? null : () => _open(Area.people),
        ),
        Container(
          key: const ValueKey('home-keep-in-touch'),
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
          decoration: BoxDecoration(
            color: porcelain,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: rule),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final item in _catchUps.take(4))
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _syncing
                            ? null
                            : () => _openPerson(item.person.id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            children: [
                              KeepInTouchAvatar(
                                item.person.fields['title'] ?? '',
                                size: 52,
                                ring: keepInTouchColour(item.keep, today),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                (item.person.fields['title'] ?? '')
                                    .split(' ')
                                    .first,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                keepInTouchStatus(item.keep, today),
                                maxLines: 1,
                                style: TextStyle(
                                  color: keepInTouchColour(item.keep, today),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Divider(height: 24, color: rule),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.local_cafe_outlined,
                      size: 18,
                      color: AreaColour.lists.foreground,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        nudge,
                        style: TextStyle(color: muted, fontSize: 13.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Shopping and Tasks, shown only when there's something on them to do.
  Widget? _yourLists() {
    final lists = _listsToDo;
    final cards = [
      if (lists.shopping case final count? when count > 0)
        _ListCard(
          key: const ValueKey('home-list-shopping'),
          icon: Icons.shopping_basket_outlined,
          colour: AreaColour.lists,
          title: 'Shopping',
          detail: '$count to get',
          onTap: _syncing ? null : () => _open(Area.shopping),
        ),
      if (lists.tasks case final count? when count > 0)
        _ListCard(
          key: const ValueKey('home-list-tasks'),
          icon: Icons.checklist_rounded,
          colour: AreaColour.ink,
          title: 'Tasks',
          detail: lists.tasksDue > 0
              ? '${lists.tasksDue} due today'
              : '$count to do',
          onTap: _syncing ? null : () => _open(Area.tasks),
        ),
    ];
    if (cards.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HomeHeading(
          'Your lists',
          action: 'All lists',
          onAction: _syncing ? null : () => _open(Area.more),
        ),
        Row(
          children: [
            for (final (index, card) in cards.indexed) ...[
              if (index > 0) const SizedBox(width: 10),
              Expanded(child: card),
            ],
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_syncing,
    child: Scaffold(
      body: NavigatorPopHandler(
        onPopWithResult: (result) =>
            _sectionNavigator.currentState!.pop(result),
        child: HeroControllerScope.none(
          child: Navigator(
            key: _sectionNavigator,
            observers: [_sectionObserver],
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => ListenableBuilder(
                listenable: _homeChanges,
                builder: (context, _) => _buildHome(context),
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
              final upcoming = snapshot.data;
              final header = _homeHeader();
              if (snapshot.hasError || upcoming == null || upcoming.isEmpty) {
                return ListView(
                  padding: padding,
                  children: [
                    header,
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
                      Card(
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
                      ?_keepInTouch(DateUtils.dateOnly(DateTime.now())),
                      ?_yourLists(),
                    ],
                  ],
                );
              }
              final today = DateUtils.dateOnly(DateTime.now());
              final nextUp = upcoming.first;
              final rest = upcoming.skip(1).toList();
              final headsUp = _headsUp(upcoming, except: nextUp);
              final lists = _yourLists();
              final rows = <Widget>[
                header,
                _nextUpCard(nextUp),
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
              for (final MapEntry(key: label, value: items)
                  in sections.entries) {
                rows
                  ..add(_SectionDivider(label))
                  ..add(
                    Container(
                      margin: const EdgeInsets.only(bottom: 4),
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

  /// Warns about the nearest Life Admin item and says what to do about it.
  Widget? _headsUp(List<_Upcoming> upcoming, {_Upcoming? except}) {
    final today = DateUtils.dateOnly(DateTime.now());
    final soon = DateTime(today.year, today.month, today.day + 14);
    final item = upcoming
        .where((item) => item.area == Area.admin && !item.due.isAfter(soon))
        .firstOrNull;
    if (item == null || item == except) return null;
    final overdue = item.due.isBefore(today);
    final days = _daysUntil(item.due);
    final when = overdue
        ? 'is overdue'
        : switch (days) {
            0 => 'is due today',
            1 => 'is due tomorrow',
            _ => 'is due in $days days',
          };
    final tint = palette.dark
        ? const Color(0xffffb59a)
        : const Color(0xff8a2f1c);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: palette.dark ? const Color(0xff3d2a20) : const Color(0xffFBE4DC),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: const ValueKey('home-heads-up'),
          borderRadius: BorderRadius.circular(18),
          onTap: _syncing
              ? null
              : () => _open(Area.admin, recordId: item.recordId),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Icon(Icons.notifications_none_rounded, color: tint),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                          text: 'Heads up: ',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(
                          text:
                              '${item.title} $when.'
                              '${item.nextStep == null ? '' : ' Next: ${item.nextStep}.'}',
                        ),
                      ],
                    ),
                    style: TextStyle(color: tint, height: 1.35),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: tint),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _homeHeader() => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: PageHeader(
      subtitle: _household
          ? widget.householdRepository!
          : MaterialLocalizations.of(context).formatFullDate(DateTime.now()),
      title: _household ? 'Our page' : 'Today’s page',
      actions: [
        CircleIconButton(
          icon: Icons.settings_outlined,
          tooltip: 'Settings',
          onPressed: _syncing ? null : _showAppSettings,
        ),
      ],
    ),
  );
}

class _SectionObserver extends NavigatorObserver {
  Area? area;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    final destination = topRoute.settings.arguments;
    area = destination is Area ? destination : null;
  }
}

class _BottomDock extends StatelessWidget {
  const _BottomDock({
    required this.layout,
    required this.current,
    required this.enabled,
    required this.onSelect,
  });

  final List<DockDestination> layout;
  final DockDestination current;
  final bool enabled;
  final ValueChanged<DockDestination> onSelect;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: porcelain,
      border: Border(top: BorderSide(color: rule)),
    ),
    child: SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SizedBox(
            height: 74,
            child: Row(
              children: [
                for (final destination in layout)
                  if (destination == DockDestination.add)
                    Expanded(
                      child: Center(
                        child: IconButton.filled(
                          tooltip: 'Jot something down',
                          onPressed: enabled
                              ? () => onSelect(destination)
                              : null,
                          style: IconButton.styleFrom(
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primary,
                            foregroundColor: warmWhite,
                            fixedSize: const Size.square(56),
                            elevation: 4,
                            shadowColor: const Color(0x2e1e2433),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          icon: Icon(destination.icon, size: 28),
                        ),
                      ),
                    )
                  else
                    _destination(
                      context,
                      destination.label,
                      destination.icon,
                      destination == current,
                      () => onSelect(destination),
                    ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _destination(
    BuildContext context,
    String label,
    IconData icon,
    bool selected,
    VoidCallback tap,
  ) {
    final color = selected ? ink : muted;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: enabled ? tap : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 56,
                height: 30,
                decoration: BoxDecoration(
                  color: selected
                      ? Theme.of(context).colorScheme.primaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeBackdrop extends StatelessWidget {
  const _HomeBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(color: paper, child: child);
}

class _AreaIcon extends StatelessWidget {
  const _AreaIcon({required this.area});
  final Area area;

  @override
  Widget build(BuildContext context) => AreaTile(
    icon: area.icon,
    size: 44,
    colour: switch (area) {
      Area.occasions => AreaColour.occasions,
      Area.people || Area.gifts || Area.wishes => AreaColour.birthdays,
      Area.admin || Area.recommendations => AreaColour.admin,
      Area.tasks || Area.more => AreaColour.ink,
      Area.shopping => AreaColour.lists,
    },
  );
}

Future<void> _showModes(
  BuildContext context, {
  Future<void> Function(String repository)? open,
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
  final repository = await requestHouseholdRepository(context);
  if (repository == null || !context.mounted) return;
  try {
    await open(repository);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the household. Try again.'),
        ),
      );
    }
  }
}

/// A heading on Home, such as "Coming up", with an optional link.
class _HomeHeading extends StatelessWidget {
  const _HomeHeading(this.title, {this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 0, 2),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        if (action case final label?)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(foregroundColor: muted),
            child: Text(label),
          ),
      ],
    ),
  );
}

/// A list on Home with what's left on it, such as "Shopping · 20 to get".
class _ListCard extends StatelessWidget {
  const _ListCard({
    super.key,
    required this.icon,
    required this.colour,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final AreaColour colour;
  final String title;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: porcelain,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: rule),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            AreaTile(icon: icon, size: 42, colour: colour),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
