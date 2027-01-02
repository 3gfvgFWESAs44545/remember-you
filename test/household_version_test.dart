import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/record_fields.dart';
import 'package:remember_you/features/household/household_locked_page.dart';
import 'package:remember_you/features/household/household_settings_page.dart';
import 'package:remember_you/features/household/household_workspace.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/sync/household_sync.dart';
import 'package:remember_you/sync/household_token_store.dart';

const _repository = 'example/household-data';
const _token = 'github_pat_shared';
const _data = 'remember-you-household.json';
const _lists = 'remember-you-optional-lists.json';
const _members = 'remember-you-members.json';
const _versions = 'remember-you-versions.json';

/// A private household repository. Everyone shares one token, whose GitHub
/// account isn't the repository's owner, as when someone joins with a code.
class _GitHub {
  final files = <String, Object?>{};
  final shas = <String, int>{};
  final writes = <String>[];

  /// Runs just before a file is saved, as if another phone got in first.
  void Function(String file)? beforeWrite;

  void put(String file, Object? json) {
    files[file] = json;
    shas[file] = (shas[file] ?? 0) + 1;
  }

  Map<String, dynamic> read(String file) =>
      jsonDecode(jsonEncode(files[file])) as Map<String, dynamic>;

  late final client = MockClient((request) async {
    final path = request.url.path;
    if (path == '/user') return http.Response('{"login":"alex"}', 200);
    if (path == '/repos/$_repository') {
      return http.Response('{"id":1,"private":true,"archived":false}', 200);
    }
    if (path.endsWith('/collaborators')) return http.Response('[]', 200);
    if (!path.contains('/contents/')) return http.Response('{}', 404);
    final file = path.split('/').last;
    if (request.method == 'PUT') {
      beforeWrite?.call(file);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['sha'] != shas[file]?.toString()) {
        return http.Response('{}', 409);
      }
      writes.add(file);
      put(
        file,
        jsonDecode(utf8.decode(base64Decode(body['content'] as String))),
      );
      return http.Response('{}', 200);
    }
    if (!files.containsKey(file)) return http.Response('{}', 404);
    return http.Response(
      jsonEncode({
        'encoding': 'base64',
        'sha': '${shas[file]}',
        'content': base64Encode(utf8.encode(jsonEncode(files[file]))),
      }),
      200,
    );
  });
}

Map<String, Object?> _person(
  String name, {
  Map<String, String> more = const {},
}) => {
  'id': 'people:$name',
  'kind': 'people',
  'revision': 1,
  'actor': 'another-phone',
  'fields': {'title': name, ...more},
};

/// A household last saved by an app on [version], started by Robin.
_GitHub _household(int version, {String? recordedOwner}) => _GitHub()
  ..put(_data, {
    'version': version,
    'entries': [
      _person('Avery', more: {if (version > 2) 'fromTheFuture': 'keep me'}),
    ],
  })
  ..put(_members, {
    'version': 1,
    'members': ['Robin', 'Sam'],
  })
  ..put(_versions, {'version': 1, 'owner': ?recordedOwner, 'members': {}});

Future<AppDatabase> _phone() async {
  final database = AppDatabase.withExecutor(
    NativeDatabase.memory(),
    isHousehold: true,
  );
  await database.initialize();
  return database;
}

Future<void> _sync(
  _GitHub github,
  AppDatabase phone,
  String? name, {
  bool owns = false,
  bool automatic = false,
}) => phone.syncHousehold(
  service: GitHubHouseholdSync(client: github.client),
  repository: _repository,
  token: _token,
  isOpen: () => true,
  includeOptionalLists: true,
  refreshMembership: !automatic,
  memberName: name,
  appVersion: '9.9.9',
  ownsHousehold: owns,
);

