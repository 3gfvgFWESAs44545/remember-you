import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/design.dart';

class HouseholdInvitePage extends StatelessWidget {
  const HouseholdInvitePage({super.key, required this.repository});

  final String repository;

  Future<void> _openGitHub(BuildContext context) async {
    final settings = Uri(
      scheme: 'https',
      host: 'github.com',
      pathSegments: [...repository.split('/'), 'settings'],
    );
    var opened = false;
    try {
      opened = await launchUrl(settings, mode: LaunchMode.externalApplication);
    } catch (_) {
      // The repository address is still available for manual navigation.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open GitHub settings.')),
      );
    }
  }

  Future<void> _copyAddress(BuildContext context) async {
    var message = 'Household address copied.';
    try {
      await Clipboard.setData(ClipboardData(text: repository));
    } catch (_) {
      message = 'Copy is unavailable. You can select the address above.';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Household invites')),
    body: LandscapeBackdrop(
      child: SizedBox.expand(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 28),
              children: [
                const CircleAvatar(
                  radius: 37,
                  backgroundColor: Color(0xfff0e0f6),
                  foregroundColor: plum,
                  child: Icon(Icons.person_add_alt_1_outlined, size: 38),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Invite a household member',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.8,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Give a family member or partner access to your shared plans and lists.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(17),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Send a GitHub invitation',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'In the private data repository’s settings, choose Collaborators and add their GitHub username.',
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilledButton.icon(
                            onPressed: () => _openGitHub(context),
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 16,
                            ),
                            label: const Text('Open GitHub settings'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(17),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Share the household address',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'After accepting the invitation, they can choose With my household in Remember You and enter this address.',
                        ),
                        const SizedBox(height: 12),
                        SelectableText(
                          repository,
                          style: const TextStyle(
                            color: plum,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: () => _copyAddress(context),
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Copy household address'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const ListTile(
                  contentPadding: EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(Icons.lock_outline_rounded, color: plum),
                  title: Text(
                    'Each person uses their own GitHub access token to sync.',
                    style: TextStyle(color: plum, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
