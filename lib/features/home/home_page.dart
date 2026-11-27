import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../app/extra_tools_choices.dart';
import '../../data/extra_tools.dart';
import '../../data/shopping_database.dart';
import '../backup/backup_page.dart';
import '../household/household_shopping_page.dart';
import '../household/household_settings_page.dart';
import '../planning/planning_page.dart';
import '../planning/occasion_plan_page.dart';
import '../planning/reminder_notifications.dart';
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
  );

  const Area(this.title, this.description, this.icon, this.tint);
  final String title;
  final String description;
  final IconData icon;
  final Color tint;
}

typedef _Upcoming = ({
  Area area,
  String title,
  DateTime due,
  int recordId,
  OccasionProgress? progress,
});

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.database,
    this.householdRepository,
    this.onSync,
    this.syncStatus,
    this.onStopAutomaticSync,
    this.onLeaveHousehold,
    this.onOpenHousehold,
  });

  final ShoppingDatabase database;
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
  late final _notifications = ReminderNotifications(widget.database);
  bool _changingNotifications = false;
  bool _syncing = false;
  bool _loadingMenu = false;
  bool _showAllUpcoming = false;
  bool get _household => widget.householdRepository != null;
  StreamSubscription<void>? _sharedChanges;

  @override
  void initState() {
    super.initState();
    if (_household) {
      _sharedChanges = widget.database.sharedUpdates.listen((_) {
        if (mounted)
          setState(() {
            _upcoming = _loadUpcoming();
          });
      });
    } else {
      _refreshNotifications();
    }
  }

  @override
  void dispose() {
    _sharedChanges?.cancel();
    super.dispose();
  }

  Future<void> _syncHousehold() async {
    if (_syncing || widget.onSync == null) return;
    setState(() => _syncing = true);
    try {
      await widget.onSync!();
    } finally {
      if (mounted) {
        setState(() {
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

  Future<void> _notificationSettings() async {
    setState(() => _changingNotifications = true);
    try {
      final enabled = await _notifications.enabled();
      if (!mounted) return;
      final change = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Phone reminders'),
          content: Text(
            enabled
                ? 'Phone reminders are on for birthdays, occasions and Life Admin.'
                : 'Get a phone notification around 9 am on the reminder day you choose.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, !enabled),
              child: Text(enabled ? 'Turn off' : 'Turn on'),
            ),
          ],
        ),
      );
      if (change == null || !mounted) return;
      final changed = await _notifications.setEnabled(change);
      if (!changed && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Allow notifications in Android settings to receive phone reminders.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update phone reminders. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _changingNotifications = false);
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
    final planningWindow = DateTime(today.year, today.month, today.day + 90);
    for (final person in records[2]) {
      final due = birthdayPlanDate(person, today);
      if (due == null) continue;
      if (!due.isAfter(planningWindow)) {
        final gifts = records[3].where(
          (gift) => plannedBirthdayGiftYear(gift, person.id) == due.year,
        );
        upcoming.add((
          area: Area.people,
          recordId: person.id,
          title: "${person.fields['title']}'s birthday",
          due: due,
          progress: occasionProgress(
            readBirthdayTasks(person, due.year),
            gifts: gifts.length,
            bought: gifts.where((gift) => !isGiftOutstanding(gift)).length,
          ),
        ));
      }
    }
    for (var index = 0; index < 2; index++) {
      for (final record in records[index]) {
        final fields = record.fields;
        final due = DateTime.tryParse(fields['date'] ?? '');
        final lead = int.tryParse((fields['lead'] ?? '').split(' ').first) ?? 0;
        final reminderDate = DateTime(
          today.year,
          today.month,
          today.day + lead,
        );
        final window = index == 0 && planningWindow.isAfter(reminderDate)
            ? planningWindow
            : reminderDate;
        if (due == null || due.isAfter(window) || fields['complete'] == 'yes') {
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

  Future<void> _open(BuildContext context, Area area, {int? recordId}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => area == Area.shopping
            ? ShoppingPage(
                database: widget.database,
                title: _household ? 'Household shopping' : 'Shopping List',
                onSync: _household ? _syncHousehold : null,
              )
            : PlanningPage(
                database: widget.database,
                kind: switch (area) {
                  Area.people => RecordKind.people,
                  Area.occasions => RecordKind.occasions,
                  Area.gifts => RecordKind.gifts,
                  Area.admin => RecordKind.renewals,
                  Area.shopping => throw StateError(
                    'Shopping opens its own page',
                  ),
                },
                title: area.title,
                icon: area.icon,
                tint: area.tint,
                openOccasionId: area == Area.occasions ? recordId : null,
                openRenewalId: area == Area.admin ? recordId : null,
                openBirthdayId: area == Area.people ? recordId : null,
                onRecordsChanged:
                    !_household &&
                        (area == Area.admin ||
                            area == Area.occasions ||
                            area == Area.people)
                    ? _refreshNotifications
                    : null,
              ),
      ),
    );
    if (mounted)
      setState(() {
        _upcoming = _loadUpcoming();
      });
  }

  Future<void> _showMenu({required bool lists}) async {
    if (_loadingMenu) return;
    _loadingMenu = true;
    final ExtraTools tools;
    try {
      tools = lists ? await widget.database.readExtraTools() : allExtraTools;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load Lists settings.')),
        );
      }
      return;
    } finally {
      _loadingMenu = false;
    }
    if (!mounted || _syncing) return;
    final area = await showModalBottomSheet<Area>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final area
                in lists
                    ? [
                        if (tools.shopping) Area.shopping,
                        if (tools.lifeAdmin) Area.admin,
                      ]
                    : [Area.gifts])
              ListTile(
                leading: _AreaIcon(area: area),
                title: Text(area.title),
                subtitle: Text(area.description),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(sheetContext, area),
              ),
            if (lists)
              ListTile(
                leading: const Icon(Icons.tune_rounded),
                title: const Text('Choose list tools'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _changeListTools(tools);
                },
              ),
            if (!lists)
              ListTile(
                leading: const Icon(Icons.settings_outlined),
                title: Text(
                  _household ? 'Household settings' : 'Personal mode',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showSettings();
                },
              ),
            if (!lists && !_household && backupAvailable)
              ListTile(
                leading: const Icon(Icons.cloud_upload_outlined),
                title: const Text('Backup and restore'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showBackups();
                },
              ),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
    if (area != null && mounted) await _open(context, area);
  }

  Future<void> _changeListTools(ExtraTools initial) async {
    var tools = initial;
    final selected = await showDialog<ExtraTools>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Show in Lists'),
          scrollable: true,
          contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
          content: ExtraToolsChoices(
            tools: tools,
            onChanged: (selected) => update(() => tools = selected),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, tools),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (selected == null || selected == initial || !mounted) return;
    try {
      await widget.database.writeExtraTools(selected);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save Lists settings.')),
        );
      }
    }
  }

  Future<void> _showBackups() async {
    final restored = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => BackupPage(database: widget.database)),
    );
    if (restored == true && mounted) {
      setState(() {
        _upcoming = _loadUpcoming();
      });
    }
  }

  Future<void> _showSettings() async {
    if (_household) {
      final leave = await Navigator.of(context).push<bool>(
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
    if (!ReminderNotifications.supported) {
      await _showModes(context, open: widget.onOpenHousehold);
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Personal mode'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showModes(context, open: widget.onOpenHousehold);
              },
            ),
            ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: const Text('Phone reminders'),
              onTap: _changingNotifications
                  ? null
                  : () {
                      Navigator.pop(sheetContext);
                      _notificationSettings();
                    },
            ),
          ],
        ),
      ),
    );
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
    final christmas =
        item.area == Area.occasions &&
        item.title.trim().toLowerCase() == 'christmas';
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
        : () => _open(context, item.area, recordId: item.recordId);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 2,
      shadowColor: const Color(0x40784058),
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      child: christmas
          ? InkWell(
              onTap: open,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Ink(
                    decoration: const BoxDecoration(
                      color: plum,
                      image: DecorationImage(
                        image: AssetImage(christmasArt),
                        fit: BoxFit.cover,
                        alignment: Alignment(0, .56),
                        colorFilter: ColorFilter.mode(
                          Color(0x55291135),
                          BlendMode.darken,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 22),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.park_outlined,
                            color: Color(0xffffd8a7),
                            size: 36,
                            shadows: [
                              Shadow(color: Color(0xccff872e), blurRadius: 12),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            timing,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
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
                                    ? remaining ?? 'Open Christmas plan'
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
                                ExcludeSemantics(
                                  child: LinearProgressIndicator(
                                    value: giftCount == null
                                        ? (progress.total - progress.left) /
                                              progress.total
                                        : progress.bought / progress.gifts,
                                    borderRadius: BorderRadius.circular(8),
                                    minHeight: 7,
                                    backgroundColor: const Color(0xffeadbdc),
                                    color: const Color(0xff568459),
                                  ),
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
              leading: _UpcomingIcon(
                area: item.area,
                anniversary:
                    item.area == Area.occasions &&
                    item.title.toLowerCase().endsWith('anniversary'),
              ),
              title: Text(
                item.title,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    giftCount == null
                        ? timing
                        : '$timing · $giftCount purchased',
                  ),
                  if (remaining != null)
                    Text(remaining, style: const TextStyle(color: pine)),
                ],
              ),
              trailing: hasProgress && progress.left == 0
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_rounded, color: pine, size: 20),
                        SizedBox(width: 4),
                        Icon(Icons.chevron_right_rounded),
                      ],
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: open,
            ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_syncing,
    child: Scaffold(
      bottomNavigationBar: NavigationBar(
        height: 68,
        backgroundColor: porcelain,
        indicatorColor: const Color(0xffffdee5),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_rounded, color: coral),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            label: 'People',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_outlined),
            label: 'Occasions',
          ),
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            label: 'Lists',
          ),
          NavigationDestination(
            icon: Icon(Icons.more_horiz_rounded),
            label: 'More',
          ),
        ],
        onDestinationSelected: _syncing
            ? null
            : (index) {
                switch (index) {
                  case 1:
                    _open(context, Area.people);
                  case 2:
                    _open(context, Area.occasions);
                  case 3:
                    _showMenu(lists: true);
                  case 4:
                    _showMenu(lists: false);
                }
              },
      ),
      body: _HomeBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 48),
                          const Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Padding(
                                      padding: EdgeInsets.only(right: 6),
                                      child: Icon(
                                        Icons.favorite_border_rounded,
                                        color: coral,
                                        size: 23,
                                      ),
                                    ),
                                  ),
                                  TextSpan(text: 'Remember You'),
                                ],
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 48,
                            child: IconButton.filledTonal(
                              tooltip: 'Settings',
                              onPressed: _syncing ? null : _showSettings,
                              style: IconButton.styleFrom(
                                backgroundColor: const Color(0xffffe4e7),
                              ),
                              icon: const Icon(Icons.settings_outlined),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _household
                            ? 'Our Household'
                            : switch (DateTime.now().hour) {
                                < 12 => 'Good morning!',
                                < 18 => 'Good afternoon!',
                                _ => 'Good evening!',
                              },
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.3,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        widget.householdRepository ??
                            'Here’s what’s coming up.',
                      ),
                      const SizedBox(height: 19),
                      FutureBuilder(
                        future: _upcoming,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return OutlinedButton(
                              onPressed: () =>
                                  setState(() => _upcoming = _loadUpcoming()),
                              child: const Text(
                                'Could not load upcoming items. Retry',
                              ),
                            );
                          }
                          final upcoming = snapshot.data;
                          if (upcoming == null)
                            return const LinearProgressIndicator();
                          if (upcoming.isEmpty) {
                            return Card(
                              child: ListTile(
                                leading: const Icon(
                                  Icons.event_available_outlined,
                                  color: coral,
                                ),
                                title: const Text('Nothing coming up yet'),
                                subtitle: const Text(
                                  'Open Occasions to add a date.',
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap: _syncing
                                    ? null
                                    : () => _open(context, Area.occasions),
                              ),
                            );
                          }
                          final featured = upcoming
                              .where(
                                (item) =>
                                    item.area == Area.occasions &&
                                    item.title.trim().toLowerCase() ==
                                        'christmas',
                              )
                              .firstOrNull;
                          final remaining = upcoming
                              .where((item) => item != featured)
                              .toList();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (featured != null) _upcomingCard(featured),
                              if (_household && remaining.isNotEmpty)
                                const Padding(
                                  padding: EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    'Coming up',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              for (final item
                                  in _showAllUpcoming
                                      ? remaining
                                      : remaining.take(4))
                                _upcomingCard(item),
                              if (remaining.length > 4)
                                TextButton(
                                  onPressed: () => setState(
                                    () => _showAllUpcoming = !_showAllUpcoming,
                                  ),
                                  child: Text(
                                    _showAllUpcoming
                                        ? 'Show fewer'
                                        : 'Show ${remaining.length - 4} more',
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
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

class _UpcomingIcon extends StatelessWidget {
  const _UpcomingIcon({required this.area, required this.anniversary});

  final Area area;
  final bool anniversary;

  @override
  Widget build(BuildContext context) {
    final (icon, tint, foreground) = switch (area) {
      Area.people => (Icons.cake_outlined, const Color(0xffffd9c6), coral),
      Area.occasions when anniversary => (
        Icons.favorite_border_rounded,
        const Color(0xffffd4df),
        coral,
      ),
      _ => (area.icon, area.tint, plum),
    };
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xcaffffff)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(tint, Colors.white, .65)!, tint],
        ),
      ),
      child: Icon(icon, size: 24, color: foreground),
    );
  }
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
