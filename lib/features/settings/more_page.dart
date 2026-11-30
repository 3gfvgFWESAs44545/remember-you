import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../data/extra_tools.dart';
import '../../data/shopping_database.dart';

class MorePage extends StatefulWidget {
  const MorePage({
    super.key,
    required this.database,
    required this.openPeople,
    required this.openGifts,
    required this.openLifeAdmin,
    required this.openList,
    required this.editOptionalLists,
    required this.openSettings,
  });

  final ShoppingDatabase database;
  final VoidCallback openPeople;
  final VoidCallback openGifts;
  final VoidCallback openLifeAdmin;
  final ValueChanged<OptionalList> openList;
  final Future<void> Function(Set<OptionalList> enabled) editOptionalLists;
  final VoidCallback openSettings;

  @override
  State<MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<MorePage> {
  late var _optionalLists = widget.database.readOptionalLists();

  Future<void> _editLists(Set<OptionalList> enabled) async {
    await widget.editOptionalLists(enabled);
    if (mounted) {
      setState(() {
        _optionalLists = widget.database.readOptionalLists();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LandscapeBackdrop(
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 105),
              children: [
                Row(
                  children: [
                    const Expanded(child: Text('More', style: pageHeading)),
                    OutlinedButton.icon(
                      onPressed: widget.openSettings,
                      icon: const Icon(Icons.settings_outlined),
                      label: const Text('Settings'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _sectionLabel('Planning'),
                _MenuGroup(
                  children: [
                    _MenuDestination(
                      icon: Icons.people_outline,
                      title: 'People',
                      subtitle: 'Birthdays, interests and notes',
                      onTap: widget.openPeople,
                    ),
                    _MenuDestination(
                      icon: Icons.card_giftcard_outlined,
                      title: 'Gifts',
                      subtitle: 'Ideas, purchases and surprises',
                      onTap: widget.openGifts,
                    ),
                    _MenuDestination(
                      icon: Icons.event_repeat_outlined,
                      title: 'Life Admin',
                      subtitle: 'Renewals and due dates',
                      onTap: widget.openLifeAdmin,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                _sectionLabel('Lists'),
                FutureBuilder(
                  future: _optionalLists,
                  builder: (context, snapshot) {
                    final enabled = snapshot.data ?? const <OptionalList>{};
                    return _MenuGroup(
                      children: [
                        for (final list in enabled)
                          _MenuDestination(
                            icon: switch (list) {
                              OptionalList.recommendations =>
                                Icons.movie_outlined,
                              OptionalList.tasks => Icons.checklist_rounded,
                              OptionalList.catchUp => Icons.groups_outlined,
                              OptionalList.wishes => Icons.redeem_outlined,
                            },
                            title: list.label,
                            subtitle: list.description,
                            onTap: () => widget.openList(list),
                          ),
                        _MenuDestination(
                          icon: Icons.playlist_add_outlined,
                          title: 'Optional lists',
                          subtitle: 'Choose which lists appear here',
                          onTap: snapshot.hasData
                              ? () => _editLists(enabled)
                              : null,
                        ),
                        if (snapshot.hasError)
                          TextButton(
                            onPressed: () => setState(() {
                              _optionalLists = widget.database
                                  .readOptionalLists();
                            }),
                            child: const Text('Retry loading lists'),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class AppSettingsPage extends StatelessWidget {
  const AppSettingsPage({
    super.key,
    required this.household,
    required this.openSync,
    required this.openWorkspace,
    required this.openNotifications,
    required this.editDock,
    this.openDebug,
  });

  final bool household;
  final VoidCallback openSync;
  final VoidCallback openWorkspace;
  final VoidCallback openNotifications;
  final VoidCallback editDock;
  final VoidCallback? openDebug;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: LandscapeBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 105),
            children: [
              _sectionLabel('Workspace'),
              _MenuGroup(
                children: [
                  _MenuDestination(
                    icon: Icons.sync_rounded,
                    title: 'Sync & backup',
                    subtitle: household
                        ? 'GitHub status and manual sync'
                        : 'Backup status, schedules and restore',
                    onTap: openSync,
                  ),
                  _MenuDestination(
                    icon: household
                        ? Icons.groups_outlined
                        : Icons.person_outline,
                    title: household ? 'Household settings' : 'Personal mode',
                    subtitle: household
                        ? 'Members, invitations and access'
                        : 'Open or set up a shared household',
                    onTap: openWorkspace,
                  ),
                ],
              ),
              const SizedBox(height: 22),
              _sectionLabel('Preferences'),
              _MenuGroup(
                children: [
                  _MenuDestination(
                    icon: Icons.notifications_outlined,
                    title: 'Notifications',
                    subtitle: 'Reminder schedules',
                    onTap: openNotifications,
                  ),
                  _MenuDestination(
                    icon: Icons.space_dashboard_outlined,
                    title: 'Bottom navigation',
                    subtitle: 'Choose and rearrange your tabs',
                    onTap: editDock,
                  ),
                ],
              ),
              if (openDebug != null) ...[
                const SizedBox(height: 22),
                _sectionLabel('Developer tools'),
                _MenuGroup(
                  children: [
                    _MenuDestination(
                      icon: Icons.bug_report_outlined,
                      title: 'Debug',
                      subtitle: 'Sample data and notification tests',
                      onTap: openDebug,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _sectionLabel(String label) => Padding(
  padding: const EdgeInsets.only(left: 3, bottom: 8),
  child: Text(
    label,
    style: pageHeading.copyWith(fontSize: 20, letterSpacing: -.4),
  ),
);

class _MenuGroup extends StatelessWidget {
  const _MenuGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index != 0) const Divider(height: 1, indent: 66, endIndent: 14),
          child,
        ],
      ],
    ),
  );
}

class _MenuDestination extends StatelessWidget {
  const _MenuDestination({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: CircleAvatar(
      radius: 19,
      backgroundColor: softSage,
      foregroundColor: pine,
      child: Icon(icon, size: 20),
    ),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}
