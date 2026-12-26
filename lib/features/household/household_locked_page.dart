import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../app/project_links.dart';
import '../../data/record_fields.dart';
import 'household_settings_page.dart';

/// Stands in for the household while this phone and the shared data are on
/// different versions, so neither can upset the other. Either this phone has
/// to update, or the owner does.
class HouseholdLockedPage extends StatelessWidget {
  const HouseholdLockedPage({
    super.key,
    required this.householdVersion,
    required this.status,
    required this.onCheckAgain,
    required this.onLeave,
    required this.onClaimOwner,
    this.owner,
    this.onGetUpdate,
    this.openLink,
  });

  /// The data version of the household's shared data.
  final int householdVersion;

  /// The owner's name, once the household has it on record.
  final String? owner;
  final ValueListenable<HouseholdSyncStatus> status;
  final VoidCallback onCheckAgain;
  final VoidCallback onLeave;

  /// Moves the shared data up as its owner. For when the app can't tell who
  /// the owner is, such as after they rejoined under another name.
  final VoidCallback onClaimOwner;

  /// Opens the app's own updates. The Releases page opens when not given.
  final VoidCallback? onGetUpdate;

  /// Opens a web address. Uses the phone's browser when not given.
  final Future<bool> Function(Uri address)? openLink;

  bool get _phoneBehind => householdVersion > householdDataVersion;

  Future<void> _download(BuildContext context) async {
    var opened = false;
    try {
      opened = await (openLink ?? _openInBrowser)(downloadsLink);
    } catch (_) {
      // Show the address if a browser is unavailable.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Open $downloadsLink in your browser.')),
      );
    }
  }

  static Future<bool> _openInBrowser(Uri address) =>
      launchUrl(address, mode: LaunchMode.externalApplication);

  Future<void> _claim(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Did you start this household?'),
        content: const Text(
          'Only carry on if it’s yours. The household moves up to this '
          'phone’s version, and everyone else is locked out until they '
          'update too.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes, it’s mine'),
          ),
        ],
      ),
    );
    if (sure == true) onClaimOwner();
  }

  @override
  Widget build(BuildContext context) {
    final who = owner ?? 'the person who started your household';
    return Scaffold(
      body: LandscapeBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: CircleAvatar(
                        radius: 37,
                        backgroundColor: washFor(const Color(0xfff0e0f6)),
                        foregroundColor: accent,
                        child: Icon(
                          _phoneBehind
                              ? Icons.system_update_rounded
                              : Icons.hourglass_top_rounded,
                          size: 36,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      _phoneBehind
                          ? 'Time to update'
                          : 'Your household needs to update',
                      textAlign: TextAlign.center,
                      style: pageHeading.copyWith(fontSize: 28, color: ink),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _phoneBehind
                          ? 'Your household has moved to a newer version of '
                                'Remember You. Update the app on this phone '
                                'and you’ll be back in.'
                          : 'This phone has a newer version of Remember You '
                                'than your household. Ask $who to update '
                                'their app and open it, then tap Check again.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: ink, fontSize: 16, height: 1.5),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Your household is locked on this phone until then, so '
                      'nothing gets mixed up. Everything on it is safe.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, height: 1.45),
                    ),
                    const SizedBox(height: 24),
                    if (_phoneBehind) ...[
                      CoralButton(
                        key: const ValueKey('get-update'),
                        label: 'Get the update',
                        onPressed: onGetUpdate ?? () => _download(context),
                      ),
                      const SizedBox(height: 10),
                    ],
                    ValueListenableBuilder(
                      valueListenable: status,
                      builder: (context, sync, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            key: const ValueKey('check-again'),
                            onPressed: sync.syncing ? null : onCheckAgain,
                            icon: const Icon(Icons.refresh_rounded),
                            label: Text(
                              sync.syncing ? 'Checking…' : 'Check again',
                            ),
                          ),
                          if (!_phoneBehind)
                            TextButton(
                              key: const ValueKey('claim-owner'),
                              onPressed: sync.syncing
                                  ? null
                                  : () => _claim(context),
                              child: const Text('I started this household'),
                            ),
                          TextButton(
                            onPressed: sync.syncing ? null : onLeave,
                            child: const Text('Leave household'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'This phone: data version $householdDataVersion\n'
                      'Your household: data version $householdVersion',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 13, height: 1.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
