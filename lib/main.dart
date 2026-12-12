import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'app/app_look.dart';
import 'app/date_style.dart';
import 'app/design.dart';
import 'data/shopping_database.dart';
import 'data/workspace_setup.dart';
import 'features/backup/backup_page.dart';
import 'features/home/home_page.dart';
import 'features/household/household_shopping_page.dart';
import 'features/onboarding/setup_page.dart';
import 'sync/household_sync.dart';

typedef _Startup = ({
  bool personal,
  String? household,
  bool syncOnOpen,
  DateTime? firstSyncedAt,
});

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (font, file) in [
      ('Plus Jakarta Sans', 'PlusJakartaSans-OFL.txt'),
      ('Instrument Serif', 'InstrumentSerif-OFL.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        font,
      ], await rootBundle.loadString('assets/fonts/$file'));
    }
  });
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
      appLook.value = await loadAppLook(_database);
      americanDates.value = await loadAmericanDates(_database);
      final household = await _database.readSetting('activeHousehold');
      return (
        personal: await _database.readSetting('mode') == 'personal',
        household: household == '' ? null : household,
        syncOnOpen: false,
        firstSyncedAt: null,
      );
    } catch (error) {
      debugPrint('Remember You database startup failed: $error');
      rethrow;
    }
  }

  Future<void> _startWorkspace(
    WorkspaceSetup setup,
    String? household,
    String? firstSyncToken,
  ) async {
    if (household == null) {
      await finishWorkspaceSetup(_database, setup);
      if (mounted) {
        setState(() {
          _startup = Future.value((
            personal: true,
            household: null,
            syncOnOpen: false,
            firstSyncedAt: null,
          ));
        });
      }
      return;
    }
    final database = ShoppingDatabase.household(household);
    DateTime? firstSyncedAt;
    try {
      await database.initialize();
      await finishWorkspaceSetup(database, setup);
      if (firstSyncToken != null) {
        final client = http.Client();
        try {
          await database.syncHousehold(
            service: GitHubHouseholdSync(client: client),
            repository: household,
            token: firstSyncToken,
            isOpen: () => mounted,
            includeOptionalLists: true,
            refreshMembership: true,
          );
          firstSyncedAt = DateTime.now();
        } catch (_) {
          // The local setup is complete. Offer a manual sync in the workspace.
        } finally {
          client.close();
        }
      }
    } finally {
      await database.close();
    }
    await _activateHousehold(
      household,
      firstSyncedAt: firstSyncedAt,
      syncOnOpen: firstSyncToken != null && firstSyncedAt == null,
    );
  }

  Future<void> _activateHousehold(
    String house, {
    bool syncOnOpen = false,
    DateTime? firstSyncedAt,
  }) async {
    await _database.writeSetting('activeHousehold', house);
    if (mounted) {
      setState(() {
        _startup = Future.value((
          personal: false,
          household: house,
          syncOnOpen: syncOnOpen,
          firstSyncedAt: firstSyncedAt,
        ));
      });
    }
  }

  Future<void> _joinHousehold(String house) =>
      _activateHousehold(house, syncOnOpen: true);

  Future<void> _leaveHousehold() async {
    await _database.writeSetting('activeHousehold', '');
    if (mounted) {
      setState(() {
        _startup = _loadOnboarding();
      });
    }
  }

  @override
  void dispose() {
    _database.close();
    super.dispose();
  }

  Future<void> _restorePersonal(BuildContext context) async {
    final restored = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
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
          firstSyncedAt: null,
        ));
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([appLook, americanDates]),
    builder: (context, _) => _app(context, appLook.value),
  );

  Widget _app(BuildContext context, AppLook look) => MaterialApp(
    title: 'Remember You',
    debugShowCheckedModeBanner: false,
    // British dates ("Thu 24 Dec") unless American dates are chosen in
    // Settings → Look.
    locale: dateLocale,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en', 'GB'), Locale('en', 'US')],
    theme: rememberYouTheme(look.effectiveAccent),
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
            notificationSettingsDatabase: _database,
            syncOnOpen: startup.syncOnOpen,
            firstSyncedAt: startup.firstSyncedAt,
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
