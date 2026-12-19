import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../../data/shopping_database.dart';
import '../../sync/household_sync.dart';
import '../home/home_page.dart';
import 'create_household_repository.dart';
import 'household_settings_page.dart';
import 'household_setup_guide.dart';
import '../../log_error.dart';

Future<void> openHousehold(
  BuildContext context, {
  bool syncOnOpen = false,
}) async {
  final repository = await requestHouseholdRepository(context);
  if (repository == null || !context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) =>
          HouseholdWorkspace(repository: repository, syncOnOpen: syncOnOpen),
    ),
  );
}

Future<String?> requestHouseholdRepository(BuildContext context) =>
    showDialog<String>(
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
          const SizedBox(height: 16),
          TextFormField(
            controller: _repository,
            decoration: const InputDecoration(
              labelText: 'Household address or GitHub link',
              hintText: 'owner/household-data',
            ),
            autocorrect: false,
            validator: (value) =>
                GitHubHouseholdSync.repositoryFromAddress(value ?? '') != null
                ? null
                : 'Enter a household address or a GitHub invitation link.',
          ),
          TextButton.icon(
            onPressed: () async {
              final created = await createHouseholdRepository(context);
              if (created != null && mounted) {
                _repository.text = created.repository;
              }
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Create a private repository'),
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
            Navigator.pop(
              context,
              GitHubHouseholdSync.repositoryFromAddress(_repository.text),
            );
          }
        },
        child: const Text('Open household'),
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
  });

  final String repository;
  final bool syncOnOpen;
  final DateTime? firstSyncedAt;
  final Future<void> Function()? onLeave;
  final ShoppingDatabase? notificationSettingsDatabase;

  @override
  State<HouseholdWorkspace> createState() => _HouseholdWorkspaceState();
}

class _HouseholdWorkspaceState extends State<HouseholdWorkspace> {
  late final _database = ShoppingDatabase.household(widget.repository);
  late Future<void> _ready = _openDatabase();
  String? _automaticToken;
  Timer? _automaticTimer;
  Future<bool>? _activeSync;
  bool _promptingSync = false;
  bool _offeredInitialSync = false;
  late final _syncStatus = ValueNotifier<HouseholdSyncStatus>((
    lastSynced: widget.firstSyncedAt,
    automatic: false,
    syncing: false,
    failed: false,
  ));

  Future<void> _openDatabase() async {
    await _database.initialize();
    final stored = await _database.readSetting(lastHouseholdSyncKey);
    if (mounted && stored != null) {
      _publishSyncStatus(lastSynced: DateTime.tryParse(stored)?.toLocal());
    }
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
  }) {
    final current = _syncStatus.value;
    _syncStatus.value = (
      lastSynced: lastSynced ?? current.lastSynced,
      automatic: automatic ?? current.automatic,
      syncing: syncing ?? current.syncing,
      failed: failed ?? current.failed,
    );
  }

  Future<void> _synchronise() async {
    if (_promptingSync || _activeSync != null) return;
    if (_automaticToken case final token?) {
      if (!await _runSync(token) && mounted) _stopAutomaticSync();
      return;
    }
    _promptingSync = true;
    try {
      final settings = await showDialog<({String token, bool automatic})>(
        context: context,
        builder: (_) => _SyncDialog(
          repository: widget.repository,
          sessionToken: _automaticToken,
        ),
      );
      if (settings == null || !mounted) return;
      _stopAutomaticSync();
      final running = _activeSync;
      if (running != null) await running;
      if (!mounted) return;
      final synced = await _runSync(settings.token);
      if (synced && mounted && settings.automatic) {
        _startAutomaticSync(settings.token);
      }
    } finally {
      _promptingSync = false;
    }
  }

  Future<bool> _runSync(String token, {bool automatic = false}) async {
    _publishSyncStatus(syncing: true, failed: false);
    final task = _performSync(token, automatic: automatic);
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

  Future<bool> _performSync(String token, {required bool automatic}) async {
    final client = http.Client();
    try {
      await _database.syncHousehold(
        service: GitHubHouseholdSync(client: client),
        repository: widget.repository,
        token: token,
        isOpen: () => mounted,
        includeOptionalLists: true,
        refreshMembership: !automatic,
      );
      if (!mounted) return false;
      if (mounted && !automatic) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Household is up to date.')),
        );
      }
      return true;
    } on HouseholdSyncException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error, stack) {
      logError(error, stack);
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
      if (widget.syncOnOpen && !_offeredInitialSync) {
        _offeredInitialSync = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_synchronise());
        });
      }
      return HomePage(
        database: _database,
        notificationSettingsDatabase: widget.notificationSettingsDatabase,
        householdRepository: widget.repository,
        onSync: _synchronise,
        syncStatus: _syncStatus,
        onStopAutomaticSync: _stopAutomaticSync,
        onLeaveHousehold: widget.onLeave,
      );
    },
  );
}

class _SyncDialog extends StatefulWidget {
  const _SyncDialog({required this.repository, this.sessionToken});
  final String repository;
  final String? sessionToken;

  @override
  State<_SyncDialog> createState() => _SyncDialogState();
}

class _SyncDialogState extends State<_SyncDialog> {
  final _form = GlobalKey<FormState>();
  late final _token = TextEditingController(text: widget.sessionToken ?? '');
  late bool _automatic = widget.sessionToken != null;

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
          Text(
            'Sync shopping, people, occasions, and records marked Household with ${widget.repository}. GitHub retains a history of shared changes.',
          ),
          const SizedBox(height: 12),
          const Text(
            'Use a token with access to this repository’s contents. Remember You never saves it to storage.',
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _token,
            decoration: const InputDecoration(labelText: 'GitHub access token'),
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Enter a GitHub access token'
                : null,
          ),
          const HouseholdTokenHelp(),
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
            Navigator.pop(context, (
              token: _token.text.trim(),
              automatic: _automatic,
            ));
          }
        },
        child: const Text('Sync now'),
      ),
    ],
  );
}
