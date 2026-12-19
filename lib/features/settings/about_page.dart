import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../app/app_look.dart';
import '../../app/design.dart';

/// Settings → About: the app icon, version and what the app is for.
class AboutRememberYouPage extends StatelessWidget {
  const AboutRememberYouPage({super.key, this.version});

  /// The version to show. Read from the installed app when not given.
  final Future<String>? version;

  static Future<String> installedVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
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
        future: version ?? installedVersion(),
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
