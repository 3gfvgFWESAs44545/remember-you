import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../../data/app_database.dart';
import '../../data/record_fields.dart';
import '../../sync/household_code.dart';
import '../../sync/household_sync.dart';
import '../../sync/household_token_store.dart';
import '../home/home_page.dart';
import '../people/about_you_page.dart';
import '../settings/about_page.dart';
import '../updates/app_updates.dart';
import '../updates/updates_page.dart';
import 'household_code_join.dart';
import 'household_code_qr.dart';
import 'household_locked_page.dart';
import 'household_owner_setup_page.dart';
import 'household_settings_page.dart';
import 'household_setup_guide.dart';
import '../../log_error.dart';

/// Set once this phone has asked whoever uses it to add themselves.
const _askedAboutYouKey = 'askedAboutYou';

Future<void> openHousehold(
  BuildContext context, {
  bool syncOnOpen = false,
}) async {
  final repository = (await requestHouseholdRepository(context))?.repository;
  if (repository == null || !context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) =>
          HouseholdWorkspace(repository: repository, syncOnOpen: syncOnOpen),
    ),
  );
}

/// The household someone picked, and whether they've only just started it.
typedef HouseholdChoice = ({String repository, bool started});

Future<HouseholdChoice?> requestHouseholdRepository(BuildContext context) =>
    showDialog<HouseholdChoice>(
      context: context,
      builder: (_) => const _HouseholdRepositoryDialog(),
    );

class _HouseholdRepositoryDialog extends StatefulWidget {
  const _HouseholdRepositoryDialog();

  @override
  State<_HouseholdRepositoryDialog> createState() =>
      _HouseholdRepositoryDialogState();
}

class _HouseholdRepositoryDialogState
    extends State<_HouseholdRepositoryDialog> {
  final _form = GlobalKey<FormState>();
  final _repository = TextEditingController();

  @override
  void dispose() {
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Household mode'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const HouseholdSetupGuide(),
          if (canScanHouseholdCode) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () async {
                final text = await scanHouseholdCode(context);
                if (text == null || !context.mounted) return;
                final repository = await joinFromHouseholdText(context, text);
                if (repository != null && context.mounted) {
                  Navigator.pop(context, (
                    repository: repository,
                    started: false,
                  ));
                }
              },
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scan a household code'),
            ),
          ],
          const SizedBox(height: 16),
          TextFormField(
            controller: _repository,
            decoration: const InputDecoration(
              labelText: 'Household code',
              helperText: 'Paste the code you were sent.',
            ),
            autocorrect: false,
            validator: (value) => householdRepositoryFrom(value ?? '') != null
                ? null
                : 'Paste the household code you were sent.',
          ),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 8),
          const Text(
            'Starting your own household?',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'The app takes you through it one step at a time. You’ll need a '
            'free GitHub account.',
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('start-household'),
            onPressed: () async {
              final started = await startHousehold(context);
              if (started != null && context.mounted) {
                Navigator.pop(context, (
                  repository: started.repository,
                  started: true,
                ));
              }
            },
            icon: const Icon(Icons.add_home_outlined),
            label: const Text('Start a new household'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () async {
          if (!_form.currentState!.validate()) return;
          final repository = await joinFromHouseholdText(
            context,
            _repository.text,
          );
          if (repository != null && context.mounted) {
            Navigator.pop(context, (repository: repository, started: false));
          }
        },
        child: const Text('Join'),
      ),
    ],
  );
}

class HouseholdWorkspace extends StatefulWidget {
  const HouseholdWorkspace({
    super.key,
    required this.repository,
    this.syncOnOpen = false,
    this.firstSyncedAt,
    this.onLeave,
    this.notificationSettingsDatabase,
    this.tokenStore,
    @visibleForTesting this.database,
    @visibleForTesting this.httpClient,
  });

  final String repository;
  final bool syncOnOpen;
  final DateTime? firstSyncedAt;
  final Future<void> Function()? onLeave;
  final AppDatabase? notificationSettingsDatabase;

  /// Where the GitHub token is saved. Defaults to the phone's secure storage.
  final HouseholdTokenStore? tokenStore;
  final AppDatabase? database;
  final http.Client Function()? httpClient;

  @override
  State<HouseholdWorkspace> createState() => _HouseholdWorkspaceState();
}

