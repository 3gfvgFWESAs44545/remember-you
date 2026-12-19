import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../data/app_database.dart';
import '../backup/backup_platform.dart'
    if (dart.library.js_interop) '../backup/backup_web.dart';
import '../backup/backup_status.dart';
import '../household/household_settings_page.dart';

typedef _BackupStatus = ({
  DateTime? savedAt,
  DateTime? downloadedAt,
  int? scheduledDays,
  bool scheduledFailed,
});

class SyncSettingsPage extends StatefulWidget {
  const SyncSettingsPage({
    super.key,
    required this.database,
    required this.backupNow,
    required this.openBackups,
    this.repository,
    this.syncStatus,
    this.onSync,
    this.stopAutomaticSync,
    this.forgetToken,
  });

  final AppDatabase database;
  final Future<void> Function() backupNow;
  final Future<void> Function() openBackups;
  final String? repository;
  final ValueListenable<HouseholdSyncStatus>? syncStatus;
  final VoidCallback? onSync;
  final VoidCallback? stopAutomaticSync;
  final VoidCallback? forgetToken;

  @override
  State<SyncSettingsPage> createState() => _SyncSettingsPageState();
}

class _SyncSettingsPageState extends State<SyncSettingsPage>
    with WidgetsBindingObserver {
  late var _backupStatus = _loadBackupStatus();

  @override
  void initState() {
    super.initState();
    if (widget.syncStatus == null) WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshBackupStatus();
    }
  }

  Future<_BackupStatus> _loadBackupStatus() async {
    final manual = DateTime.tryParse(
      await widget.database.readSetting(lastBackupSavedKey) ?? '',
    )?.toLocal();
    final download = DateTime.tryParse(
      await widget.database.readSetting(lastBackupDownloadKey) ?? '',
    )?.toLocal();
    final schedule = scheduledBackupAvailable
        ? await scheduledBackupStatus()
        : null;
    final scheduled = schedule?.lastSavedMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(schedule!.lastSavedMs!);
    return (
      savedAt:
          scheduled != null && (manual == null || scheduled.isAfter(manual))
          ? scheduled
          : manual,
      downloadedAt: download,
      scheduledDays: schedule?.days,
      scheduledFailed: schedule?.failed ?? false,
    );
  }

  Future<void> _backupAction(Future<void> Function() action) async {
    await action();
    if (mounted) _refreshBackupStatus();
  }

  void _refreshBackupStatus() => setState(() {
    _backupStatus = _loadBackupStatus();
  });

  String _when(DateTime time) {
    final date = MaterialLocalizations.of(context);
    final local = time.toLocal();
    return '${date.formatMediumDate(local)} at ${date.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  Widget _householdCard(HouseholdSyncStatus status) {
    final last = status.lastSynced;
    return _StatusCard(
      title: 'GitHub sync',
      detail: widget.repository,
      status: status.syncing
          ? 'Sync in progress'
          : status.failed
          ? 'Last sync failed'
          : last == null
          ? 'Waiting for first sync'
          : 'Last sync successful',
      icon: status.syncing
          ? Icons.sync_rounded
          : status.failed
          ? Icons.error_outline
          : last == null
          ? Icons.schedule_outlined
          : Icons.check_circle_rounded,
      good: last != null && !status.syncing && !status.failed,
      warning: status.failed,
      note: [
        if (last != null) 'Last successful sync ${_when(last)}',
        status.automatic ? 'Automatic sync is on' : 'Automatic sync is off',
        if (status.tokenSaved) 'GitHub token saved on this phone',
      ].join('\n'),
      actions: [
        FilledButton.icon(
          onPressed: status.syncing ? null : widget.onSync,
          icon: const Icon(Icons.sync_rounded),
          label: const Text('Sync now'),
        ),
        if (status.automatic)
          TextButton(
            onPressed: status.syncing ? null : widget.stopAutomaticSync,
            child: const Text('Turn off automatic sync'),
          ),
        if (status.tokenSaved)
          TextButton(
            onPressed: status.syncing ? null : widget.forgetToken,
            child: const Text('Forget saved token'),
          ),
      ],
    );
  }

  Widget _personalCard(_BackupStatus status) {
    final saved = status.savedAt;
    final download = status.downloadedAt;
    final recent =
        saved != null &&
        DateTime.now().difference(saved) <=
            Duration(
              days: status.scheduledDays == null
                  ? 7
                  : status.scheduledDays! + 1,
            );
    final cadence = switch (status.scheduledDays) {
      1 => 'Scheduled daily',
      3 => 'Scheduled every 3 days',
      7 => 'Scheduled weekly',
      _ => 'Scheduled backups are off',
    };
    return _StatusCard(
      title: 'Personal backups',
      status: recent
          ? 'Recent backup saved'
          : status.scheduledFailed
          ? 'Latest scheduled backup failed'
          : saved != null
          ? 'Backup may be out of date'
          : download != null
          ? 'Backup download started'
          : 'No backup recorded',
      icon: recent
          ? Icons.check_circle_rounded
          : status.scheduledFailed || saved != null
          ? Icons.error_outline
          : Icons.schedule_outlined,
      good: recent,
      warning: !recent && (status.scheduledFailed || saved != null),
      note: [
        if (saved != null) 'Last saved ${_when(saved)}',
        if (download != null && (saved == null || download.isAfter(saved)))
          'Download started ${_when(download)}. Check your browser downloads.',
        if (scheduledBackupAvailable) cadence,
        if (recent && status.scheduledFailed)
          'The last scheduled backup failed.',
      ].join('\n'),
      actions: [
        FilledButton.icon(
          onPressed: () => _backupAction(widget.backupNow),
          icon: const Icon(Icons.cloud_upload_outlined),
          label: const Text('Back up now'),
        ),
        TextButton(
          onPressed: () => _backupAction(widget.openBackups),
          child: const Text('Backup and restore'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final sync = widget.syncStatus;
    return Scaffold(
      appBar: AppBar(title: const Text('Sync & backup')),
      body: LandscapeBackdrop(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 105),
              children: [
                if (sync != null)
                  ValueListenableBuilder(
                    valueListenable: sync,
                    builder: (_, value, _) => _householdCard(value),
                  )
                else if (!backupAvailable)
                  const _StatusCard(
                    title: 'Personal backups',
                    status: 'Unavailable here',
                    icon: Icons.info_outline,
                    note:
                        'Open Remember You on Android or in a secure browser to back up.',
                  )
                else
                  FutureBuilder(
                    future: _backupStatus,
                    builder: (_, snapshot) {
                      if (snapshot.hasError) {
                        return _StatusCard(
                          title: 'Personal backups',
                          status: 'Could not read backup status',
                          icon: Icons.error_outline,
                          warning: true,
                          actions: [
                            FilledButton(
                              onPressed: _refreshBackupStatus,
                              child: const Text('Retry'),
                            ),
                            TextButton(
                              onPressed: () => _backupAction(widget.backupNow),
                              child: const Text('Back up now'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  _backupAction(widget.openBackups),
                              child: const Text('Backup and restore'),
                            ),
                          ],
                        );
                      }
                      final data = snapshot.data;
                      return data == null
                          ? const LinearProgressIndicator()
                          : _personalCard(data);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.title,
    required this.status,
    required this.icon,
    this.detail,
    this.note = '',
    this.good = false,
    this.warning = false,
    this.actions = const [],
  });

  final String title;
  final String status;
  final IconData icon;
  final String? detail;
  final String note;
  final bool good;
  final bool warning;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final foreground = good
        ? pine
        : warning
        ? inkFor(const Color(0xff784514))
        : accent;
    final background = good
        ? accentSoft
        : warning
        ? washFor(const Color(0xfff9ebd7))
        : washFor(const Color(0xfff0edf4));
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: pageHeading.copyWith(fontSize: 25)),
            if (detail case final value?) ...[
              const SizedBox(height: 5),
              Text(value),
            ],
            const SizedBox(height: 14),
            DecoratedBox(
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: foreground, size: 21),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        status,
                        style: TextStyle(
                          color: foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (note.isNotEmpty) ...[const SizedBox(height: 11), Text(note)],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 6, children: actions),
            ],
          ],
        ),
      ),
    );
  }
}
