import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'app/app_look.dart';
import 'app/date_style.dart';
import 'app/design.dart';
import 'app/festive_art.dart';
import 'app/palette.dart';
import 'data/app_database.dart';
import 'data/workspace_setup.dart';
import 'features/backup/backup_page.dart';
import 'features/home/home_page.dart';
import 'features/household/household_workspace.dart';
import 'features/onboarding/setup_page.dart';
import 'features/settings/about_page.dart';
import 'sync/household_sync.dart';
import 'sync/household_token_store.dart';
import 'features/updates/update_prompt.dart';
import 'log_error.dart';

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
    final database = AppDatabase();
    try {
      await database.initialize();
      payload = await database.exportPersonalBackup();
    } finally {
      await database.close();
    }
  } catch (error, stack) {
    logError(error, stack);
    payload = null;
  }
  await channel.invokeMethod<void>('scheduledPayload', payload);
}

class RememberYouApp extends StatefulWidget {
  const RememberYouApp({super.key});

  @override
  State<RememberYouApp> createState() => _RememberYouAppState();
}

class _RememberYouAppState extends State<RememberYouApp>
    with WidgetsBindingObserver {
  final _database = AppDatabase();
  late Future<_Startup> _startup = _loadOnboarding();
  late final _look = Listenable.merge([appLook, appTheme, wallpaperColours]);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _look.addListener(_refreshPalette);
    palette = _paletteNow();
    loadWallpaperColours();
  }

  @override
  void dispose() {
    _look.removeListener(_refreshPalette);
    WidgetsBinding.instance.removeObserver(this);
    _database.close();
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _refreshPalette();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The wallpaper may have changed while the app was in the background.
    if (state == AppLifecycleState.resumed) loadWallpaperColours();
  }

  /// Works out the palette from Settings → Theme, the accent and the phone,
  /// and repaints every screen when it changes. Screens read colours from
  /// the palette directly, so all of them are rebuilt, not just the ones
  /// that look up the theme.
  Palette _paletteNow() => paletteFor(
    appTheme.value,
    appLook.value.effectiveAccent,
    WidgetsBinding.instance.platformDispatcher.platformBrightness,
    wallpaper: wallpaperColours.value,
  );

  void _refreshPalette() {
    final next = _paletteNow();
    if (next == palette) return;
    palette = next;
    if (!mounted) return;
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
    setState(() {});
  }

  Future<_Startup> _loadOnboarding() async {
    try {
      await _database.initialize();
      appLook.value = await loadAppLook(_database);
      appTheme.value = await loadThemeChoice(_database);
      americanDates.value = await loadAmericanDates(_database);
      festiveCards.value = await loadFestiveCards(_database);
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
    final database = AppDatabase.household(household);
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
            memberName: await HouseholdTokenStore.instance.readMemberName(
              household,
            ),
            appVersion: await AboutRememberYouPage.installedVersion(),
            ownsHousehold: true,
          );
          firstSyncedAt = DateTime.now();
        } catch (error, stack) {
          logError(error, stack);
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
    bool movePersonal = false,
  }) async {
    if (movePersonal) {
      final household = AppDatabase.household(house);
      try {
        await household.initialize();
        await _database.moveInto(household);
      } finally {
        await household.close();
      }
    }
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
    if (restored == true && mounted) _reloadSettings();
  }

  /// Brings in the look, theme and date style from a restored backup.
  void _reloadSettings() => setState(() {
    _startup = _loadOnboarding();
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: americanDates,
    builder: (context, _) => _app(context),
  );

  Widget _app(BuildContext context) => MaterialApp(
    title: 'Remember You',
    debugShowCheckedModeBanner: false,
    // British dates ("Thu 24 Dec") unless American dates are chosen in
    // Settings → Look.
    locale: dateLocale,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en', 'GB'), Locale('en', 'US')],
    theme: rememberYouThemeFor(palette),
    home: UpdatePrompt(
      settings: _database,
      child: FutureBuilder<_Startup>(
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
              ? HomePage(
                  database: _database,
                  onOpenHousehold: _activateHousehold,
                  onRestored: _reloadSettings,
                )
              : SetupPage(
                  onFinish: _startWorkspace,
                  onJoinHousehold: _joinHousehold,
                  onRestore: _restorePersonal,
                );
        },
      ),
    ),
  );
}
