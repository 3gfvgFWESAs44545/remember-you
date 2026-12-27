import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../data/extra_tools.dart';
import '../../data/occasion_calendar.dart';
import '../../data/app_database.dart';
import '../../log_error.dart';

IconData appListIcon(AppList list) => switch (list) {
  AppList.shopping => Icons.shopping_basket_outlined,
  AppList.tasks => Icons.checklist_rounded,
  AppList.lifeAdmin => Icons.verified_user_outlined,
  AppList.wishes => Icons.redeem_outlined,
  AppList.recommendations => Icons.star_outline_rounded,
};

AreaColour appListColour(AppList list) => switch (list) {
  AppList.shopping => AreaColour.lists,
  AppList.tasks => AreaColour.ink,
  AppList.lifeAdmin => AreaColour.admin,
  AppList.wishes => AreaColour.birthdays,
  AppList.recommendations => AreaColour.admin,
};

/// The Lists area: every list as a card, with one gear for which lists show.
class ListsPage extends StatefulWidget {
  const ListsPage({
    super.key,
    required this.database,
    required this.openList,
    required this.openListSettings,
    this.offTheBar = const [],
  });

  final AppDatabase database;
  final ValueChanged<AppList> openList;
  final ValueChanged<AppList> openListSettings;

  /// Parts of the notebook that aren't pinned to the bottom bar, so they can
  /// still be reached from here.
  final List<
    ({String label, IconData icon, AreaColour colour, VoidCallback open})
  >
  offTheBar;

  @override
  State<ListsPage> createState() => _ListsPageState();
}

class _ListsPageState extends State<ListsPage> {
  late var _lists = _load();

