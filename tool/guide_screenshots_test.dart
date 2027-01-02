// Takes the screenshots in the README and the guides, with made-up people and
// plans, and saves them in docs/screenshots. Not part of the test suite: run
// with
//   flutter test --update-goldens tool/guide_screenshots_test.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/date_style.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/palette.dart';
import 'package:remember_you/app/project_links.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/data/record_fields.dart';
import 'package:remember_you/features/backup/backup_page.dart';
import 'package:remember_you/features/backup/backup_platform.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/household/household_locked_page.dart';
import 'package:remember_you/features/household/household_settings_page.dart';
import 'package:remember_you/features/occasions/planning_page.dart';
import 'package:remember_you/features/people/people_page.dart';
import 'package:remember_you/features/settings/about_page.dart';
import 'package:remember_you/features/settings/help_pages.dart';
import 'package:remember_you/features/updates/app_updates.dart';
import 'package:remember_you/features/updates/updates_page.dart';

const _version = '1.0.4';
const _emoji = 'Noto Color Emoji';
const _symbols = 'Symbols';
const HouseholdSyncStatus _synced = (
  lastSynced: null,
  automatic: true,
  syncing: false,
  failed: false,
  tokenSaved: true,
  problem: null,
);

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
    );
  }
  await loader.load();
}

/// The app's theme, with the symbols a phone would fill in from its own fonts.
ThemeData _theme() {
  final theme = rememberYouThemeFor(palette);
  const fallback = [_symbols, _emoji];
  return theme.copyWith(
    listTileTheme: theme.listTileTheme.copyWith(
      subtitleTextStyle: theme.listTileTheme.subtitleTextStyle?.copyWith(
        fontFamilyFallback: fallback,
      ),
    ),
    textTheme: theme.textTheme.apply(fontFamilyFallback: fallback),
    primaryTextTheme: theme.primaryTextTheme.apply(
      fontFamilyFallback: fallback,
    ),
  );
}

Widget _app(Widget home) => MaterialApp(
  key: UniqueKey(),
  debugShowCheckedModeBanner: false,
  locale: dateLocale,
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  supportedLocales: const [Locale('en', 'GB'), Locale('en', 'US')],
  theme: _theme(),
  home: home,
);

/// Answers as GitHub's releases would, with one newer build.
class _Updater extends AppUpdater {
  _Updater()
    : super(
        httpClient: () => MockClient(
          (_) async => http.Response(
            jsonEncode([
              {
                'tag_name': 'v1.0.5',
                'draft': false,
                'prerelease': false,
                'assets': [
                  {
                    'name': 'remember-you-1.0.5.apk',
                    'state': 'uploaded',
                    'size': 1000,
                    'digest': 'sha256:sample',
                    'browser_download_url':
                        '$projectPage/releases/download/v1.0.5/remember-you-1.0.5.apk',
                  },
                ],
              },
            ]),
            200,
          ),
        ),
      );

  @override
  Future<String> installedVersion() async => _version;
}

