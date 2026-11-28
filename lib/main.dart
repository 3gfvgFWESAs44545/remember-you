import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/design.dart';
import 'data/shopping_database.dart';
import 'data/workspace_setup.dart';
import 'features/backup/backup_page.dart';
import 'features/home/home_page.dart';
import 'features/household/household_shopping_page.dart';
import 'features/onboarding/setup_page.dart';

typedef _Startup = ({bool personal, String? household, bool syncOnOpen});

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RememberYouApp());
}

@pragma('vm:entry-point')
Future<void> runScheduledBackup() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('remember_you/backup');
  String? payload;
  try {
    final database = ShoppingDatabase();
    try {
      await database.initialize();
      payload = await database.exportPersonalBackup();
    } finally {
      await database.close();
    }
  } catch (_) {
    payload = null;
  }
  await channel.invokeMethod<void>('scheduledPayload', payload);
}

class RememberYouApp extends StatefulWidget {
  const RememberYouApp({super.key});

  @override
  State<RememberYouApp> createState() => _RememberYouAppState();
}

class _RememberYouAppState extends State<RememberYouApp> {
  final _database = ShoppingDatabase();
  late Future<_Startup> _startup = _loadOnboarding();

  Future<_Startup> _loadOnboarding() async {
    try {
      await _database.initialize();
      final household = await _database.readSetting('activeHousehold');
      return (
        personal: await _database.readSetting('mode') == 'personal',
        household: household == '' ? null : household,
        syncOnOpen: false,
      );
    } catch (error) {
      debugPrint('Remember You database startup failed: $error');
      rethrow;
    }
  }

  Future<void> _startWorkspace(WorkspaceSetup setup, String? household) async {
    if (household == null) {
      await finishWorkspaceSetup(_database, setup);
      if (mounted) {
        setState(() {
          _startup = Future.value((
            personal: true,
            household: null,
            syncOnOpen: false,
          ));
        });
      }
      return;
    }
    final database = ShoppingDatabase.household(household);
    try {
      await database.initialize();
      await finishWorkspaceSetup(database, setup);
    } finally {
      await database.close();
    }
    await _activateHousehold(household);
  }

  Future<void> _activateHousehold(
    String house, {
    bool syncOnOpen = false,
  }) async {
    await _database.writeSetting('activeHousehold', house);
    if (mounted) {
      setState(() {
        _startup = Future.value((
          personal: false,
          household: house,
          syncOnOpen: syncOnOpen,
        ));
      });
    }
  }

  Future<void> _joinHousehold(String house) =>
      _activateHousehold(house, syncOnOpen: true);

  Future<void> _leaveHousehold() async {
    await _database.writeSetting('activeHousehold', '');
    if (mounted) setState(() => _startup = _loadOnboarding());
  }

  @override
  void dispose() {
    _database.close();
    super.dispose();
  }

  Future<void> _restorePersonal(BuildContext context) async {
    final restored = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        // The setup artwork uses a shader mask. Keep it live during this transition.
        allowSnapshotting: false,
        builder: (_) => BackupPage(
          database: _database,
          restoreOnly: true,
          onRestoreHousehold: _joinHousehold,
        ),
      ),
    );
    if (restored == true && mounted) {
      setState(() {
        _startup = Future.value((
          personal: true,
          household: null,
          syncOnOpen: false,
        ));
      });
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Remember You',
    debugShowCheckedModeBanner: false,
    theme: rememberYouTheme(),
    home: FutureBuilder<_Startup>(
      future: _startup,
      builder: (_, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: OutlinedButton(
                onPressed: () => setState(() {
                  _startup = _loadOnboarding();
                }),
                child: const Text('Could not open Remember You. Retry'),
              ),
            ),
          );
        }
        final startup = snapshot.data;
        if (startup == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (startup.household case final household?) {
          return HouseholdWorkspace(
            key: ValueKey(household),
            repository: household,
            syncOnOpen: startup.syncOnOpen,
            onLeave: _leaveHousehold,
          );
        }
        return startup.personal
            ? HomePage(database: _database, onOpenHousehold: _activateHousehold)
            : SetupPage(
                onFinish: _startWorkspace,
                onJoinHousehold: _joinHousehold,
                onRestore: _restorePersonal,
              );
      },
    ),
  );
}