class _HouseholdWorkspaceState extends State<HouseholdWorkspace> {
  late final _database =
      widget.database ?? AppDatabase.household(widget.repository);
  late Future<void> _ready = _openDatabase();
  String? _automaticToken;
  Timer? _automaticTimer;
  Future<bool>? _activeSync;
  bool _promptingSync = false;
  bool _offeredInitialSync = false;
  bool _accessDenied = false;
  bool _offeredAboutYou = false;
  String? _memberName;

  /// The household's data version while it doesn't match this phone's. The
  /// household stays closed until they're the same.
  int? _lockedAt;
  String? _ownerName;

  /// Someone just said they own the household, so the next sync may move it
  /// up to this phone's version.
  bool _claimOwner = false;
  late final _tokens = widget.tokenStore ?? HouseholdTokenStore.instance;
  late final _syncStatus = ValueNotifier<HouseholdSyncStatus>((
    lastSynced: widget.firstSyncedAt,
    automatic: false,
    syncing: false,
    failed: false,
    tokenSaved: false,
    problem: null,
  ));

  Future<void> _openDatabase() async {
    await _database.initialize();
    final stored = await _database.readSetting(lastHouseholdSyncKey);
    final saved = await _tokens.read(widget.repository) != null;
    _memberName = await _tokens.readMemberName(widget.repository);
    await _readLock();
    if (mounted) {
      _publishSyncStatus(
        lastSynced: stored == null
            ? null
            : DateTime.tryParse(stored)?.toLocal(),
        tokenSaved: saved,
      );
    }
  }

  /// Whether the last sync found a different version. An app update may have
  /// caught this phone up since, or put it ahead.
  Future<void> _readLock() async {
    final stored = await _database.readSetting(householdLockedAtKey);
    final version = stored == null ? null : int.tryParse(stored);
    _lockedAt = version == householdDataVersion ? null : version;
    if (_lockedAt == null) return;
    for (final member in await _database.loadMemberVersions()) {
      if (member.owner) _ownerName = member.name;
    }
  }

  /// Closes the household, along with any of its screens that are open.
  Future<void> _lock() async {
    await _readLock();
    if (!mounted) return;
    final page = ModalRoute.of(context);
    if (page != null && !page.isCurrent) {
      Navigator.of(context).popUntil((route) => route == page);
    }
    setState(() {});
  }

