import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/design.dart';
import 'household_invite_page.dart';
import 'household_members_page.dart';

typedef HouseholdSyncStatus = ({
  DateTime? lastSynced,
  bool automatic,
  bool syncing,
  bool failed,
});

class HouseholdSettingsPage extends StatelessWidget {
  const HouseholdSettingsPage({
    super.key,
    required this.repository,
    required this.status,
    required this.onSync,
    required this.onStopAutomaticSync,
  });

  final String repository;
  final ValueListenable<HouseholdSyncStatus> status;
  final VoidCallback onSync;
  final VoidCallback onStopAutomaticSync;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Household settings')),
    body: LandscapeBackdrop(
      child: SizedBox.expand(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ValueListenableBuilder(
              valueListenable: status,
              builder: (context, sync, _) {
                final lastSynced = sync.lastSynced;
                final localizations = MaterialLocalizations.of(context);
                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    20,
                    20,
                    36 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    const HouseholdIllustration(height: 96),
                    const SizedBox(height: 10),
                    const Text(
                      'Our Household',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 31,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      repository,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: plum),
                    ),
                    const SizedBox(height: 27),
                    Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          ListTile(
                            leading: const _HouseholdIcon(
                              Icons.groups_outlined,
                            ),
                            title: const Text('Members'),
                            subtitle: const Text('See who has access'),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => HouseholdMembersPage(
                                  repository: repository,
                                ),
                              ),
                            ),
                          ),
                          const Divider(height: 1, indent: 68, endIndent: 14),
                          ListTile(
                            leading: const _HouseholdIcon(
                              Icons.person_add_alt_1_outlined,
                            ),
                            title: const Text('Invite a household member'),
                            subtitle: const Text('Manage access in GitHub'),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) =>
                                    HouseholdInvitePage(repository: repository),
                              ),
                            ),
                          ),
                          const Divider(height: 1, indent: 68, endIndent: 14),
                          ListTile(
                            leading: const _HouseholdIcon(Icons.lock_outline),
                            title: const Text('Household space'),
                            subtitle: Text(
                              lastSynced == null
                                  ? 'GitHub · Privacy checked on sync'
                                  : 'GitHub · Private at last sync',
                            ),
                          ),
                          const Divider(height: 1, indent: 68, endIndent: 14),
                          ListTile(
                            leading: const _HouseholdIcon(Icons.sync_rounded),
                            title: Text(sync.syncing ? 'Syncing…' : 'Sync now'),
                            subtitle: Text(
                              sync.failed
                                  ? 'Last sync failed. Your offline records are available.'
                                  : lastSynced == null
                                  ? 'No successful sync this session'
                                  : 'Last synced ${localizations.formatShortDate(lastSynced)} at ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(lastSynced))}',
                            ),
                            trailing: sync.syncing
                                ? const SizedBox.square(
                                    dimension: 19,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.chevron_right_rounded),
                            onTap: sync.syncing ? null : onSync,
                          ),
                          const Divider(height: 1, indent: 68, endIndent: 14),
                          ListTile(
                            leading: const _HouseholdIcon(
                              Icons.autorenew_rounded,
                            ),
                            title: const Text('Automatic sync'),
                            subtitle: Text(
                              sync.automatic
                                  ? 'On while this household is open'
                                  : 'Off · Set up from Sync now',
                            ),
                            trailing: sync.automatic
                                ? TextButton(
                                    onPressed: onStopAutomaticSync,
                                    child: const Text('Turn off'),
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const ListTile(
                      leading: Icon(Icons.lock_outline_rounded, color: plum),
                      title: Text('Private surprises stay on this device.'),
                      titleTextStyle: TextStyle(color: plum, fontSize: 14),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: sync.syncing
                            ? null
                            : () => Navigator.pop(context, true),
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Leave household'),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class _HouseholdIcon extends StatelessWidget {
  const _HouseholdIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 19,
    backgroundColor: const Color(0xfff1e4f5),
    foregroundColor: plum,
    child: Icon(icon, size: 20),
  );
}
