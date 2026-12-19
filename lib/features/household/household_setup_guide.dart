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

class HouseholdTokenHelp extends StatelessWidget {
  const HouseholdTokenHelp({super.key, this.creatingRepository = false});

  /// Creating a repository needs a token that can make repositories, which a
  /// token for one repository can't.
  final bool creatingRepository;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    leading: const Icon(Icons.key_outlined),
    title: const Text('How do I get an access token?'),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (creatingRepository) ...[
        const Text(
          'To create the repository from here, use a classic token: give it '
          'a name and expiry, tick repo, generate it and paste it here. It can '
          'reach every repository your account can, so keep it private.',
        ),
        TextButton.icon(
          onPressed: () => openHouseholdGitHub(
            context,
            Uri.https('github.com', '/settings/tokens/new', {
              'description': 'Remember You household',
              'scopes': 'repo',
            }),
          ),
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Open GitHub classic tokens'),
        ),
        const SizedBox(height: 8),
        const Text(
          'Prefer a token for just one repository? Create the private '
          'repository on GitHub yourself, tick Add a README, then cancel here '
          'and enter its address instead.',
        ),
        TextButton.icon(
          onPressed: () =>
              openHouseholdGitHub(context, newHouseholdRepositoryLink),
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Create the repository on GitHub'),
        ),
      ] else ...[
        const Text(
          'Use a fine-grained token that only reaches your household '
          'repository:',
        ),
        const SizedBox(height: 6),
        const Text(
          '1. Tap the button below. The name, expiry and Contents: Read and '
          'write are filled in for you.\n'
          '2. Under Repository access, choose Only select repositories and '
          'pick your household repository.\n'
          '3. Tap Generate token, copy it and paste it here.',
        ),
        TextButton.icon(
          onPressed: () => openHouseholdGitHub(context, householdTokenLink),
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Open GitHub with the token filled in'),
        ),
        const Text(
          'Joined someone else’s household with your own GitHub account? '
          'GitHub only lets fine-grained tokens reach repositories you own, so '
          'use a classic token with repo ticked instead.',
        ),
        TextButton.icon(
          onPressed: () => openHouseholdGitHub(
            context,
            Uri.https('github.com', '/settings/tokens/new', {
              'description': 'Remember You household',
              'scopes': 'repo',
            }),
          ),
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Open GitHub classic tokens'),
        ),
      ],
    ],
  );
}

/// Numbered steps for the person starting a household, with a button that
/// opens each GitHub page already filled in.
class HouseholdOwnerSteps extends StatelessWidget {
  const HouseholdOwnerSteps({super.key});

  Widget _step(
    BuildContext context,
    int number,
    String title,
    String detail, {
    String? button,
    Uri? link,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
          child: Text(
            '$number',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(detail),
              if (button != null && link != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: OutlinedButton.icon(
                    onPressed: () => openHouseholdGitHub(context, link),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: Text(button),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Starting a household? Do these once on your phone. It takes '
            'about five minutes.',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          _step(
            context,
            1,
            'Sign in to GitHub',
            'Your household’s shared data lives in a private GitHub '
                'repository that only you control. Make a free account if you '
                'don’t have one.',
            button: 'Open GitHub sign-up',
            link: Uri.https('github.com', '/signup'),
          ),
          _step(
            context,
            2,
            'Make a private repository',
            'The button opens GitHub with the name filled in and Private '
                'chosen. Switch on Add README, then tap Create repository. '
                'Note the address at the top of the page, such as '
                'your-name/remember-you-household.',
            button: 'Create the repository on GitHub',
            link: newHouseholdRepositoryLink,
          ),
          _step(
            context,
            3,
            'Make a token for that repository',
            'The button opens the token form with the name, a one-year expiry '
                'and Contents: Read and write already set. Under Repository '
                'access, choose Only select repositories and pick '
                'remember-you-household. Leave everything else as it is, tap '
                'Generate token, then copy the token. GitHub only shows it '
                'once.',
            button: 'Open the token form',
            link: householdTokenLink,
          ),
          _step(
            context,
            4,
            'Come back here',
            'Enter the repository address below and tap Set up a new '
                'household. When the app asks for a token, paste it and leave '
                'Remember this token ticked. It’s saved encrypted on this phone '
                'only.',
          ),
          _step(
            context,
            5,
            'Invite your partner',
            'Go to Settings → Household → Invite a household member and tap '
                'Show QR code. They scan it when they first open the app, pick '
                'a name and they’re in.',
          ),
        ],
      ),
    ),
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
        'Starting one? Follow the steps below.',
      ),
    ],
  );
}