  /// Opens Updates, when there's somewhere to keep which builds to include.
  VoidCallback? _updateFor() {
    final settings = widget.notificationSettingsDatabase;
    if (settings == null) return null;
    return () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => UpdatesPage(
          settings: settings,
          note:
              'Your household has moved to a newer version. If nothing newer '
              'shows here, its owner may be using dev builds, so turn on '
              'Include dev builds.',
        ),
      ),
    );
  }

  Future<void> _claimAsOwner() async {
    _claimOwner = true;
    try {
      await _synchronise();
    } finally {
      _claimOwner = false;
    }
  }

  Future<void> _leaveFromLock() async {
    final onLeave = widget.onLeave;
    if (onLeave == null) {
      Navigator.pop(context);
      return;
    }
    try {
      await onLeave();
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not leave. Try again.')),
        );
      }
    }
  }

  static Future<String> _appVersion() async {
    try {
      return await AboutRememberYouPage.installedVersion();
    } catch (_) {
      // The household still syncs; the others just don't see the app version.
      return '';
    }
  }

  Future<void> _forgetToken() async {
    _stopAutomaticSync();
    await _tokens.delete(widget.repository);
    if (mounted) _publishSyncStatus(tokenSaved: false);
  }

  @override
  void dispose() {
    _stopAutomaticSync();
    _syncStatus.dispose();
    final active = _activeSync;
    if (active == null) {
      unawaited(_database.close());
    } else {
      unawaited(active.whenComplete(_database.close));
    }
    super.dispose();
  }

  void _stopAutomaticSync() {
    _automaticTimer?.cancel();
    _automaticTimer = null;
    _automaticToken = null;
    _publishSyncStatus(automatic: false);
  }

  void _startAutomaticSync(String token) {
    _automaticToken = token;
    _publishSyncStatus(automatic: true);
    _automaticTimer = Timer.periodic(const Duration(seconds: 60), (_) async {
      final token = _automaticToken;
      if (token == null ||
          _activeSync != null ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final synced = await _runSync(token, automatic: true);
      if (!synced && mounted && _automaticToken == token) {
        _stopAutomaticSync();
      }
    });
  }

  void _publishSyncStatus({
    DateTime? lastSynced,
    bool? automatic,
    bool? syncing,
    bool? failed,
    bool? tokenSaved,
  }) {
    final current = _syncStatus.value;
    final nowFailed = failed ?? current.failed;
    _syncStatus.value = (
      lastSynced: lastSynced ?? current.lastSynced,
      automatic: automatic ?? current.automatic,
      syncing: syncing ?? current.syncing,
      failed: nowFailed,
      tokenSaved: tokenSaved ?? current.tokenSaved,
      problem: nowFailed ? _problem : null,
    );
  }

  /// Why the last sync failed, shown when the sync icon on Home is tapped.
  String? _problem;

  /// Syncs with the saved token when there is one, and keeps syncing while
  /// the household is open. Otherwise, or when GitHub turns the saved token
  /// away, asks for a token. [quiet] skips the "up to date" message.
  Future<void> _synchronise({bool quiet = false}) async {
    if (_promptingSync || _activeSync != null) return;
    if (_automaticToken case final token?) {
      if (!await _runSync(token, quiet: quiet) && mounted) {
        _stopAutomaticSync();
      }
      return;
    }
    var savedFailed = false;
    if (await _tokens.read(widget.repository) case final saved?) {
      if (!mounted) return;
      if (await _runSync(saved, quiet: quiet)) {
        if (mounted) _startAutomaticSync(saved);
        return;
      }
      if (!mounted || !_accessDenied) return;
      await _forgetToken();
      savedFailed = true;
    }
    if (!mounted) return;
    _promptingSync = true;
    try {
      final settings =
          await showDialog<({String token, bool automatic, bool remember})>(
            context: context,
            builder: (_) => _SyncDialog(
              repository: widget.repository,
              savedTokenFailed: savedFailed,
            ),
          );
      if (settings == null || !mounted) return;
      _stopAutomaticSync();
      final running = _activeSync;
      if (running != null) await running;
      if (!mounted) return;
      final synced = await _runSync(settings.token);
      // GitHub took the token if all that's wrong is the version.
      if ((!synced && _lockedAt == null) || !mounted) return;
      if (settings.remember) {
        await _tokens.write(widget.repository, settings.token);
        if (!mounted) return;
        _publishSyncStatus(tokenSaved: true);
      }
      if (!synced) return;
      if (settings.automatic || settings.remember) {
        _startAutomaticSync(settings.token);
      }
    } finally {
      _promptingSync = false;
    }
  }

  Future<bool> _runSync(
    String token, {
    bool automatic = false,
    bool quiet = false,
  }) async {
    _accessDenied = false;
    _problem = null;
    _publishSyncStatus(syncing: true, failed: false);
    final task = _performSync(token, automatic: automatic, quiet: quiet);
    _activeSync = task;
    try {
      final succeeded = await task;
      if (mounted) {
        _publishSyncStatus(
          lastSynced: succeeded ? DateTime.now() : null,
          failed: !succeeded,
        );
      }
      return succeeded;
    } finally {
      _activeSync = null;
      if (mounted) _publishSyncStatus(syncing: false);
    }
  }

  Future<bool> _performSync(
    String token, {
    required bool automatic,
    bool quiet = false,
  }) async {
    final client = widget.httpClient?.call() ?? http.Client();
    try {
      await _database.syncHousehold(
        service: GitHubHouseholdSync(client: client),
        repository: widget.repository,
        token: token,
        isOpen: () => mounted,
        includeOptionalLists: true,
        refreshMembership: !automatic,
        memberName: _memberName,
        appVersion: await _appVersion(),
        ownsHousehold: await _tokens.readOwner(widget.repository),
        claimOwner: _claimOwner,
      );
      if (_claimOwner) await _tokens.writeOwner(widget.repository);
      if (!mounted) return false;
      if (_lockedAt != null) setState(() => _lockedAt = null);
      if (mounted && !automatic && !quiet) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Household is up to date.')),
        );
      }
      if (!automatic) unawaited(_askAboutYou());
      return true;
    } on HouseholdVersionException catch (error) {
      _problem = error.message;
      if (mounted) await _lock();
    } on HouseholdSyncException catch (error) {
      _accessDenied = error.accessDenied;
      _problem = error.accessDenied
          ? 'GitHub didn’t accept the token. It may have expired or been '
                'deleted. ${error.message}'
          : error.message;
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error, stack) {
      logError(error, stack);
      _problem =
          'Could not read the household update. Your offline records are '
          'still available.';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not read the household update. Your offline records are still available.',
            ),
          ),
        );
      }
    } finally {
      client.close();
    }
    return false;
  }

  /// Asks for a name and birthday the first time this phone syncs, so the
  /// rest of the household know when to buy for whoever uses it. After that,
  /// Home has a card for it until it's done.
  Future<void> _askAboutYou() async {
    if (_offeredAboutYou) return;
    _offeredAboutYou = true;
    try {
      if (!await _database.needsMyself() ||
          await _database.readSetting(_askedAboutYouKey) != null ||
          !mounted ||
          !(ModalRoute.of(context)?.isCurrent ?? false)) {
        return;
      }
      await _database.writeSetting(_askedAboutYouKey, 'yes');
      if (!mounted) return;
      if (await showAboutYou(context, _database) && mounted) {
        await _synchronise(quiet: true);
      }
    } catch (error, stack) {
      logError(error, stack);
      // Home still offers it.
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _ready,
    builder: (_, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          appBar: AppBar(title: const Text('Household mode')),
          body: Center(
            child: OutlinedButton(
              onPressed: () => setState(() {
                _ready = _openDatabase();
              }),
              child: const Text('Could not open this list. Retry'),
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final tokenSaved = _syncStatus.value.tokenSaved;
      if ((widget.syncOnOpen || tokenSaved) && !_offeredInitialSync) {
        _offeredInitialSync = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_synchronise(quiet: tokenSaved));
        });
      }
      if (_lockedAt case final version?) {
        return HouseholdLockedPage(
          householdVersion: version,
          owner: _ownerName,
          status: _syncStatus,
          onGetUpdate: AppUpdater.supported ? _updateFor() : null,
          onCheckAgain: () => unawaited(_synchronise()),
          onClaimOwner: () => unawaited(_claimAsOwner()),
          onLeave: () => unawaited(_leaveFromLock()),
        );
      }
      return HomePage(
        database: _database,
        notificationSettingsDatabase: widget.notificationSettingsDatabase,
        householdRepository: widget.repository,
        onSync: _synchronise,
        syncStatus: _syncStatus,
        onStopAutomaticSync: _stopAutomaticSync,
        onForgetToken: () => unawaited(_forgetToken()),
        onLeaveHousehold: widget.onLeave,
      );
    },
  );
}

