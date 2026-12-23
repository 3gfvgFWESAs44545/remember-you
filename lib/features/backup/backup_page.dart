import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import '../household/household_workspace.dart';
import 'backup_status.dart';
import 'backup_platform.dart' if (dart.library.js_interop) 'backup_web.dart';
import '../../log_error.dart';

export 'backup_platform.dart'
    if (dart.library.js_interop) 'backup_web.dart'
    show backupAvailable;

enum _BackupAction { download, saveAs, restore, schedule }

class BackupPage extends StatefulWidget {
  const BackupPage({
    super.key,
    required this.database,
    this.restoreOnly = false,
    this.startBackup = false,
    this.onRestoreHousehold,
  });

  final AppDatabase database;
  final bool restoreOnly;
  final bool startBackup;
  final Future<void> Function(String repository)? onRestoreHousehold;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> with WidgetsBindingObserver {
  bool _working = false;
  String? _restoreError;
  int? _scheduledDays;
  int? _lastSavedMs;
  bool _scheduleFailed = false;

  static const _cadences = {1: 'Every day', 3: 'Every 3 days', 7: 'Weekly'};

  @override
  void initState() {
    super.initState();
    if (!widget.restoreOnly && scheduledBackupAvailable) {
      WidgetsBinding.instance.addObserver(this);
      _loadSchedule();
    }
    if (!widget.restoreOnly && widget.startBackup) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run(_BackupAction.download);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_working) _loadSchedule();
  }

  Future<void> _loadSchedule() async {
    try {
      final status = await scheduledBackupStatus();
      if (mounted && !_working) {
        setState(() {
          _scheduledDays = status?.days;
          _lastSavedMs = status?.lastSavedMs;
          _scheduleFailed = status?.failed ?? false;
        });
      }
    } catch (error, stack) {
      logError(error, stack);
      _message('Could not read the backup schedule.');
    }
  }

