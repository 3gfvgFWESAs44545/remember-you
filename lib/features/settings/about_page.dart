import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../app/app_look.dart';
import '../../app/design.dart';

/// Settings → About: the app icon, version, what the app is for, a thank you
/// and the licences.
class AboutRememberYouPage extends StatefulWidget {
  const AboutRememberYouPage({super.key, this.version});

  /// The version to show. Read from the installed app when not given.
  final Future<String>? version;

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