class _SyncDialog extends StatefulWidget {
  const _SyncDialog({required this.repository, this.savedTokenFailed = false});
  final String repository;

  /// The saved token stopped working, such as after it expired.
  final bool savedTokenFailed;

  @override
  State<_SyncDialog> createState() => _SyncDialogState();
}

class _SyncDialogState extends State<_SyncDialog> {
  final _form = GlobalKey<FormState>();
  final _token = TextEditingController();
  bool _remember = true;
  bool _automatic = true;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Sync household'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.savedTokenFailed) ...[
            const Text(
              'GitHub didn’t accept the saved token. It may have expired. '
              'Paste a new one to carry on syncing.',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            'Sync shopping, people, occasions, and records marked Household with ${widget.repository}. GitHub retains a history of shared changes.',
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('sync-token'),
            controller: _token,
            decoration: const InputDecoration(
              labelText: 'Token or household code',
              hintText: 'github_pat_…',
            ),
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            validator: (value) {
              final text = (value ?? '').trim();
              if (text.isEmpty) return 'Paste your token or household code.';
              final code = decodeHouseholdCode(text);
              if (text.contains(householdCodePrefix) &&
                  code?.repository != widget.repository.toLowerCase()) {
                return 'This code is for a different household.';
              }
              if (code == null && !isRepositoryOnlyToken(text)) {
                return 'Use a token that starts with github_pat_.';
              }
              return null;
            },
          ),
          const HouseholdTokenHelp(),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _remember,
            onChanged: (value) => setState(() => _remember = value ?? false),
            title: const Text('Remember this token on this phone'),
            subtitle: const Text(
              'Saved encrypted, never synced or backed up. Sync then runs on '
              'its own while the household is open.',
            ),
          ),
          if (!_remember)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _automatic,
              onChanged: (value) => setState(() => _automatic = value ?? false),
              title: const Text('Keep syncing while this household is open'),
            ),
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
            final text = _token.text.trim();
            Navigator.pop(context, (
              token: decodeHouseholdCode(text)?.token ?? text,
              automatic: _automatic,
              remember: _remember,
            ));
          }
        },
        child: const Text('Sync now'),
      ),
    ],
  );
}
