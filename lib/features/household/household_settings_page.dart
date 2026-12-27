import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../data/app_database.dart';
import 'household_invite_page.dart';
import 'household_members_page.dart';
import 'household_versions.dart';

typedef HouseholdSyncStatus = ({
  DateTime? lastSynced,
  bool automatic,
  bool syncing,
  bool failed,

  /// The GitHub token is saved on this phone, so sync doesn't ask for it.
  bool tokenSaved,

  /// Why the last sync failed, in words for the person.
  String? problem,
});

class HouseholdSettingsPage extends StatelessWidget {
  const HouseholdSettingsPage({
    super.key,
    required this.repository,
    required this.status,
    required this.onSync,
    required this.onStopAutomaticSync,
    this.onForgetToken,
    this.onPersonalLists,
    this.household,
  });

  final String repository;
  final ValueListenable<HouseholdSyncStatus> status;
  final VoidCallback onSync;
  final VoidCallback onStopAutomaticSync;
  final VoidCallback? onForgetToken;

  /// Opens the personal lists still on this phone, when there are any.
  final VoidCallback? onPersonalLists;

  /// The open household, for its members' versions.
  final AppDatabase? household;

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
                    SectionBanner(title: 'Our Household', subtitle: repository),
                    const SettingsLabel('People'),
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
                            subtitle: const Text(
                              'Show a QR code or send a household code',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) =>
                                    HouseholdInvitePage(repository: repository),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (household case final household?) ...[
                      const SettingsLabel('Who’s up to date'),
                      HouseholdVersions(household: household),
                    ],
                    const SettingsLabel('Sync'),
                    Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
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
                              [
                                if (sync.failed)
                                  'Last sync failed. Your offline records are available.',
                                if (lastSynced != null)
                                  'Last synced ${localizations.formatShortDate(lastSynced)} at ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(lastSynced))}'
                                else if (!sync.failed)
                                  'No successful sync recorded',
                              ].join('\n'),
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
                          if (sync.tokenSaved) ...[
                            const Divider(height: 1, indent: 68, endIndent: 14),
                            ListTile(
                              leading: const _HouseholdIcon(Icons.key_rounded),
                              title: const Text('GitHub token saved'),
                              subtitle: const Text(
                                'Kept encrypted on this phone, so sync '
                                'doesn’t ask for it',
                              ),
                              trailing: TextButton(
                                onPressed: onForgetToken,
                                child: const Text('Forget'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (onPersonalLists case final open?) ...[
                      const SizedBox(height: 12),
                      Card(
                        margin: EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          key: const ValueKey('household-personal-lists'),
                          leading: const _HouseholdIcon(
                            Icons.inventory_2_outlined,
                          ),
                          title: const Text('Your personal lists'),
                          subtitle: const Text(
                            'Still on this phone from before the household',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: open,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    ListTile(
                      leading: Icon(Icons.lock_outline_rounded, color: accent),
                      title: Text(
                        'Private surprises stay on this device.',
                        style: TextStyle(color: accent, fontSize: 14),
                      ),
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
    backgroundColor: washFor(const Color(0xfff1e4f5)),
    foregroundColor: accent,
    child: Icon(icon, size: 20),
  );
}
