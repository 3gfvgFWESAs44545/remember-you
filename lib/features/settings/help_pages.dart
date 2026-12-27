import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/design.dart';
import '../../app/project_links.dart';
import 'about_page.dart';

/// Opens a web address, and says whether it could.
typedef LinkOpener = Future<bool> Function(Uri address);

Future<bool> _openInBrowser(Uri address) =>
    launchUrl(address, mode: LaunchMode.externalApplication);

Future<void> _open(
  BuildContext context,
  LinkOpener openLink,
  Uri address,
) async {
  var opened = false;
  try {
    opened = await openLink(address);
  } catch (_) {
    // Show the address if a browser is unavailable.
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Open $address in your browser.')));
  }
}

/// Settings → Help & feedback: the guide, and the forms for questions, bugs
/// and ideas.
class HelpPage extends StatelessWidget {
  const HelpPage({super.key, this.version, this.openLink = _openInBrowser});

  /// The version to put in a bug report. Read from the installed app when not
  /// given.
  final Future<String>? version;
  final LinkOpener openLink;

  Future<void> _openForm(BuildContext context, FeedbackForm form) async {
    String? installed;
    try {
      installed = await (version ?? AboutRememberYouPage.installedVersion());
    } catch (_) {
      // The form still opens; the person can fill the version in.
    }
    if (!context.mounted) return;
    await _open(context, openLink, feedbackLink(form, version: installed));
  }

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Help & feedback',
    children: [
      const SettingsLabel('Find out how'),
      SettingsGroup(
        children: [
          _LinkRow(
            icon: Icons.menu_book_outlined,
            colour: AreaColour.ink,
            title: 'User guide',
            subtitle: 'Step-by-step help with every part',
            onTap: () => _open(context, openLink, userGuideLink),
          ),
          _LinkRow(
            icon: Icons.help_outline_rounded,
            colour: AreaColour.lists,
            title: 'Ask a question',
            subtitle: 'Not sure how something works?',
            onTap: () => _openForm(context, FeedbackForm.question),
          ),
        ],
      ),
      const SettingsLabel('Tell us'),
      SettingsGroup(
        children: [
          _LinkRow(
            icon: Icons.bug_report_outlined,
            colour: AreaColour.occasions,
            title: 'Report a bug',
            subtitle: 'Something broken or not quite right',
            onTap: () => _openForm(context, FeedbackForm.bug),
          ),
          _LinkRow(
            icon: Icons.lightbulb_outline_rounded,
            colour: AreaColour.admin,
            title: 'Suggest an idea',
            subtitle: 'A new feature or a list you’d like',
            onTap: () => _openForm(context, FeedbackForm.idea),
          ),
        ],
      ),
      const _GitHubNote(
        'Questions, bugs and ideas open on GitHub, where you’ll need a free '
        'account. Posts there are public, so leave out real names and '
        'passwords.',
      ),
    ],
  );
}

/// Settings → Get involved: the places people talk about and build the app.
class GetInvolvedPage extends StatelessWidget {
  const GetInvolvedPage({super.key, this.openLink = _openInBrowser});

  final LinkOpener openLink;

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Get involved',
    children: [
      const SizedBox(height: 12),
      SettingsGroup(
        children: [
          _LinkRow(
            icon: Icons.forum_outlined,
            colour: AreaColour.birthdays,
            title: 'Join the conversation',
            subtitle: 'Share tips and chat with other people',
            onTap: () => _open(context, openLink, discussionsLink),
          ),
          _LinkRow(
            icon: Icons.map_outlined,
            colour: AreaColour.ink,
            title: 'What’s coming next',
            subtitle: 'The roadmap and other people’s ideas',
            onTap: () => _open(context, openLink, roadmapLink),
          ),
          _LinkRow(
            icon: Icons.code_rounded,
            colour: AreaColour.ink,
            title: 'Remember You on GitHub',
            subtitle: 'Follow along or help build it',
            onTap: () => _open(context, openLink, projectPage),
          ),
        ],
      ),
      const _GitHubNote(
        'These open on GitHub. You can read everything there without an '
        'account.',
      ),
    ],
  );
}

class _GitHubNote extends StatelessWidget {
  const _GitHubNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
    child: Text(
      text,
      style: TextStyle(color: muted, fontSize: 13, height: 1.45),
    ),
  );
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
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
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: AreaTile(icon: icon, colour: colour, size: 36),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: Icon(Icons.open_in_new_rounded, size: 20, color: muted),
    onTap: onTap,
  );
}
