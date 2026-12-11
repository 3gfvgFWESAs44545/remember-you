import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'debug_page.dart';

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
import '../planning/reminder_notifications.dart';
import '../planning/notification_settings_page.dart';
import '../recommendations/recommendations_page.dart';
import '../settings/dock_editor_page.dart';
import '../settings/more_page.dart';
import '../settings/sync_settings_page.dart';
import '../shopping/shopping_page.dart';

enum Area {
  people(
    'People',
    'Keep the people you plan for together.',
    Icons.people_outline,
    Color(0xffffead6),
  ),
  occasions(
    'Occasions',
    'Birthdays, anniversaries and dates to remember.',
    Icons.cake_outlined,
    Color(0xfff8e1e4),
  ),
  gifts(
    'Gifts',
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
    'Open your other areas and lists.',
    Icons.grid_view_rounded,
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
}

typedef _Upcoming = ({
  Area area,
  String title,
  DateTime due,
  int recordId,
  OccasionArt art,
  OccasionProgress? progress,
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
      ));
    }
    for (var index = 0; index < 2; index++) {
      for (final record in records[index]) {
        final fields = record.fields;
        final due = DateTime.tryParse(fields['date'] ?? '');
        if (due == null || fields['complete'] == 'yes') {
          continue;
        }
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
      Area.more => MorePage(
        database: widget.database,
        openPeople: () => _open(Area.people),
        openGifts: () => _open(Area.gifts),
        openLifeAdmin: () => _open(Area.admin),
        openList: (list) => _open(Area.forList(list)),
        editOptionalLists: _showOptionalLists,
        openSettings: _showAppSettings,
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
    Set<OptionalList> enabled = {};
    try {
      enabled = await widget.database.readOptionalLists();
    } catch (_) {
      // Core destinations remain available if the setting cannot load.
    }
    if (!mounted) return;
    final options = [
      (Area.shopping, 'Shopping list item'),
      (Area.gifts, 'Gift idea'),
      (Area.people, 'Person'),
      (Area.occasions, 'Occasion'),
      (Area.admin, 'Life Admin reminder'),
      if (enabled.contains(OptionalList.recommendations))
        (Area.recommendations, 'Recommendation'),
      if (enabled.contains(OptionalList.tasks)) (Area.tasks, 'Task'),
      if (enabled.contains(OptionalList.catchUp))
        (Area.catchUp, 'Track a visit'),
      if (enabled.contains(OptionalList.wishes)) (Area.wishes, 'Wish'),
    ];
    final suggested = options
        .where((option) => option.$1 == _sectionObserver.area)
        .firstOrNull;
    final area = await showModalBottomSheet<Area>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        Widget optionTile((Area, String) option) => ListTile(
          leading: _AreaIcon(area: option.$1),
          title: Text(option.$2),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.pop(sheetContext, option.$1),
        );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'Quick add',
                    style: pageHeading.copyWith(fontSize: 24),
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final option in options)
                          if (option != suggested) optionTile(option),
                      ],
                    ),
                  ),
                ),
                if (suggested != null) ...[
                  const Divider(height: 20),
                  Material(
                    color: softSage,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: optionTile(suggested),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
    if (area != null && mounted) {
      _sectionNavigator.currentState!.popUntil((route) => route.isFirst);
      await _open(area, add: true);
    }
  }

  Future<void> _showOptionalLists(Set<OptionalList> enabled) async {
    final selected = {...enabled};
    final selection = await showDialog<Set<OptionalList>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Optional lists'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final list in OptionalList.values)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(list.label),
                  subtitle: Text(list.description),
                  value: selected.contains(list),
                  onChanged: (value) => setDialogState(() {
                    if (value) {
                      selected.add(list);
                    } else {
                      selected.remove(list);
                    }
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selected),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (selection == null || setEquals(selection, enabled) || !mounted) return;
    try {
      await widget.database.writeOptionalLists(selection);
      await _refreshDock();
      if (mounted) unawaited(_refreshNotifications());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update optional lists.')),
        );
      }
    }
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

  void _showAppSettings() => _sectionNavigator.currentState!.push<void>(
    MaterialPageRoute(
      builder: (_) => AppSettingsPage(
        household: _household,
        openSync: _showSyncSettings,
        openWorkspace: _showWorkspaceSettings,
        openNotifications: _notificationSettings,
        editDock: _editDock,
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
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: item.area != Area.admin
          ? InkWell(
              onTap: open,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Positioned.fill(child: OccasionArtwork(art: art)),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                art.color,
                                art.color.withValues(alpha: .86),
                                art.color.withValues(alpha: 0),
                              ],
                              stops: const [0, .39, .96],
                            ),
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 138),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
                          child: FractionallySizedBox(
                            widthFactor: .69,
                            alignment: Alignment.centerLeft,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  art.icon,
                                  color: const Color(0xffffdee4),
                                  size: 22,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.title,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    height: 1.12,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  timing,
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 11, 14, 11),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                giftCount == null
                                    ? remaining ?? 'Open ${item.title} plan'
                                    : '$giftCount purchased',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (giftCount != null && remaining != null) ...[
                                const SizedBox(height: 3),
                                Text(
                                  remaining,
                                  style: const TextStyle(color: pine),
                                ),
                              ],
                              if (hasProgress) ...[
                                const SizedBox(height: 8),
                                LinearProgressIndicator(
                                  value: progress.completedFraction,
                                  semanticsLabel:
                                      'Plan progress, ${progress.total - progress.left} of ${progress.total} done',
                                  borderRadius: BorderRadius.circular(8),
                                  minHeight: 7,
                                  backgroundColor: const Color(0xffeadbdc),
                                  color: const Color(0xff568459),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : ListTile(
              leading: LifeAdminArtwork(title: item.title, size: 44),
              title: Text(
                item.title,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(timing),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: open,
            ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_syncing,
    child: Scaffold(
      extendBody: true,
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
              return ListView.builder(
                padding: padding,
                itemCount: upcoming.length + 1,
                itemBuilder: (context, index) =>
                    index == 0 ? header : _upcomingCard(upcoming[index - 1]),
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _homeHeader() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        _household
            ? 'Our Household'
            : switch (DateTime.now().hour) {
                < 12 => 'Good morning!',
                < 18 => 'Good afternoon!',
                _ => 'Good evening!',
              },
        style: pageHeading,
      ),
      const SizedBox(height: 7),
      Text(widget.householdRepository ?? 'Here’s what’s coming up.'),
      const SizedBox(height: 18),
    ],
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
  Widget build(BuildContext context) => SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(10, 5, 10, 8),
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Material(
          color: porcelain,
          elevation: 6,
          shadowColor: const Color(0x4883546e),
          shape: const StadiumBorder(side: BorderSide(color: rule)),
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                for (final destination in layout)
                  if (destination == DockDestination.add)
                    Expanded(
                      child: Center(
                        child: IconButton.filled(
                          tooltip: destination.label,
                          onPressed: enabled
                              ? () => onSelect(destination)
                              : null,
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xff7043ad),
                            foregroundColor: Colors.white,
                            fixedSize: const Size.square(46),
                          ),
                          icon: Icon(destination.icon, size: 30),
                        ),
                      ),
                    )
                  else
                    _destination(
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
    String label,
    IconData icon,
    bool selected,
    VoidCallback tap,
  ) {
    final color = selected ? const Color(0xff6a389d) : const Color(0xff5d5264);
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: enabled ? tap : null,
          customBorder: const StadiumBorder(),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xfff0e2fa)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  child: Icon(icon, color: color, size: 21),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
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
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: blushWash),
    child: Stack(
      children: [
        Positioned(
          top: -44,
          left: 0,
          right: 0,
          height: 238,
          child: IgnorePointer(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) => const RadialGradient(
                    center: Alignment(0.25, 0.1),
                    radius: 0.64,
                    colors: [
                      Color(0xe8ffffff),
                      Color(0xd8ffffff),
                      Colors.transparent,
                    ],
                    stops: [0, 0.44, 1],
                  ).createShader(bounds),
                  child: Image.asset(
                    'assets/art/home-sky.png',
                    height: double.infinity,
                    width: double.infinity,
                    fit: BoxFit.fill,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

class _AreaIcon extends StatelessWidget {
  const _AreaIcon({required this.area});
  final Area area;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: area.tint,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Icon(area.icon, size: 23, color: ink),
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
