import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'debug_page.dart';
import 'home_sections.dart';
import '../../app/ry_icons.dart';
import '../../app/quick_add.dart';
import '../lists/task_editor_page.dart';
import '../people/add_chooser.dart';
import '../people/people_gifts.dart';
import '../people/people_page.dart';

import '../../app/design.dart';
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
import '../planning/birthday_settings_page.dart';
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
    'Birthdays',
    'Everyone you celebrate, with their gift ideas.',
    Icons.cake_outlined,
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
  catchUp(
    'Catch Up',
    'Visit history and reminders.',
    Icons.groups_outlined,
    Color(0xffe6eee7),
    optionalList: OptionalList.catchUp,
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
    this.tint, {
    this.optionalList,
  });
  final String title;
  final String description;
  final IconData icon;
  final Color tint;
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
            style: const TextStyle(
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

class _HomePageState extends State<HomePage> {
  late var _upcoming = _loadUpcoming();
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
      RecordKind.catchUp => Area.catchUp,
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
    for (final person in records[2]) {
      final due = birthdayPlanDate(person, today);
      if (due == null) continue;
      final gifts = records[3].where(
        (gift) => plannedBirthdayGiftYear(gift, person.id) == due.year,
      );
      upcoming.add((
        area: Area.people,
        recordId: person.id,
        title: "${person.fields['title']}'s birthday",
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
              ? nextLifeAdminStep(
                  await lifeAdminStepsFor(widget.database, fields),
                )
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
      Area.tasks || Area.catchUp || Area.wishes => OptionalListPage(
        database: widget.database,
        list: area.optionalList!,
        addOnOpen: add,
        highlightRecordId: recordId,
        onChanged: _refreshNotifications,
      ),
      Area.more => ListsPage(
        database: widget.database,
        openList: (list) => _open(Area.forAppList(list)),
        openListSettings: _openListSettings,
        openPeople: () => _openPeople(),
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
          Area.people => RecordKind.people,
          Area.occasions => RecordKind.occasions,
          Area.gifts => RecordKind.gifts,
          Area.admin => RecordKind.renewals,
          Area.shopping ||
          Area.recommendations ||
          Area.tasks ||
          Area.catchUp ||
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
        openBirthdayId: area == Area.people ? recordId : null,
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
      Area.catchUp => DockDestination.catchUp,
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
      DockDestination.catchUp => Area.catchUp,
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
      (Area.people, 'Birthday plan'),
      (Area.gifts, 'Gift idea'),
      if (enabled.contains(AppList.shopping)) (Area.shopping, 'Shopping item'),
      if (enabled.contains(AppList.tasks)) (Area.tasks, 'Task'),
      if (enabled.contains(AppList.lifeAdmin)) (Area.admin, 'Life Admin item'),
      if (enabled.contains(AppList.catchUp)) (Area.catchUp, 'Track a visit'),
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
        await _openPeople(add: true);
      default:
        await _open(Area.values.byName(choice), add: true);
    }
  }

  static String _addLabel(Area area, String label) => switch (area) {
    Area.occasions => 'Add an occasion',
    Area.people => 'Add a birthday plan',
    Area.admin => 'Add a Life Admin item',
    Area.catchUp => label,
    Area.recommendations => 'Add a recommendation',
    _ => 'Add a ${label.toLowerCase()}',
  };

  Future<void> _openPeople({bool add = false}) async {
    await _sectionNavigator.currentState!.push<void>(
      MaterialPageRoute(
        builder: (_) => PeoplePage(database: widget.database, addOnOpen: add),
      ),
    );
    if (mounted) _refreshHome(() => _upcoming = _loadUpcoming());
  }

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
      case AppList.catchUp || AppList.wishes:
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => ListSettingsPage(
              database: widget.database,
              list: list == AppList.catchUp
                  ? OptionalList.catchUp
                  : OptionalList.wishes,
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
          BirthdaySettingsPage(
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
        openDebug: _household ? null : _showDebug,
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

  Widget _upcomingCard(_Upcoming item) {
    final today = DateUtils.dateOnly(DateTime.now());
    final days = DateTime.utc(
      item.due.year,
      item.due.month,
      item.due.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    final timing = switch (days) {
      < 0 => '${-days} ${days == -1 ? 'day' : 'days'} overdue',
      0 => 'Today',
      1 => 'Tomorrow',
      _ => '$days days to go',
    };
    final art = item.art;
    final progress = item.progress;
    final hasProgress = progress != null && progress.total > 0;
    final remaining = hasProgress
        ? progress.left == 0
              ? 'All caught up'
              : occasionRemainingLabel(progress.left)
        : null;
    final giftCount = progress != null && progress.gifts > 0
        ? '${progress.bought} of ${progress.gifts} ${progress.gifts == 1 ? 'gift' : 'gifts'}'
        : null;
    final open = _syncing
        ? null
        : () => _open(item.area, recordId: item.recordId);
    final isAdmin = item.area == Area.admin;
    final summary = <String>[
      if (isAdmin && item.nextStep != null) 'Next: ${item.nextStep}',
      if (!isAdmin && giftCount != null) '$giftCount purchased',
      if (!isAdmin && remaining != null) remaining,
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
          child: Row(
            children: [
              isAdmin
                  ? LifeAdminArtwork(title: item.title, size: 44)
                  : OccasionArtwork(art: art, size: 44),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      timing,
                      style: TextStyle(
                        color: days < 0 ? coral : muted,
                        fontWeight: days <= 1
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    for (final line in summary) ...[
                      const SizedBox(height: 2),
                      Text(line, style: const TextStyle(color: pine)),
                    ],
                    if (hasProgress) ...[
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: progress.completedFraction,
                        semanticsLabel:
                            'Plan progress, ${progress.total - progress.left} of ${progress.total} done',
                        borderRadius: BorderRadius.circular(8),
                        minHeight: 6,
                        backgroundColor: track,
                        color: pine,
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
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
                    else
                      Card(
                        child: ListTile(
                          leading: const Icon(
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
                  ],
                );
              }
              final today = DateUtils.dateOnly(DateTime.now());
              final rows = <Widget>[];
              String? section;
              for (final item in upcoming) {
                final next = homeSectionFor(item.due, today);
                if (next != section) {
                  section = next;
                  rows.add(_SectionDivider(next));
                }
                rows.add(_upcomingCard(item));
              }
              return ListView.builder(
                padding: padding,
                itemCount: rows.length + 1,
                itemBuilder: (context, index) => index == 0
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [header, ?_headsUp(upcoming)],
                      )
                    : rows[index - 1],
              );
            },
          ),
        ),
      ),
    ),
  );

  /// Warns about the nearest Life Admin item and says what to do about it.
  Widget? _headsUp(List<_Upcoming> upcoming) {
    final today = DateUtils.dateOnly(DateTime.now());
    final soon = DateTime(today.year, today.month, today.day + 14);
    final item = upcoming
        .where((item) => item.area == Area.admin && !item.due.isAfter(soon))
        .firstOrNull;
    if (item == null) return null;
    final overdue = item.due.isBefore(today);
    final days = DateTime.utc(
      item.due.year,
      item.due.month,
      item.due.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    final when = overdue
        ? 'is overdue'
        : switch (days) {
            0 => 'is due today',
            1 => 'is due tomorrow',
            _ => 'is due in $days days',
          };
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: overdue ? const Color(0xffFBE4DC) : const Color(0xffF6EACB),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: _syncing
              ? null
              : () => _open(Area.admin, recordId: item.recordId),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Icon(
                  Icons.campaign_outlined,
                  color: overdue ? coral : const Color(0xff8A6512),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Heads up: ${item.title} $when',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (item.nextStep case final step?)
                        Text('Next step: $step'),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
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
    decoration: const BoxDecoration(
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
      Area.catchUp => AreaColour.occasions,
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
