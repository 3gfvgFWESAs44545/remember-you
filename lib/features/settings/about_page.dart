import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/app_look.dart';
import '../../app/design.dart';
import '../../app/project_links.dart';

/// Settings → About: the app icon, version, what the app is for, a thank
/// you, and the ways to send feedback or get involved.
class AboutRememberYouPage extends StatefulWidget {
  const AboutRememberYouPage({super.key, this.version, this.openLink});

  /// The version to show. Read from the installed app when not given.
  final Future<String>? version;

  /// Opens a web address. Uses the phone's browser when not given.
  final Future<bool> Function(Uri address)? openLink;

  static Future<String> installedVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  @override
  State<AboutRememberYouPage> createState() => _AboutRememberYouPageState();
}

class _AboutRememberYouPageState extends State<AboutRememberYouPage> {
  late final Future<String> _version =
      widget.version ?? AboutRememberYouPage.installedVersion();

  Future<void> _open(Uri address) async {
    var opened = false;
    try {
      opened = await (widget.openLink ?? _openInBrowser)(address);
    } catch (_) {
      // Show the address if a browser is unavailable.
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Open $address in your browser.')));
    }
  }

  static Future<bool> _openInBrowser(Uri address) =>
      launchUrl(address, mode: LaunchMode.externalApplication);

  Future<void> _openForm(FeedbackForm form) async {
    String? version;
    try {
      version = await _version;
    } catch (_) {
      // The form still opens; the person can fill the version in.
    }
    await _open(feedbackLink(form, version: version));
  }

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'About',
    children: [
      const SizedBox(height: 12),
      Center(
        child: ListenableBuilder(
          listenable: appLook,
          builder: (context, _) =>
              AppIconPreview(colour: appLook.value.icon, size: 96),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        'Remember You',
        textAlign: TextAlign.center,
        style: pageHeading.copyWith(fontSize: 26, color: ink),
      ),
      const SizedBox(height: 4),
      FutureBuilder(
        future: _version,
        builder: (context, snapshot) => Text(
          snapshot.hasData
              ? 'Version ${snapshot.data}'
              : snapshot.hasError
              ? ''
              : ' ',
          key: const ValueKey('about-version'),
          textAlign: TextAlign.center,
          style: TextStyle(color: muted, fontSize: 14),
        ),
      ),
      const SizedBox(height: 20),
      SettingsGroup(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Text(
              'A notebook for the people and dates that matter. Plan '
              'birthdays and occasions, keep gift ideas and keep in touch. '
              'Shopping, tasks and life admin live here too, so nothing '
              'slips. Everything stays on your phone unless you choose to '
              'share a household.',
              style: TextStyle(color: ink, fontSize: 14.5, height: 1.5),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      const _ThankYouCard(),
      const SettingsLabel('Help shape Remember You'),
      SettingsGroup(
        children: [
          _LinkRow(
            icon: Icons.bug_report_outlined,
            colour: AreaColour.occasions,
            title: 'Report a bug',
            subtitle: 'Something broken or not quite right',
            onTap: () => _openForm(FeedbackForm.bug),
          ),
          _LinkRow(
            icon: Icons.lightbulb_outline_rounded,
            colour: AreaColour.admin,
            title: 'Suggest an idea',
            subtitle: 'A new feature or a list you’d like',
            onTap: () => _openForm(FeedbackForm.idea),
          ),
          _LinkRow(
            icon: Icons.help_outline_rounded,
            colour: AreaColour.lists,
            title: 'Ask a question',
            subtitle: 'Not sure how something works?',
            onTap: () => _openForm(FeedbackForm.question),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
        child: Text(
          'These open on GitHub, where you’ll need a free account. Posts '
          'there are public, so leave out real names and passwords.',
          style: TextStyle(color: muted, fontSize: 13, height: 1.45),
        ),
      ),
      const SettingsLabel('Get involved'),
      SettingsGroup(
        children: [
          _LinkRow(
            icon: Icons.menu_book_outlined,
            colour: AreaColour.ink,
            title: 'User guide',
            subtitle: 'Step-by-step help with every part',
            onTap: () => _open(userGuideLink),
          ),
          _LinkRow(
            icon: Icons.forum_outlined,
            colour: AreaColour.birthdays,
            title: 'Join the conversation',
            subtitle: 'Share tips and chat with other people',
            onTap: () => _open(discussionsLink),
          ),
          _LinkRow(
            icon: Icons.map_outlined,
            colour: AreaColour.ink,
            title: 'What’s coming next',
            subtitle: 'The roadmap and other people’s ideas',
            onTap: () => _open(roadmapLink),
          ),
          _LinkRow(
            icon: Icons.code_rounded,
            colour: AreaColour.ink,
            title: 'Remember You on GitHub',
            subtitle: 'Follow along or help build it',
            onTap: () => _open(projectPage),
          ),
        ],
      ),
      const SizedBox(height: 12),
      SettingsGroup(
        children: [
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Open-source licences'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Remember You',
            ),
          ),
        ],
      ),
    ],
  );
}

class _ThankYouCard extends StatelessWidget {
  const _ThankYouCard();

  @override
  Widget build(BuildContext context) => SettingsGroup(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AreaTile(
              icon: Icons.favorite_rounded,
              colour: AreaColour.birthdays,
              size: 36,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Thank you for being here',
                    style: TextStyle(
                      color: ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Remember You is a small, independent app, and the '
                    'people who use it shape what comes next. Every bug '
                    'report, idea and kind word is read and makes the app '
                    'better for everyone. If something could be easier, '
                    'we’d love to hear about it.',
                    style: TextStyle(color: ink, fontSize: 14.5, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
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
