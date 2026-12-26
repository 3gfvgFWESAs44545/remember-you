import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import '../../log_error.dart';
import 'app_updates.dart';

/// Settings → Updates: whether there's a newer build, and which builds to
/// hear about.
class UpdatesPage extends StatefulWidget {
  const UpdatesPage({
    super.key,
    required this.settings,
    this.note,
    this.updater,
  });

  /// The personal workspace, which keeps this phone's own settings.
  final AppDatabase settings;

  /// Something to read first, such as why the household needs an update.
  final String? note;
  final AppUpdater? updater;

  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  late final _updates = AppUpdates(widget.settings, updater: widget.updater);

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _updates.load();
    } catch (error, stack) {
      logError(error, stack);
      // The usual choices apply until they can be read.
    }
    if (mounted) await _updates.check();
  }

  @override
  void dispose() {
    _updates.dispose();
    super.dispose();
  }

  String get _status {
    if (_updates.checking) return 'Checking for updates…';
    final installed = _updates.installed;
    if (_updates.available case final release?) {
      return '${versionLabel(release.version)} is ready to install.';
    }
    if (!_updates.checked) return 'Not checked yet.';
    if (installed != null && isDevVersion(installed) && !_updates.includeDev) {
      return 'You’re on a dev build, and there’s no newer normal build. Turn '
          'on Include dev builds to hear about the next one.';
    }
    return 'You’re on the latest version.';
  }

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Updates',
    children: [
      ListenableBuilder(
        listenable: _updates,
        builder: (context, _) {
          final available = _updates.available;
          final busy = _updates.checking || _updates.progress != null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              if (widget.note case final note?) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(note, style: TextStyle(color: ink, height: 1.45)),
                ),
                const SizedBox(height: 14),
              ],
              SettingsGroup(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _updates.installed == null
                              ? 'Remember You'
                              : 'Remember You '
                                    '${versionLabel(_updates.installed!)}',
                          style: TextStyle(
                            color: ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (_updates.problem == null || available != null)
                          Text(
                            _status,
                            style: TextStyle(color: ink, height: 1.45),
                          ),
                        UpdateProgress(_updates),
                        const SizedBox(height: 16),
                        if (available != null) ...[
                          CoralButton(
                            key: const ValueKey('install-update'),
                            label: _updates.progress == null
                                ? 'Install'
                                : 'Downloading…',
                            onPressed: busy
                                ? null
                                : () => unawaited(_updates.install()),
                          ),
                          const SizedBox(height: 10),
                        ],
                        OutlinedButton.icon(
                          key: const ValueKey('check-for-updates'),
                          onPressed: busy
                              ? null
                              : () => unawaited(_updates.check()),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Check for updates'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SettingsLabel('Which builds'),
              SettingsGroup(
                children: [
                  SwitchListTile(
                    key: const ValueKey('updates-on-open'),
                    title: const Text('Check when the app opens'),
                    subtitle: const Text(
                      'Offers to install a new build when there is one',
                    ),
                    value: _updates.onOpen,
                    onChanged: (value) => unawaited(_updates.setOnOpen(value)),
                  ),
                  SwitchListTile(
                    key: const ValueKey('updates-include-dev'),
                    title: const Text('Include dev builds'),
                    subtitle: const Text(
                      'Test versions that come out before a normal build. '
                      'They may have rough edges.',
                    ),
                    value: _updates.includeDev,
                    onChanged: _updates.progress != null
                        ? null
                        : (value) => unawaited(_updates.setIncludeDev(value)),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                child: Text(
                  'Updates come from Remember You’s page on GitHub. Android '
                  'asks you to confirm each one, and everything in the app is '
                  'kept. If you share a household, choose the same builds as '
                  'its owner.',
                  style: TextStyle(color: muted, fontSize: 13, height: 1.45),
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}

/// The download bar, and what went wrong if something did.
class UpdateProgress extends StatelessWidget {
  const UpdateProgress(this.updates, {super.key});

  final AppUpdates updates;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (updates.progress case final progress?) ...[
        const SizedBox(height: 14),
        LinearProgressIndicator(
          value: progress,
          semanticsLabel: 'Downloading the update',
        ),
      ],
      if (updates.problem case final problem?) ...[
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Text(problem, style: TextStyle(color: coral, height: 1.45)),
        ),
      ],
    ],
  );
}
