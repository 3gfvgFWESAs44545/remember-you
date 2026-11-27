import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../data/shopping_database.dart';
import '../household/household_shopping_page.dart';
import 'backup_platform.dart' if (dart.library.js_interop) 'backup_web.dart';

export 'backup_platform.dart'
    if (dart.library.js_interop) 'backup_web.dart'
    show backupAvailable;

enum _BackupAction { download, saveAs, restore }

class BackupPage extends StatefulWidget {
  const BackupPage({
    super.key,
    required this.database,
    this.restoreOnly = false,
    this.onRestoreHousehold,
  });

  final ShoppingDatabase database;
  final bool restoreOnly;
  final Future<void> Function(String repository)? onRestoreHousehold;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _working = false;

  Future<void> _restoreHousehold() async {
    final restore = widget.onRestoreHousehold;
    if (restore == null) {
      await openHousehold(context, syncOnOpen: true);
      return;
    }
    final repository = await requestHouseholdRepository(context);
    if (repository == null || !mounted) return;
    setState(() => _working = true);
    try {
      await restore(repository);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      _message('Could not open the household. Try again.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _run(_BackupAction action) async {
    final restore = action == _BackupAction.restore;
    setState(() => _working = true);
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
          downloadBackup(contents);
          _message('Encrypted backup download started.');
        } else {
          await _chooseLocation(contents);
        }
      }
    } on PersonalRestoreNotEmptyException {
      _message(
        'Restore needs an empty personal workspace. Your current data is safe.',
      );
    } catch (_) {
      _message(
        restore
            ? 'Could not restore this backup. Check the file and password.'
            : 'Could not save the backup. Try again.',
      );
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
          _message('Encrypted backup saved.');
        case null:
          _message('Could not save the backup. Try again.');
        case false:
          break;
      }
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
                padding: const EdgeInsets.fromLTRB(20, 25, 20, 36),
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
                  if (widget.restoreOnly)
                    Card(
                      shape: const RoundedRectangleBorder(
                        side: BorderSide(color: coral),
                        borderRadius: BorderRadius.all(Radius.circular(22)),
                      ),
                      child: ListTile(
                        leading: const Icon(
                          Icons.cloud_sync_outlined,
                          color: coral,
                        ),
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
                        leading: const Icon(
                          Icons.download_rounded,
                          color: plum,
                        ),
                        title: const Text('On this device'),
                        subtitle: const Text('Download an encrypted backup'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _working
                            ? null
                            : () => _run(_BackupAction.download),
                      ),
                    ),
                  if (!widget.restoreOnly && backupLocationAvailable)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.folder_outlined, color: plum),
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
                        leading: const Icon(
                          Icons.file_open_outlined,
                          color: plum,
                        ),
                        title: const Text('Restore from a backup'),
                        subtitle: const Text(
                          'Import an encrypted file into an empty personal workspace',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _working
                            ? null
                            : () => _run(_BackupAction.restore),
                      ),
                    ),
                  if (backupAvailable) ...[
                    const SizedBox(height: 16),
                    const ListTile(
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
              if (!widget.restore && value.trim().length < 12)
                return 'Use at least 12 characters';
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
          if (_form.currentState!.validate())
            Navigator.pop(context, _password.text);
        },
        child: Text(switch (widget.action) {
          _BackupAction.download => 'Download',
          _BackupAction.saveAs => 'Continue',
          _BackupAction.restore => 'Restore',
        }),
      ),
    ],
  );
}