void main() {
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT']!;
    await _font('Plus Jakarta Sans', [
      for (final weight in [400, 500, 600, 700, 800])
        'assets/fonts/PlusJakartaSans-$weight.ttf',
    ]);
    await _font('Instrument Serif', [
      'assets/fonts/InstrumentSerif-Regular.ttf',
    ]);
    await _font('MaterialIcons', [
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
    await _font(_symbols, ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf']);
    await _font(_emoji, ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']);
  });

  void usePhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(720, 1600);
    // As wide as a Pixel's screen.
    tester.view.devicePixelRatio = 1.75;
    addTearDown(tester.view.reset);
  }

  Future<AppDatabase> open(
    WidgetTester tester, {
    bool household = false,
    bool sample = true,
  }) async {
    final database = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: household,
    );
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      if (!sample) return;
      await database.addDummyData();
      // Due this year all year round, so the costs add up to something.
      final insurance = (await database.loadRecords(
        RecordKind.renewals,
      )).firstWhere((record) => record.fields['title'] == 'Car insurance');
      final today = DateTime.now();
      final soon = DateTime(today.year, today.month, today.day + 8);
      await database.saveRecord(RecordKind.renewals, {
        ...insurance.fields,
        'date': dateValue(
          soon.year == today.year ? soon : DateTime(today.year, 12, 31),
        ),
      }, id: insurance.id);
    });
    return database;
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    // Pictures and saved settings load outside the test's own clock.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../docs/screenshots/$name.png'),
    );
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Opens [page] from another screen, so it has its back button.
  Future<void> openPage(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(_app(const SizedBox()));
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push<void>(MaterialPageRoute(builder: (_) => page)),
    );
    await tester.pumpAndSettle();
  }

  Finder tab(String name) => find.text(name).last;

  /// Opens a list from the More tab.
  Future<void> openList(WidgetTester tester, String name) async {
    await tester.tap(tab('More'));
    await tester.pumpAndSettle();
    await tap(tester, find.text(name).first);
  }

  for (final dark in [false, true]) {
    final folder = dark ? 'dark/' : '';
    testWidgets('main screens, ${dark ? 'dark' : 'light'}', (tester) async {
      usePhone(tester);
      palette = buildPalette(dark: dark);
      addTearDown(() => palette = buildPalette(dark: false));
      final database = await open(tester);
      await tester.pumpWidget(_app(HomePage(database: database)));
      await shoot(tester, '${folder}home');

      await tester.tap(tab('Occasions'));
      await shoot(tester, '${folder}occasions');
      await tap(tester, find.text('Family dinner'));
      await shoot(tester, '${folder}occasion-plan');

      await tester.tap(tab('People'));
      await shoot(tester, '${folder}people');

      await openList(tester, 'Gift ideas');
      await shoot(tester, '${folder}gift-idea');
      await openList(tester, 'Shopping');
      await shoot(tester, '${folder}shopping');
      // The first item, which opens a panel of its own.
      await tap(tester, find.text('Milk × 2'));
      await shoot(tester, '${folder}shopping-item');
      if (!dark) {
        await tap(tester, find.byTooltip('Options for Milk'));
        await shoot(tester, 'item-options');
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
      }
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();
      await openList(tester, 'Shopping');
      await tap(tester, find.byTooltip('Shopping options'));
      await shoot(tester, '${folder}list-options');
      if (!dark) {
        await tap(tester, find.text('Send a copy'));
        await shoot(tester, 'send-list');
      }
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();
      if (!dark) {
        await tester.scrollUntilVisible(
          find.textContaining('Collected'),
          300,
          scrollable: find.byType(Scrollable).last,
        );
        await shoot(tester, 'shopping-frozen');
      }
      await openList(tester, 'Life Admin');
      await shoot(tester, '${folder}life-admin');
      if (dark) return;

      await openList(tester, 'Tasks');
      await shoot(tester, 'task-list');
      await tap(tester, find.text('Book a boiler service'));
      await tap(tester, find.byTooltip(RegExp('^Edit ')).hitTestable());
      await shoot(tester, 'task-edit');
      await tap(tester, find.text('Cancel'));
      await openList(tester, 'Wish List');
      await shoot(tester, 'wish-list');
      await openList(tester, 'Recommendations');
      await shoot(tester, 'recommendations');
    });
  }

  testWidgets('something happening today', (tester) async {
    usePhone(tester);
    final database = await open(tester);
    await tester.runAsync(() async {
      final dinner = (await database.loadRecords(
        RecordKind.occasions,
      )).firstWhere((record) => record.fields['title'] == 'Family dinner');
      await database.saveRecord(RecordKind.occasions, {
        ...dinner.fields,
        'date': dateValue(DateTime.now()),
      }, id: dinner.id);
    });
    await tester.pumpWidget(_app(HomePage(database: database)));
    await shoot(tester, 'home-today');
  });

  testWidgets('a year that’s gone', (tester) async {
    usePhone(tester);
    final database = await open(tester);
    final lastYear = DateTime(DateTime.now().year - 1, 12, 25);
    await tester.runAsync(() async {
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'date': dateValue(OccasionPreset.christmas.nextDate(DateTime.now())),
        'recurrence': 'Yearly',
        'occasionOccurrence': '1',
        'planHistory': writePlanHistory(const [], (
          order: 0,
          date: dateValue(lastYear),
          tasks: [
            planTask('Post the cards', done: true),
            planTask('Order the turkey', done: true),
            planTask('Buy spare batteries'),
          ],
          notes: 'Order the turkey earlier. Everyone loved the paper hats.',
        )),
      });
      final christmas = (await database.loadRecords(
        RecordKind.occasions,
      )).firstWhere((record) => record.fields['title'] == 'Christmas').id;
      for (final (person, gift, status) in [
        ('Emma Reed', 'Pottery tools', 'Given'),
        ('James Reed', 'Pasta maker', 'Bought'),
      ]) {
        await database.saveRecord(RecordKind.gifts, {
          'title': gift,
          'person': person,
          'occasion': 'Christmas',
          'occasionId': '$christmas',
          'occasionDate': dateValue(lastYear),
          'occasionOccurrence': '0',
          'status': status,
          'visibility': 'Private surprise',
        });
      }
    });
    await tester.pumpWidget(_app(HomePage(database: database)));
    await tester.pumpAndSettle();
    await tester.tap(tab('Occasions'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Christmas'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tap(tester, find.text('Christmas'));
    await tap(tester, find.byTooltip('Options for Christmas'));
    await tester.tap(find.text('Past years'));
    await shoot(tester, 'history');
  });

  testWidgets('adding a gift', (tester) async {
    usePhone(tester);
    final database = await open(tester);
    await tester.pumpWidget(_app(HomePage(database: database)));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    await shoot(tester, 'add');
    await tap(tester, find.text('A gift'));
    await tester.enterText(
      find.byType(TextField).first,
      'Personalised recipe book',
    );
    await shoot(tester, 'gift-wizard');
    await tap(tester, find.text('Continue'));
    await tap(tester, find.text('Emma'));
    await shoot(tester, 'gift-recipient');
    await tap(tester, find.text('Continue'));
    await tester.scrollUntilVisible(
      find.text('Add more details'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tap(tester, find.text('Add more details'));
    final fields = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '24.00');
    await tester.enterText(fields.at(1), 'The Paper Finch');
    await shoot(tester, 'gift-details');
  });

  testWidgets('household lists', (tester) async {
    usePhone(tester);
    final personal = await open(tester, sample: false);
    final database = await open(tester, household: true, sample: false);
    String day(int days) =>
        dateValue(DateUtils.addDaysToDate(DateTime.now(), days));
    await tester.runAsync(() async {
      for (final list in AppList.optional) {
        await database.writeSetting(list.setting, list.settingFor(true));
      }
      await database.writeSetting(householdLoginKey, 'Robin');
      await database.writeSetting(
        householdMembersKey,
        jsonEncode(['Robin', 'Sam', 'Jordan']),
      );
      for (final (title, days, who) in [
        ('Pick up dinner supplies', 1, 'Sam'),
        ('Put up the outdoor lights', 3, 'Jordan'),
        ('Book the boiler service', 6, 'Robin'),
      ]) {
        await database.saveRecord(RecordKind.tasks, {
          'title': title,
          'date': day(days),
          'assignedTo': who,
          'complete': 'no',
          'visibility': 'Household',
        });
      }
      for (final (title, owner, notes) in [
        ('Pottery workshop', 'Sam', 'A weekend class would be lovely.'),
        ('Walking boots', 'Jordan', 'Size 8, for muddy paths.'),
        ('Reading lamp', 'Robin', 'A small one for the bedside.'),
      ]) {
        await database.saveRecord(RecordKind.wishes, {
          'title': title,
          'link': '',
          'notes': notes,
          'addedBy': owner,
          'visibility': 'Household',
        });
      }
    });
    await tester.pumpWidget(
      _app(
        HomePage(
          database: database,
          notificationSettingsDatabase: personal,
          householdRepository: 'robin-sample/remember-you-household',
          syncStatus: ValueNotifier(_synced),
          onSync: () async {},
          onStopAutomaticSync: () {},
          onLeaveHousehold: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openList(tester, 'Tasks');
    await shoot(tester, 'household-tasks');
    await openList(tester, 'Wish List');
    await shoot(tester, 'household-wishes');
  });

  testWidgets('versions in a household', (tester) async {
    usePhone(tester);
    final database = await open(tester, household: true, sample: false);
    await tester.runAsync(() async {
      await database.writeSetting(householdLoginKey, 'Robin');
      await database.writeSetting(
        householdVersionsKey,
        jsonEncode({
          'owner': 'Robin',
          'names': ['Robin', 'Sam', 'Jordan'],
          'members': {
            'Robin': {'data': householdDataVersion, 'app': _version},
            'Sam': {'data': householdDataVersion, 'app': _version},
            'Jordan': {'data': householdDataVersion - 1, 'app': '1.0.2'},
          },
        }),
      );
    });
    await openPage(
      tester,
      HouseholdSettingsPage(
        repository: 'robin-sample/remember-you-household',
        status: ValueNotifier(_synced),
        onSync: () {},
        onStopAutomaticSync: () {},
        onForgetToken: () {},
        household: database,
      ),
    );
    await shoot(tester, 'household-settings');
    await tester.pumpWidget(
      _app(
        HouseholdLockedPage(
          householdVersion: householdDataVersion + 1,
          owner: 'Robin',
          status: ValueNotifier(_synced),
          onCheckAgain: () {},
          onLeave: () {},
          onClaimOwner: () {},
        ),
      ),
    );
    await shoot(tester, 'household-locked');
  });

  testWidgets('household members', (tester) async {
    usePhone(tester);
    final robin = await open(tester, household: true, sample: false);
    final alex = await open(tester, household: true, sample: false);
    final today = DateTime.now();
    String soon(int days, int year) {
      final date = DateTime(today.year, today.month, today.day + days);
      return dateValue(DateTime(year, date.month, date.day));
    }

    Future<void> sync() async {
      await alex.applySharedHousehold(await robin.loadSharedHousehold());
      await robin.applySharedHousehold(await alex.loadSharedHousehold());
    }

    late int me;
    late int partner;
    await tester.runAsync(() async {
      await robin.writeSetting(householdLoginKey, 'Robin');
      await alex.writeSetting(householdLoginKey, 'Alex');
      await robin.saveMyself({
        'title': 'Robin',
        'date': soon(40, 1990),
        'interests': 'Baking and long walks',
      });
      for (final (name, group, days) in [
        ('Alex', 'Partner', 12),
        ('Emma Reed', 'Family', 25),
        ('Sam Patel', 'Friend', 60),
      ]) {
        await robin.saveRecord(RecordKind.people, {
          'title': name,
          'group': group,
          'date': soon(days, 1991),
          'giftOccasions': 'birthday,christmas',
        });
      }
      await sync();
    });
    // Alex joins, and is already on the list.
    await tester.pumpWidget(
      _app(HomePage(database: alex, householdRepository: 'sample/household')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-about-you')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('about-you-interests')),
      'Stargazing, vinyl and strong coffee',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await shoot(tester, 'about-you');
    await tap(tester, find.text('Save'));
    await tester.runAsync(() async {
      me = (await alex.loadMyself())!.id;
      for (final (title, notes) in [
        ('Coffee grinder', 'A hand one, for camping'),
        ('Beginner’s star atlas', ''),
      ]) {
        await alex.saveRecord(RecordKind.wishes, {
          'title': title,
          'notes': notes,
          'visibility': 'Household',
          'addedBy': 'Alex',
        });
      }
      await sync();
      partner = (await robin.loadRecords(
        RecordKind.people,
      )).firstWhere((person) => person.fields['title'] == 'Alex').id;
      await robin.saveRecord(RecordKind.gifts, {
        'title': 'Coffee grinder',
        'person': 'Alex',
        'personId': '$partner',
        'status': 'Idea',
        'visibility': 'Private surprise',
      });
    });
    await openPage(tester, PersonPage(database: alex, personId: me));
    await shoot(tester, 'your-page');
    await openPage(tester, PersonPage(database: robin, personId: partner));
    await shoot(tester, 'member-ideas');
    late int christmas;
    await tester.runAsync(() async {
      await robin.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'occasionArt': 'christmas',
        'date': '${DateTime.now().year + 1}-12-25',
        'recurrence': 'Yearly',
      });
      christmas = (await robin.loadRecords(RecordKind.occasions)).single.id;
    });
    await openPage(
      tester,
      PlanningPage(
        database: robin,
        kind: RecordKind.occasions,
        title: 'Occasions',
        icon: Icons.event_outlined,
        tint: paper,
        openOccasionId: christmas,
      ),
    );
    await shoot(tester, 'occasion-wish-list');
  });

  testWidgets('settings', (tester) async {
    usePhone(tester);
    final database = await open(tester);
    await tester.pumpWidget(_app(HomePage(database: database)));
    await tester.pumpAndSettle();
    await tester.tap(tab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await shoot(tester, 'settings');
    await tap(tester, find.text('Notifications'));
    await shoot(tester, 'notifications');
    await openPage(
      tester,
      AboutRememberYouPage(version: Future.value(_version)),
    );
    await shoot(tester, 'about');
    await openPage(tester, HelpPage(version: Future.value(_version)));
    await shoot(tester, 'help');

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await openPage(
        tester,
        UpdatesPage(settings: database, updater: _Updater()),
      );
      await shoot(tester, 'updates');

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        backupChannel,
        (call) async => call.method == 'scheduleStatus'
            ? {
                'days': 1,
                'lastSavedMs': DateUtils.dateOnly(
                  DateTime.now(),
                ).add(const Duration(hours: 3)).millisecondsSinceEpoch,
                'failed': false,
              }
            : null,
      );
      await openPage(tester, BackupPage(database: database));
      await shoot(tester, 'backup-android');
      messenger.setMockMethodCallHandler(backupChannel, null);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
