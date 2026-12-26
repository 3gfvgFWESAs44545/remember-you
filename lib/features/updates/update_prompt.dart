import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/app_database.dart';
import '../../log_error.dart';
import 'app_updates.dart';
import 'updates_page.dart';

/// Looks for a newer build when the app opens, and offers to install it.
class UpdatePrompt extends StatefulWidget {
  const UpdatePrompt({
    super.key,
    required this.settings,
    required this.child,
    this.updater,
  });

  final AppDatabase settings;
  final Widget child;
  final AppUpdater? updater;

  @override
  State<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends State<UpdatePrompt>
    with WidgetsBindingObserver {
  /// Phones keep the app in the background for days, so coming back to it
  /// counts as opening it once this long has passed.
  static const _between = Duration(hours: 6);

  late final _updates = AppUpdates(widget.settings, updater: widget.updater);
  DateTime? _checkedAt;

  /// Offered already since the app started, so it isn't offered again.
  String? _offered;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updates.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final last = _checkedAt;
    final now = DateTime.now();
    if (!AppUpdater.supported ||
        _updates.progress != null ||
        (last != null && now.difference(last) < _between)) {
      return;
    }
    _checkedAt = now;
    try {
      await _updates.load();
      if (!mounted || !_updates.onOpen) return;
      await _updates.check();
    } catch (error, stack) {
      logError(error, stack);
      // Nothing to say: the app works without it, and it looks again later.
      return;
    }
    // Offline, perhaps. Coming back to the app is soon enough to try again.
    if (_updates.problem != null) _checkedAt = null;
    final release = _updates.available;
    if (!mounted || release == null || release.version == _offered) return;
    _offered = release.version;
    await showDialog<void>(
      context: context,
      builder: (_) => _UpdateDialog(updates: _updates, release: release),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog({required this.updates, required this.release});

  final AppUpdates updates;
  final AppRelease release;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
      final downloading = updates.progress != null;
      return PopScope(
        canPop: !downloading,
        child: AlertDialog(
          title: const Text('Update available'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Remember You ${versionLabel(release.version)} is out. You '
                'have ${versionLabel(updates.installed ?? '')}.',
              ),
              UpdateProgress(updates),
            ],
          ),
          actions: [
            TextButton(
              onPressed: downloading ? null : () => Navigator.pop(context),
              child: const Text('Later'),
            ),
            FilledButton(
              key: const ValueKey('install-update'),
              onPressed: downloading
                  ? null
                  : () => unawaited(updates.install()),
              child: Text(downloading ? 'Downloading…' : 'Install'),
            ),
          ],
        ),
      );
    },
  );
}