  Future<void> _editSchedule() async {
    final days = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Scheduled backups'),
        children: [
          for (final cadence in _cadences.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, cadence.key),
              child: Text(cadence.value),
            ),
          if (_scheduledDays != null)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 0),
              child: const Text('Turn off scheduled backups'),
            ),
        ],
      ),
    );
    if (!mounted || days == null) return;
    setState(() => _working = true);
    try {
      if (days == 0) {
        await stopScheduledBackup();
        if (mounted) setState(() => _scheduledDays = null);
        return;
      }
      final password = await showDialog<String>(
        context: context,
        builder: (_) =>
            const _BackupPasswordDialog(action: _BackupAction.schedule),
      );
      if (!mounted || password == null) return;
      if (await scheduleBackup(days, password) && mounted) {
        setState(() {
          _scheduledDays = days;
          _lastSavedMs = null;
          _scheduleFailed = false;
        });
        _message('Encrypted backups scheduled.');
      }
    } catch (error, stack) {
      logError(error, stack);
      _message('Could not schedule backups. Check access to the folder.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  String _scheduleSummary(BuildContext context) {
    final cadence = _cadences[_scheduledDays];
    if (cadence == null) return 'Choose a folder and how often to back up';
    final saved = _lastSavedMs;
    final last = saved == null
        ? null
        : MaterialLocalizations.of(
            context,
          ).formatShortDate(DateTime.fromMillisecondsSinceEpoch(saved));
    return [
      cadence,
      if (last != null) 'Last saved $last',
      if (_scheduleFailed)
        'Latest backup failed. Check the folder and try choosing it again.'
      else if (last == null)
        'Waiting for the first backup',
    ].join('\n');
  }

  Future<void> _restoreHousehold() async {
    final restore = widget.onRestoreHousehold;
    if (restore == null) {
      await openHousehold(context, syncOnOpen: true);
      return;
    }
    final repository = (await requestHouseholdRepository(context))?.repository;
    if (repository == null || !mounted) return;
    setState(() => _working = true);
    try {
      await restore(repository);
      if (mounted) Navigator.pop(context);
    } catch (error, stack) {
      logError(error, stack);
      _message('Could not open the household. Try again.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _run(_BackupAction action) async {
    final restore = action == _BackupAction.restore;
    setState(() {
      _working = true;
      if (restore) _restoreError = null;
    });
    try {
      final file = restore ? await chooseBackup() : null;
      if (!mounted || (restore && file == null)) return;
      final password = await showDialog<String>(
        context: context,
        builder: (_) => _BackupPasswordDialog(action: action),
      );
      if (!mounted || password == null) return;
      if (file != null) {
        await widget.database.restorePersonalBackup(
          await openBackup(file, password),
        );
        if (mounted) Navigator.pop(context, true);
      } else {
        final contents = await encryptBackup(
          await widget.database.exportPersonalBackup(),
          password,
        );
        if (!mounted) return;
        if (action == _BackupAction.download) {
          if (await downloadBackup(contents)) {
            await _recordBackup(downloadStarted: !scheduledBackupAvailable);
          }
        } else {
          await _chooseLocation(contents);
        }
      }
    } on PersonalRestoreNotEmptyException {
      if (mounted) {
        setState(
          () => _restoreError =
              'Restore needs an empty personal workspace. Your current data is safe.',
        );
      }
    } catch (error, stack) {
      logError(error, stack);
      if (restore && mounted) {
        setState(
          () => _restoreError =
              'Could not restore this backup. Check the file and password.',
        );
      } else if (!restore) {
        _message('Could not save the backup. Try again.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _chooseLocation(String contents) async {
    final pick = await showDialog<Future<bool?>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose another location'),
        content: const Text(
          'Save the encrypted file in a local folder or a Google Drive or OneDrive folder available on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final save = saveBackupToLocation(
                contents,
              ).then<bool?>((saved) => saved, onError: (Object _) => null);
              Navigator.pop(context, save);
            },
            child: const Text('Choose save location'),
          ),
        ],
      ),
    );
    if (pick != null) {
      switch (await pick) {
        case true:
          await _recordBackup(downloadStarted: false);
        case null:
          _message('Could not save the backup. Try again.');
        case false:
          break;
      }
    }
  }

  Future<void> _recordBackup({required bool downloadStarted}) async {
    var message = downloadStarted
        ? 'Encrypted backup download started.'
        : 'Encrypted backup saved.';
    try {
      await widget.database.writeSetting(
        downloadStarted ? lastBackupDownloadKey : lastBackupSavedKey,
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (error, stack) {
      logError(error, stack);
      message = '$message The backup time could not be recorded.';
    }
    _message(message);
    if (mounted && widget.startBackup) {
      setState(() => _working = false);
      Navigator.pop(context);
    }
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_working,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.restoreOnly ? 'Restore' : 'Backup and restore'),
      ),
      body: LandscapeBackdrop(
        child: SizedBox.expand(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  25,
                  20,
                  36 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  Icon(
                    widget.restoreOnly
                        ? Icons.favorite_border_rounded
                        : Icons.cloud_upload_outlined,
                    size: 65,
                    color: coral,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.restoreOnly ? 'Welcome back!' : 'Back up your data',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.restoreOnly
                        ? 'Choose how to bring your data back.'
                        : 'Keep a copy of your people, occasions, gifts, shopping and renewal history.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 26),
                  if (_working) const LinearProgressIndicator(),
                  if (_restoreError case final error?)
                    Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          error,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                  if (widget.restoreOnly)
                    Card(
                      shape: RoundedRectangleBorder(
                        side: BorderSide(color: coral),
                        borderRadius: BorderRadius.all(Radius.circular(22)),
                      ),
                      child: ListTile(
                        leading: Icon(Icons.cloud_sync_outlined, color: coral),
                        title: const Text(
                          'Restore from GitHub',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'Rejoin a household and sync its shared data',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _working ? null : _restoreHousehold,
                      ),
                    ),
                  if (!widget.restoreOnly)
                    Card(
                      child: ListTile(
                        leading: Icon(Icons.download_rounded, color: accent),
                        title: const Text('On this device'),
                        subtitle: Text(
                          scheduledBackupAvailable
                              ? 'Save an encrypted backup file'
                              : 'Download an encrypted backup',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _working
                            ? null
                            : () => _run(_BackupAction.download),
                      ),
                    ),
                  if (!widget.restoreOnly && backupLocationAvailable)
                    Card(
                      child: ListTile(
                        leading: Icon(Icons.folder_outlined, color: accent),
                        title: const Text('Choose another location'),
                        subtitle: const Text('Save to a folder you choose'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _working
                            ? null
                            : () => _run(_BackupAction.saveAs),
                      ),
                    ),
                  if (backupAvailable)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          Icons.description_outlined,
                          color: accent,
                        ),
                        title: const Text(
                          'Restore from a backup',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          widget.restoreOnly
                              ? 'Import your encrypted personal backup file'
                              : 'Import an encrypted file into an empty personal workspace',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _working
                            ? null
                            : () => _run(_BackupAction.restore),
                      ),
                    ),
                  if (!widget.restoreOnly && scheduledBackupAvailable)
                    Card(
                      child: ListTile(
                        leading: Icon(Icons.schedule_rounded, color: accent),
                        title: const Text('Scheduled backups'),
                        subtitle: Text(_scheduleSummary(context)),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _working ? null : _editSchedule,
                      ),
                    ),
                  if (widget.restoreOnly) ...[
                    const SizedBox(height: 28),
                    Center(
                      child: TextButton(
                        onPressed: _working
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text('Start fresh instead'),
                      ),
                    ),
                  ],
                  if (backupAvailable && !widget.restoreOnly) ...[
                    const SizedBox(height: 16),
                    ListTile(
                      leading: Icon(Icons.lock_outline_rounded, color: coral),
                      title: Text(
                        'Keep your backup password somewhere safe. You’ll need it to restore your data.',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _BackupPasswordDialog extends StatefulWidget {
  const _BackupPasswordDialog({required this.action});

  final _BackupAction action;
  bool get restore => action == _BackupAction.restore;

  @override
  State<_BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<_BackupPasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.restore ? 'Unlock backup' : 'Protect your backup'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _password,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'Backup password'),
            validator: (value) {
              if (value == null || value.isEmpty) return 'Enter the password';
              if (!widget.restore && value.trim().length < 12) {
                return 'Use at least 12 characters';
              }
              return null;
            },
          ),
          if (!widget.restore) ...[
            const SizedBox(height: 10),
            TextFormField(
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Confirm password'),
              validator: (value) =>
                  value == _password.text ? null : 'Passwords must match',
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, _password.text);
          }
        },
        child: Text(switch (widget.action) {
          _BackupAction.download =>
            scheduledBackupAvailable ? 'Choose file' : 'Download',
          _BackupAction.saveAs => 'Continue',
          _BackupAction.restore => 'Restore',
          _BackupAction.schedule => 'Choose folder',
        }),
      ),
    ],
  );
}