Matcher _lockedAt(int version) => throwsA(
  isA<HouseholdVersionException>().having(
    (error) => error.householdVersion,
    'householdVersion',
    version,
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  const newer = householdDataVersion + 1;
  const older = householdDataVersion - 1;

  test('a change to the shared fields needs a new data version', () {
    final shared = [
      for (final MapEntry(:key, :value) in sharedRecordFields.entries)
        '$key: ${(value.toList()..sort()).join(' ')}',
    ]..sort();
    // Changed sharedRecordFields? Raise householdDataVersion, then update
    // both parts of this. Older apps drop fields they don't know.
    expect(householdDataVersion, 5);
    expect(shared, [
      'gifts: birthdayGiftYear cost link notes occasion occasionDate '
          'occasionOccurrence occasionRef person personRef shop status '
          'title visibility',
      'occasions: complete date lead milestone notes occasionArt '
          'occasionOccurrence person personRef phrase planHistory '
          'recurrence reminderStages since starter tasks title tone who '
          'withPerson withPersonRef',
      'people: birthdayTaskHistory birthdayTaskYear birthdayTasks date '
          'giftOccasions group interests member notes relationship '
          'reminderStages title',
      'renewals: complete cost date history lead link notes '
          'occasionOccurrence person personRef planHistory provider '
          'recurrence reference reminderStages stepLeads tasks title '
          'visibility',
      'shopping: aisle checked name notes quantity',
      'tasks: assignedTo complete completedAt date notes occasion person '
          'personRef repeat title',
      'wishes: addedBy link notes title visibility',
    ]);
  });

  test('a phone that is behind leaves newer household data alone', () async {
    final github = _household(newer);
    final before = jsonEncode(github.files[_data]);
    final phone = await _phone();
    addTearDown(phone.close);
    await phone.saveRecord(RecordKind.people, {'title': 'Jordan'});

    // Even the owner's other phone can't take the household back a version.
    await expectLater(
      _sync(github, phone, 'Robin', owns: true),
      _lockedAt(newer),
    );
    expect(jsonEncode(github.files[_data]), before);
    expect(github.writes, isNot(contains(_data)));
    expect(github.writes, isNot(contains(_lists)));
    expect(await phone.readSetting(householdLockedAtKey), '$newer');
    // What was added on this phone is still here, and nothing came down.
    expect(
      (await phone.loadRecords(RecordKind.people)).single.fields['title'],
      'Jordan',
    );
    expect((github.read(_versions)['members'] as Map)['Robin'], {
      'data': householdDataVersion,
      'app': '9.9.9',
    });
  });

  test(
    'a member who is ahead waits, and the owner moves everyone up',
    () async {
      final github = _household(older);
      final before = jsonEncode(github.files[_data]);
      final sam = await _phone();
      final robin = await _phone();
      addTearDown(sam.close);
      addTearDown(robin.close);
      await sam.saveRecord(RecordKind.people, {'title': 'Jordan'});

      await expectLater(_sync(github, sam, 'Sam'), _lockedAt(older));
      expect(jsonEncode(github.files[_data]), before);
      expect(github.writes, isNot(contains(_data)));
      expect(github.read(_versions)['owner'], isNull);

      // Robin is first on the member list, so Robin started the household.
      await _sync(github, robin, 'Robin');
      expect(github.read(_data)['version'], householdDataVersion);
      expect(github.read(_versions)['owner'], 'Robin');

      await _sync(github, sam, 'Sam');
      expect(await sam.readSetting(householdLockedAtKey), isNull);
      expect([
        for (final person in await sam.loadRecords(RecordKind.people))
          person.fields['title'],
      ], unorderedEquals(['Avery', 'Jordan']));
    },
  );

  test('moving up happens even when nothing else changed', () async {
    final github = _household(older)
      ..put(_lists, {'version': older, 'entries': <Object>[]});
    final robin = await _phone();
    addTearDown(robin.close);
    await _sync(github, robin, 'Robin');
    expect(github.read(_data)['version'], householdDataVersion);
    expect(github.read(_lists)['version'], householdDataVersion);
    // A second sync has nothing to save.
    github.writes.clear();
    await _sync(github, robin, 'Robin');
    expect(github.writes, isEmpty);
  });

  test('the recorded owner counts over the member list', () async {
    final github = _household(older, recordedOwner: 'Sam');
    final robin = await _phone();
    final sam = await _phone();
    addTearDown(robin.close);
    addTearDown(sam.close);
    await expectLater(_sync(github, robin, 'Robin'), _lockedAt(older));
    await _sync(github, sam, 'sam');
    expect(github.read(_data)['version'], householdDataVersion);
  });

  test('a save that meets a newer version is turned away', () async {
    final github = _household(householdDataVersion);
    final phone = await _phone();
    addTearDown(phone.close);
    await phone.saveRecord(RecordKind.people, {'title': 'Jordan'});
    // The owner's phone moves up between this phone's read and its save.
    github.beforeWrite = (file) {
      if (file != _data) return;
      github
        ..beforeWrite = null
        ..put(_data, {
          'version': newer,
          'entries': [
            _person('Avery', more: {'fromTheFuture': 'keep me'}),
          ],
        });
    };
    await expectLater(_sync(github, phone, 'Sam'), _lockedAt(newer));
    expect(jsonEncode(github.files[_data]), contains('keep me'));
    expect(jsonEncode(github.files[_data]), isNot(contains('Jordan')));
  });

  test('automatic syncs read the others’ versions and save nothing', () async {
    final github = _household(householdDataVersion);
    final robin = await _phone();
    addTearDown(robin.close);
    await _sync(github, robin, 'Robin');
    github.put(_versions, {
      ...github.read(_versions),
      'members': {
        ...github.read(_versions)['members'] as Map,
        'Sam': {'data': householdDataVersion, 'app': '9.9.8'},
        'Broken': 'not a version',
      },
    });
    github.writes.clear();
    await _sync(github, robin, 'Robin', automatic: true);
    expect(github.writes, isEmpty);
    final members = await robin.loadMemberVersions();
    expect(members.map((it) => (it.name, it.owner, it.thisPhone)), [
      ('Robin', true, true),
      ('Sam', false, false),
    ]);
    expect(members.last.version, (data: householdDataVersion, app: '9.9.8'));
  });

  Future<(MemoryHouseholdTokenStore, AppDatabase)> openHousehold(
    WidgetTester tester,
    _GitHub github,
    String name, {
    AppDatabase? database,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.reset);
    final tokens = MemoryHouseholdTokenStore();
    await tokens.write(_repository, _token);
    await tokens.writeMemberName(_repository, name);
    final phone =
        database ??
        AppDatabase.withExecutor(NativeDatabase.memory(), isHousehold: true);
    await tester.pumpWidget(
      MaterialApp(
        theme: rememberYouTheme(),
        home: HouseholdWorkspace(
          repository: _repository,
          tokenStore: tokens,
          database: phone,
          httpClient: () => github.client,
        ),
      ),
    );
    await _settle(tester);
    return (tokens, phone);
  }

  /// The first sync asks for a name and birthday.
  Future<void> skipAboutYou(WidgetTester tester) async {
    expect(find.text('About you'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await _settle(tester);
  }

  testWidgets('a member who is behind is locked out and told to update', (
    tester,
  ) async {
    await openHousehold(tester, _household(newer), 'Sam');
    expect(find.byType(HouseholdLockedPage), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);
    expect(find.text('Time to update'), findsOneWidget);
    expect(find.text('Get the update'), findsOneWidget);
    expect(find.text('I started this household'), findsNothing);
    await close(tester);
  });

  testWidgets('a member who is ahead is let in once the owner updates', (
    tester,
  ) async {
    final github = _household(older, recordedOwner: 'Robin');
    await openHousehold(tester, github, 'Sam');
    expect(find.text('Your household needs to update'), findsOneWidget);
    expect(find.textContaining('Ask Robin to update'), findsOneWidget);
    expect(find.text('Get the update'), findsNothing);

    // The owner's phone moves the data up.
    github.put(_data, {...github.read(_data), 'version': householdDataVersion});
    await tester.tap(find.byKey(const ValueKey('check-again')));
    await _settle(tester);
    expect(find.byType(HouseholdLockedPage), findsNothing);
    await skipAboutYou(tester);
    expect(find.byType(HomePage), findsOneWidget);
    await close(tester);
  });

  testWidgets('an owner the app does not recognise can say so', (tester) async {
    final github = _household(older);
    final (tokens, _) = await openHousehold(tester, github, 'Robin B');
    await tester.tap(find.byKey(const ValueKey('claim-owner')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, it’s mine'));
    await _settle(tester);
    await skipAboutYou(tester);
    expect(find.byType(HomePage), findsOneWidget);
    expect(github.read(_data)['version'], householdDataVersion);
    expect(github.read(_versions)['owner'], 'Robin B');
    expect(await tokens.readOwner(_repository), isTrue);
    await close(tester);
  });

  testWidgets('a lock closes any household screen that is open', (
    tester,
  ) async {
    final github = _household(householdDataVersion);
    await openHousehold(tester, github, 'Sam');
    await skipAboutYou(tester);
    expect(find.byType(HomePage), findsOneWidget);
    Navigator.of(
      tester.element(find.byType(HomePage)),
    ).push<void>(MaterialPageRoute(builder: (_) => const Text('A list')));
    await _settle(tester);
    expect(find.text('A list'), findsOneWidget);

    // The owner updates while Sam's app is open; the next sync finds out.
    github.put(_data, {...github.read(_data), 'version': newer});
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 61));
    await _settle(tester);
    expect(find.text('A list'), findsNothing);
    expect(find.text('Time to update'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a lock lasts offline, and an app update clears it', (
    tester,
  ) async {
    Future<AppDatabase> lockedAt(int version) async {
      final database = AppDatabase.withExecutor(
        NativeDatabase.memory(),
        isHousehold: true,
      );
      await database.initialize();
      await database.writeSetting(householdLockedAtKey, '$version');
      return database;
    }

    final offline = _GitHub()..files.clear();
    Future<void> open(int version) async {
      final database = await tester.runAsync(() => lockedAt(version));
      await tester.pumpWidget(
        MaterialApp(
          theme: rememberYouTheme(),
          home: HouseholdWorkspace(
            repository: _repository,
            tokenStore: MemoryHouseholdTokenStore(),
            database: database,
            httpClient: () => offline.client,
          ),
        ),
      );
      await _settle(tester);
    }

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.reset);
    await open(newer);
    expect(find.byType(HouseholdLockedPage), findsOneWidget);
    await close(tester);
    await open(householdDataVersion);
    expect(find.byType(HomePage), findsOneWidget);
    await close(tester);
  });

  testWidgets(
    'Household settings tick the members who are on the right version',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 1600);
      addTearDown(tester.view.reset);
      final phone = (await tester.runAsync(_phone))!;
      addTearDown(phone.close);
      await tester.runAsync(() async {
        await phone.writeSetting(householdLoginKey, 'Robin');
        await phone.writeSetting(
          householdVersionsKey,
          jsonEncode({
            'owner': 'Robin',
            'names': ['Jordan', 'Robin', 'Sam', 'Charlie'],
            'members': {
              'Robin': {'data': householdDataVersion, 'app': '1.0.3'},
              'Sam': {'data': householdDataVersion, 'app': '1.0.3'},
              'Jordan': {'data': older, 'app': '1.0.2'},
            },
          }),
        );
      });
      final status = ValueNotifier<HouseholdSyncStatus>((
        lastSynced: null,
        automatic: true,
        syncing: false,
        failed: false,
        tokenSaved: true,
        problem: null,
      ));
      addTearDown(status.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: rememberYouTheme(),
          home: HomePage(
            database: phone,
            householdRepository: _repository,
            syncStatus: status,
            onSync: () async {},
            onStopAutomaticSync: () {},
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('More'));
      await _settle(tester);
      await tester.tap(find.text('Settings'));
      await _settle(tester);
      // A household syncs from its own settings, so there's no backup.
      expect(find.text('Backup'), findsNothing);
      await tester.tap(find.widgetWithText(ListTile, 'Household'));
      await _settle(tester);
      expect(
        find.textContaining('is on data version $householdDataVersion.'),
        findsOneWidget,
      );
      expect(find.text('Robin · owner · you'), findsOneWidget);
      Finder mark(String name, String label) => find.descendant(
        of: find.widgetWithText(ListTile, name),
        matching: find.byWidgetPredicate(
          (it) => it is Icon && it.semanticLabel == label,
        ),
      );
      expect(
        mark('Robin · owner · you', 'On the right version'),
        findsOneWidget,
      );
      expect(mark('Sam', 'On the right version'), findsOneWidget);
      expect(mark('Jordan', 'Needs to update'), findsOneWidget);
      expect(mark('Charlie', 'Not checked yet'), findsOneWidget);
    },
  );
}
