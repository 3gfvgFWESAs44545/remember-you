import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> openHouseholdGitHub(BuildContext context, Uri address) async {
  try {
    if (await launchUrl(address, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Show the address if an external browser is unavailable.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Open ${address.toString()} in your browser.')),
    );
  }
}

/// GitHub's token form with the name, a year's expiry and read and write
/// access to repository contents already filled in. The person still picks
/// their household repository under Repository access.
final householdTokenLink =
    Uri.https('github.com', '/settings/personal-access-tokens/new', {
      'name': 'Remember You household',
      'description': 'Lets Remember You sync your household repository.',
      'expires_in': '366',
      'contents': 'write',
    });

/// GitHub's new repository form, set to private.
final newHouseholdRepositoryLink = Uri.https('github.com', '/new', {
  'name': 'remember-you-household',
  'description': 'Remember You household data',
  'visibility': 'private',
});

/// How to make a token for just the household repository.
class HouseholdTokenHelp extends StatelessWidget {
  const HouseholdTokenHelp({super.key});

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    leading: const Icon(Icons.key_outlined),
    title: const Text('How do I get a token?'),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        '1. Tap the button below. The name, expiry and Contents: Read and '
        'write are filled in for you.\n'
        '2. Under Repository access, choose Only select repositories and '
        'pick your household repository.\n'
        '3. Tap Generate token, copy it and paste it here. It starts with '
        'github_pat_.',
      ),
      TextButton.icon(
        onPressed: () => openHouseholdGitHub(context, householdTokenLink),
        icon: const Icon(Icons.open_in_new_rounded),
        label: const Text('Open GitHub’s token form'),
      ),
    ],
  );
}

class HouseholdSetupGuide extends StatelessWidget {
  const HouseholdSetupGuide({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Card(
        child: Column(
          children: [
            ListTile(
              leading: Icon(Icons.sync_rounded),
              title: Text('Plan together on separate phones'),
              subtitle: Text(
                'Sync keeps shopping, people, occasions and shared gifts '
                'up to date. You can keep planning offline and sync later.',
              ),
            ),
            ListTile(
              leading: Icon(Icons.lock_outline),
              title: Text('Your household controls access'),
              subtitle: Text(
                'Shared data and its change history live in a private GitHub '
                'repository. People with access can read that data on GitHub. '
                'Gifts marked Private surprise stay on your device.',
              ),
            ),
          ],
        ),
      ),
      SizedBox(height: 12),
      Text(
        'Joining? Scan or paste the household code you were sent. '
        'Starting one? Tap Start a new household and the app takes you '
        'through it one step at a time.',
      ),
    ],
  );
}
