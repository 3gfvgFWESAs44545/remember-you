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

class HouseholdTokenHelp extends StatelessWidget {
  const HouseholdTokenHelp({super.key});

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    leading: const Icon(Icons.key_outlined),
    title: const Text('How do I get an access token?'),
    children: [
      const Text(
        'On GitHub, sign in to your own account. Give the token a name, '
        'choose an expiry, select the repo checkbox, and generate it. '
        'Copy the token and paste it here.',
      ),
      const SizedBox(height: 8),
      const Text(
        'A classic token with repo access can reach other repositories '
        'your account can access. Keep it to yourself and revoke it on GitHub '
        'when you no longer use it.',
      ),
      TextButton.icon(
        onPressed: () => openHouseholdGitHub(
          context,
          Uri.https('github.com', '/settings/tokens/new'),
        ),
        icon: const Icon(Icons.open_in_new_rounded),
        label: const Text('Open GitHub token settings'),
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
        'Starting a household? Create a private repository here, '
        'then invite your partner from Household settings. '
        'Joining one? Accept the GitHub invite first, then paste the '
        'invitation link or household address here.',
      ),
    ],
  );
}