  Future<(Set<AppList>, Map<AppList, String>)> _load() async {
    final db = widget.database;
    final enabled = await db.readEnabledLists();
    final today = dateValue(DateTime.now());
    final soon = dateValue(DateTime.now().add(const Duration(days: 30)));
    final lines = <AppList, String>{};
    String plural(int count, String one, String many) =>
        '$count ${count == 1 ? one : many}';
    for (final list in enabled) {
      lines[list] = await switch (list) {
        AppList.shopping => () async {
          final count = (await db.loadItems())
              .where((item) => !item.checked)
              .length;
          return count == 0 ? 'Nothing to get' : '$count to get';
        }(),
        AppList.tasks => () async {
          final open = (await db.loadRecords(
            RecordKind.tasks,
          )).where((task) => task.fields['complete'] != 'yes');
          final due = open
              .where(
                (task) =>
                    (task.fields['date'] ?? '').isNotEmpty &&
                    task.fields['date']!.compareTo(today) <= 0,
              )
              .length;
          return due > 0
              ? '$due due today'
              : plural(open.length, 'task', 'tasks');
        }(),
        AppList.lifeAdmin => () async {
          final upcoming = (await db.loadRecords(RecordKind.renewals))
              .where(
                (renewal) =>
                    (renewal.fields['date'] ?? '').compareTo(soon) <= 0 &&
                    renewal.fields['complete'] != 'yes',
              )
              .length;
          return upcoming == 0
              ? 'Nothing due this month'
              : '$upcoming due this month';
        }(),
        AppList.wishes => () async {
          final count = (await db.loadRecords(RecordKind.wishes)).length;
          return plural(count, 'wish', 'wishes');
        }(),
        AppList.recommendations => () async {
          final count = (await db.loadRecords(
            RecordKind.recommendations,
          )).where((item) => item.fields['finished'] != 'yes').length;
          return '$count to try';
        }(),
      };
    }
    return (enabled, lines);
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ListsSettingsPage(
          database: widget.database,
          openListSettings: widget.openListSettings,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _lists = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: FutureBuilder(
            future: _lists,
            builder: (context, snapshot) {
              final enabled = snapshot.data?.$1;
              final lines = snapshot.data?.$2 ?? const {};
              return ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 105),
                children: [
                  PageHeader(
                    title: 'More',
                    subtitle: enabled == null
                        ? ''
                        : '${enabled.length} ${enabled.length == 1 ? 'list' : 'lists'} in this notebook',
                    actions: [
                      CircleIconButton(
                        icon: Icons.settings_outlined,
                        tooltip:
                            'Lists settings: switch lists on or off and reorder them',
                        onPressed: _openSettings,
                      ),
                    ],
                  ),
                  const SettingsLabel('Lists'),
                  if (snapshot.hasError)
                    OutlinedButton(
                      onPressed: () => setState(() {
                        _lists = _load();
                      }),
                      child: const Text('Could not load your lists. Retry'),
                    )
                  else if (enabled == null)
                    const LinearProgressIndicator()
                  else
                    GridView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        mainAxisExtent: MediaQuery.textScalerOf(
                          context,
                        ).scale(118),
                      ),
                      children: [
                        for (final list in AppList.values)
                          if (enabled.contains(list))
                            _ListCard(
                              list: list,
                              line: lines[list] ?? list.description,
                              onTap: () async {
                                widget.openList(list);
                              },
                            ),
                      ],
                    ),
                  if (widget.offTheBar.isNotEmpty) ...[
                    const SettingsLabel('Everything else'),
                    SettingsGroup(
                      children: [
                        for (final area in widget.offTheBar)
                          ListTile(
                            leading: AreaTile(
                              icon: area.icon,
                              colour: area.colour,
                              size: 36,
                            ),
                            title: Text(area.label),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: area.open,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    decoration: BoxDecoration(
                      border: Border.all(color: palette.outline, width: 1.5),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Every list has its own settings. Tap the gear inside a list to change it.',
                            style: TextStyle(fontSize: 13.5, color: muted),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.tonal(
                          onPressed: _openSettings,
                          child: const Text('Choose lists'),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _ListCard extends StatelessWidget {
  const _ListCard({
    required this.list,
    required this.line,
    required this.onTap,
  });

  final AppList list;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            AreaTile(
              icon: appListIcon(list),
              colour: appListColour(list),
              size: 42,
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Long names such as Recommendations shrink rather than
                // breaking mid-word.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    list.label,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: muted),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Which lists show in the notebook, and a way into each list's settings.
class ListsSettingsPage extends StatefulWidget {
  const ListsSettingsPage({
    super.key,
    required this.database,
    required this.openListSettings,
  });

  final AppDatabase database;
  final ValueChanged<AppList> openListSettings;

  @override
  State<ListsSettingsPage> createState() => _ListsSettingsPageState();
}

class _ListsSettingsPageState extends State<ListsSettingsPage> {
  late var _enabled = widget.database.readEnabledLists();
  bool _saving = false;

  Future<void> _toggle(AppList list, bool enabled) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.database.setListEnabled(list, enabled);
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not change your lists.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _enabled = widget.database.readEnabledLists();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Lists settings',
    children: [
      FutureBuilder(
        future: _enabled,
        builder: (context, snapshot) {
          final enabled = snapshot.data;
          if (enabled == null) return const LinearProgressIndicator();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsLabel('Lists in your notebook'),
              Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Text(
                  'Turning a list off hides it and keeps everything in it.',
                  style: TextStyle(fontSize: 13, color: muted),
                ),
              ),
              SettingsGroup(
                children: [
                  for (final list in AppList.values)
                    ListTile(
                      leading: AreaTile(
                        icon: appListIcon(list),
                        colour: appListColour(list),
                        size: 36,
                      ),
                      title: Text(list.label),
                      subtitle: Text(list.description),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Recommendations has no settings of its own.
                          if (list != AppList.recommendations)
                            IconButton(
                              tooltip: '${list.label} settings',
                              icon: const Icon(Icons.settings_outlined),
                              onPressed: enabled.contains(list)
                                  ? () => widget.openListSettings(list)
                                  : null,
                            ),
                          Switch(
                            value: enabled.contains(list),
                            onChanged: _saving
                                ? null
                                : (on) => _toggle(list, on),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    ],
  );
}

class AppSettingsPage extends StatelessWidget {
  const AppSettingsPage({
    super.key,
    required this.household,
    this.openBackup,
    required this.openWorkspace,
    required this.openNotifications,
    required this.editDock,
    this.openOccasionSettings,
    this.openBirthdaySettings,
    this.openListsSettings,
    this.openLook,
    this.openUpdates,
    this.openHelp,
    this.openInvolved,
    this.openAbout,
    this.openDebug,
  });

  final bool household;

  /// Only set in personal mode. A household syncs from its own settings.
  final VoidCallback? openBackup;
  final VoidCallback openWorkspace;
  final VoidCallback openNotifications;
  final VoidCallback editDock;
  final VoidCallback? openOccasionSettings;
  final VoidCallback? openBirthdaySettings;
  final VoidCallback? openListsSettings;
  final VoidCallback? openLook;

  /// Only set where the app can install its own updates.
  final VoidCallback? openUpdates;
  final VoidCallback? openHelp;
  final VoidCallback? openInvolved;
  final VoidCallback? openAbout;

  /// Only set in builds made with debug tools, never in a release.
  final VoidCallback? openDebug;

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Settings',
    children: [
      if (openOccasionSettings != null ||
          openBirthdaySettings != null ||
          openListsSettings != null) ...[
        const SettingsLabel('Each part of the notebook'),
        SettingsGroup(
          children: [
            if (openOccasionSettings case final open?)
              _SettingsRow(
                icon: Icons.celebration_outlined,
                colour: AreaColour.occasions,
                title: 'Occasions',
                subtitle: 'Reminders',
                onTap: open,
              ),
            if (openBirthdaySettings case final open?)
              _SettingsRow(
                icon: Icons.people_outline_rounded,
                colour: AreaColour.birthdays,
                title: 'People',
                subtitle: 'Birthdays, gift tasks',
                onTap: open,
              ),
            if (openListsSettings case final open?)
              _SettingsRow(
                icon: Icons.checklist_rounded,
                colour: AreaColour.lists,
                title: 'Lists',
                subtitle: 'Which lists you use, and each list’s settings',
                onTap: open,
              ),
          ],
        ),
      ],
      const SettingsLabel('Household'),
      SettingsGroup(
        children: [
          _SettingsRow(
            icon: household ? Icons.home_outlined : Icons.person_outline,
            colour: AreaColour.ink,
            title: household ? 'Household' : 'Personal mode',
            subtitle: household
                ? 'Members, versions, sync and access'
                : 'Open or set up a shared household',
            onTap: openWorkspace,
          ),
        ],
      ),
      const SettingsLabel('App'),
      SettingsGroup(
        children: [
          _SettingsRow(
            icon: Icons.notifications_outlined,
            colour: AreaColour.ink,
            title: 'Notifications',
            subtitle: 'On or off, and reminder times',
            onTap: openNotifications,
          ),
          _SettingsRow(
            icon: Icons.space_dashboard_outlined,
            colour: AreaColour.ink,
            title: 'Bottom bar',
            subtitle: 'Choose and rearrange your tabs',
            onTap: editDock,
          ),
          if (openLook case final open?)
            _SettingsRow(
              icon: Icons.palette_outlined,
              colour: AreaColour.ink,
              title: 'Look',
              subtitle: 'Theme, icon, dates',
              onTap: open,
            ),
          if (openBackup case final open?)
            _SettingsRow(
              icon: Icons.cloud_outlined,
              colour: AreaColour.ink,
              title: 'Backup',
              subtitle: 'Back up, schedule and restore',
              onTap: open,
            ),
          if (openUpdates case final open?)
            _SettingsRow(
              icon: Icons.system_update_rounded,
              colour: AreaColour.ink,
              title: 'Updates',
              subtitle: 'New versions, and dev builds if you like',
              onTap: open,
            ),
        ],
      ),
      if (openHelp != null || openInvolved != null) ...[
        const SettingsLabel('Help & get involved'),
        SettingsGroup(
          children: [
            if (openHelp case final open?)
              _SettingsRow(
                icon: Icons.help_outline_rounded,
                colour: AreaColour.lists,
                title: 'Help & feedback',
                subtitle: 'User guide, questions, bugs and ideas',
                onTap: open,
              ),
            if (openInvolved case final open?)
              _SettingsRow(
                icon: Icons.forum_outlined,
                colour: AreaColour.birthdays,
                title: 'Get involved',
                subtitle: 'Join the conversation, see what’s next',
                onTap: open,
              ),
          ],
        ),
      ],
      if (openAbout != null || openDebug != null) ...[
        const SizedBox(height: 22),
        SettingsGroup(
          children: [
            if (openAbout case final open?)
              _SettingsRow(
                icon: Icons.info_outline_rounded,
                colour: AreaColour.ink,
                title: 'About',
                subtitle: 'Version and licences',
                onTap: open,
              ),
            if (openDebug case final open?)
              _SettingsRow(
                icon: Icons.bug_report_outlined,
                colour: AreaColour.admin,
                title: 'Debug tools',
                subtitle: 'Sample data and notification tests',
                onTap: open,
              ),
          ],
        ),
      ],
    ],
  );
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.colour,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final AreaColour colour;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: AreaTile(icon: icon, colour: colour, size: 36),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}
