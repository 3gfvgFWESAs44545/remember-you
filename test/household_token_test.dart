import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:flutter/services.dart';
import 'package:remember_you/features/household/household_code_join.dart';
import 'package:remember_you/features/household/household_invite_page.dart';
import 'package:remember_you/features/household/household_owner_setup_page.dart';
import 'package:remember_you/features/household/household_settings_page.dart';
import 'package:remember_you/features/household/household_setup_guide.dart';
import 'package:remember_you/features/household/household_workspace.dart';
import 'package:remember_you/features/onboarding/setup_page.dart';
import 'package:remember_you/sync/household_code.dart';
import 'package:remember_you/sync/household_sync.dart';
import 'package:remember_you/sync/household_token_store.dart';

const _repository = 'example/household-data';

/// A private household repository that accepts [goodToken] only.
({MockClient client, List<String> writes, Map<String, String> files}) _github(
  String goodToken,
) {
  final writes = <String>[];
  final files = <String, String>{};
  final client = MockClient((request) async {
    if (request.headers['authorization'] != 'Bearer $goodToken') {
      return http.Response('{"message":"Bad credentials"}', 401);
    }
    final path = request.url.path;
    if (path == '/user') {
      return http.Response(jsonEncode({'login': 'kayleigh'}), 200);
    }
    if (path == '/repos/$_repository') {
      return http.Response(
        jsonEncode({'id': 1, 'private': true, 'archived': false}),
        200,
      );
    }
    if (path.endsWith('/collaborators')) return http.Response('[]', 200);
    if (path.contains('/contents/')) {
      if (request.method == 'PUT') {
        writes.add(path);
        files[path] = jsonDecode(request.body)['content'] as String;
        return http.Response('{}', 201);
      }
      final content = files[path];
      if (content == null) return http.Response('{}', 404);
      return http.Response(
        jsonEncode({'encoding': 'base64', 'sha': 'abc', 'content': content}),
        200,
      );
    }
    return http.Response('{}', 404);
  });
  return (client: client, writes: writes, files: files);
}

Future<void> _openWorkspace(
  WidgetTester tester, {
  required HouseholdTokenStore tokens,
  required http.Client client,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 900);
  addTearDown(tester.view.reset);
  final database = AppDatabase.withExecutor(
    NativeDatabase.memory(),
    isHousehold: true,
  );
  // The workspace closes its database when it goes away.
  await tester.pumpWidget(
    MaterialApp(
      home: HouseholdWorkspace(
        repository: _repository,
        tokenStore: tokens,
        database: database,
        httpClient: () => client,
      ),
    ),
  );
  await _settle(tester);
}

/// Lets the in-memory database and fake GitHub answer, a step at a time.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  test('GitHub turning a token away is marked as an access problem', () async {
    final github = _github('github_pat_good');
    final service = GitHubHouseholdSync(client: github.client);
    await expectLater(
      service.sync(repository: _repository, token: 'old-token', local: []),
      throwsA(
        isA<HouseholdSyncException>().having(
          (error) => error.accessDenied,
          'accessDenied',
          isTrue,
        ),
      ),
    );
    await service.sync(
      repository: _repository,
      token: 'github_pat_good',
      local: [],
    );
  });

  test('the token link fills in a repo-only token with contents access', () {
    expect(householdTokenLink.path, '/settings/personal-access-tokens/new');
    expect(householdTokenLink.queryParameters['contents'], 'write');
    expect(householdTokenLink.queryParameters['expires_in'], '366');
    expect(newHouseholdRepositoryLink.queryParameters['visibility'], 'private');
  });

  testWidgets('a saved token syncs on open without asking', (tester) async {
    final tokens = MemoryHouseholdTokenStore();
    await tokens.write(_repository, 'github_pat_good');
    final github = _github('github_pat_good');
    await _openWorkspace(tester, tokens: tokens, client: github.client);

    expect(find.text('Sync household'), findsNothing);
    expect(github.writes, isNotEmpty);
    expect(await tokens.read(_repository), 'github_pat_good');
    await tester.pumpWidget(const SizedBox());
    await _settle(tester);
  });

  testWidgets('a saved token GitHub refuses is forgotten and asked for again', (
    tester,
  ) async {
    final tokens = MemoryHouseholdTokenStore();
    await tokens.write(_repository, 'expired-token');
    final github = _github('github_pat_good');
    await _openWorkspace(tester, tokens: tokens, client: github.client);

    expect(find.text('Sync household'), findsOneWidget);
    expect(
      find.textContaining('didn’t accept the saved token'),
      findsOneWidget,
    );
    expect(await tokens.read(_repository), isNull);

    await tester.enterText(
      find.byKey(const ValueKey('sync-token')),
      'github_pat_good',
    );
    await tester.tap(find.text('Sync now'));
    await _settle(tester);
    expect(github.writes, isNotEmpty);
    expect(await tokens.read(_repository), 'github_pat_good');
    await tester.pumpWidget(const SizedBox());
    await _settle(tester);
  });

  testWidgets('household settings show a saved token and can forget it', (
    tester,
  ) async {
    final status = ValueNotifier<HouseholdSyncStatus>((
      lastSynced: DateTime(2026, 12, 19, 18),
      automatic: true,
      syncing: false,
      failed: false,
      tokenSaved: true,
      problem: null,
    ));
    addTearDown(status.dispose);
    var forgotten = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: HouseholdSettingsPage(
          repository: _repository,
          status: status,
          onSync: () {},
          onStopAutomaticSync: () {},
          onForgetToken: () => forgotten++,
        ),
      ),
    );
    expect(find.text('GitHub token saved'), findsOneWidget);
    await tester.ensureVisible(find.text('Forget'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forget'));
    expect(forgotten, 1);
  });

  test('a household code round-trips and never carries a classic token', () {
    const token = 'github_pat_11ABCDEF_example';
    final code = encodeHouseholdCode('Example/Household-Data', token);
    expect(code, startsWith(householdCodePrefix));
    final message = householdCodeMessage(code);
    expect(decodeHouseholdCode(message), (
      repository: 'example/household-data',
      token: token,
    ));
    expect(
      decodeHouseholdCode(encodeHouseholdCode(_repository, 'ghp_classic')),
      isNull,
    );
    expect(decodeHouseholdCode('$householdCodePrefix!!!'), isNull);
    expect(householdRepositoryFrom(message), 'example/household-data');
    expect(householdRepositoryFrom('owner/plans'), 'owner/plans');
  });

  test('someone who joined with a code goes by their own name', () async {
    final github = _github('github_pat_shared');
    final service = GitHubHouseholdSync(client: github.client);
    final owner = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: true,
    );
    final partner = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: true,
    );
    addTearDown(owner.close);
    addTearDown(partner.close);
    await owner.initialize();
    await partner.initialize();
    for (final (database, name) in [(owner, null), (partner, 'Sam')]) {
      await database.syncHousehold(
        service: service,
        repository: _repository,
        token: 'github_pat_shared',
        isOpen: () => true,
        refreshMembership: true,
        memberName: name,
      );
    }
    expect(await owner.readSetting(householdLoginKey), 'kayleigh');
    expect(await partner.readSetting(householdLoginKey), 'Sam');
    expect(
      jsonDecode((await partner.readSetting(householdMembersKey))!),
      containsAll(['kayleigh', 'Sam']),
    );
  });

  testWidgets('pasting a household code asks for a name and saves the token', (
    tester,
  ) async {
    final tokens = MemoryHouseholdTokenStore();
    final message = householdCodeMessage(
      encodeHouseholdCode(_repository, 'github_pat_shared'),
    );
    String? joined;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => joined = await joinFromHouseholdText(
              context,
              message,
              tokens: tokens,
            ),
            child: const Text('Join'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to the household'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('member-name')), 'Sam');
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await tester.pumpAndSettle();
    expect(joined, _repository);
    expect(await tokens.read(_repository), 'github_pat_shared');
    expect(await tokens.readMemberName(_repository), 'Sam');
  });

  testWidgets('the invite page copies a code with the saved repo-only token', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.reset);
    final tokens = MemoryHouseholdTokenStore();
    await tokens.write(_repository, 'github_pat_shared');
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HouseholdInvitePage(repository: _repository, tokenStore: tokens),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('share-household-code')));
    await tester.pumpAndSettle();
    expect(decodeHouseholdCode(copied!), (
      repository: _repository,
      token: 'github_pat_shared',
    ));
  });

  testWidgets('a classic token is never put in a code', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.reset);
    final tokens = MemoryHouseholdTokenStore();
    await tokens.write(_repository, 'ghp_classic');
    final github = _github('github_pat_new');
    await tester.pumpWidget(
      MaterialApp(
        home: HouseholdInvitePage(
          repository: _repository,
          tokenStore: tokens,
          httpClient: () => github.client,
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('share-household-code')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('can reach more than this household'),
      findsWidgets,
    );
    await tester.enterText(find.byKey(const ValueKey('code-token')), 'ghp_x');
    await tester.tap(find.text('Use this token'));
    await tester.pumpAndSettle();
    expect(find.textContaining('starts with github_pat_'), findsOneWidget);
    expect(await tokens.read(_repository), 'ghp_classic');
  });

  testWidgets('the invite page shows the household code as a QR', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.reset);
    final tokens = MemoryHouseholdTokenStore();
    await tokens.write(_repository, 'github_pat_shared');
    await tester.pumpWidget(
      MaterialApp(
        home: HouseholdInvitePage(repository: _repository, tokenStore: tokens),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('show-household-qr')));
    await tester.pumpAndSettle();
    expect(find.text('Scan to join'), findsOneWidget);
    expect(find.byKey(const ValueKey('household-qr')), findsOneWidget);
  });

  testWidgets('first run offers to join a household or set up alone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: SetupPage(
          onFinish: (_, _, _) async {},
          onJoinHousehold: (_) async {},
          onRestore: (_) async {},
        ),
      ),
    );
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Scan their household code'), findsOneWidget);
    expect(find.text('No, set up on my own'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('paste-household-code')));
    await tester.pumpAndSettle();
    expect(find.text('Joining someone?'), findsOneWidget);
    expect(find.byKey(const ValueKey('start-household')), findsOneWidget);
    // Only a household code joins from here.
    await tester.enterText(find.byType(TextFormField), _repository);
    await tester.tap(find.byKey(const ValueKey('join-with-code')));
    await tester.pumpAndSettle();
    expect(find.text('Paste the whole message or code they sent.'), findsOne);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('starting a household goes one step at a time', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.reset);
    final tokens = MemoryHouseholdTokenStore();
    final github = _github('github_pat_good');
    StartedHousehold? started;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => started = await startHousehold(
                context,
                tokens: tokens,
                httpClient: () => github.client,
              ),
              child: const Text('Begin'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Begin'));
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('owner-next'));
    for (final title in [
      'Start a household',
      'Sign in to GitHub',
      'Make a private repository',
    ]) {
      expect(find.text(title), findsOne);
      await tester.tap(next);
      await tester.pumpAndSettle();
    }
    expect(find.text('What’s its address?'), findsOne);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(
      find.text('Enter it like your-name/remember-you-household.'),
      findsOne,
    );
    await tester.enterText(
      find.byKey(const ValueKey('owner-address')),
      'https://github.com/$_repository',
    );
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Make a token for it'), findsOne);
    expect(find.textContaining('pick household-data'), findsOne);
    await tester.tap(next);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('owner-token')),
      'github_pat_wrong',
    );
    await tester.enterText(find.byKey(const ValueKey('owner-name')), 'Kay');
    await tester.tap(next);
    await _settle(tester);
    expect(find.byKey(const ValueKey('owner-error')), findsOne);
    expect(await tokens.read(_repository), isNull);

    await tester.enterText(
      find.byKey(const ValueKey('owner-token')),
      'github_pat_good',
    );
    await tester.tap(next);
    await _settle(tester);
    expect(find.text('Your household is ready'), findsOne);
    expect(await tokens.read(_repository), 'github_pat_good');
    expect(await tokens.readMemberName(_repository), 'Kay');
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(started, (repository: _repository, token: 'github_pat_good'));
  });

  test('an empty repository gets a README so it can be saved to', () async {
    final requests = <String>[];
    var readmeWorks = true;
    final client = MockClient((request) async {
      requests.add('${request.method} ${request.url.path}');
      if (request.url.path == '/repos/$_repository') {
        return http.Response(jsonEncode({'id': 1, 'private': true}), 200);
      }
      if (request.url.path.endsWith('/commits')) {
        return http.Response('{"message":"Git Repository is empty."}', 409);
      }
      return http.Response('{}', readmeWorks ? 201 : 404);
    });
    final service = GitHubHouseholdSync(client: client);
    await service.checkAccess(repository: _repository, token: 'github_pat_x');
    expect(requests.last, 'PUT /repos/$_repository/contents/README.md');

    readmeWorks = false;
    await expectLater(
      service.checkAccess(repository: _repository, token: 'github_pat_x'),
      throwsA(
        isA<HouseholdSyncException>().having(
          (error) => error.message,
          'message',
          contains('Add a README'),
        ),
      ),
    );
  });

  testWidgets('the cloud on Home syncs and shows what went wrong', (
    tester,
  ) async {
    final tokens = MemoryHouseholdTokenStore();
    await tokens.write(_repository, 'github_pat_good');
    final client = MockClient((request) async {
      if (request.url.path == '/repos/$_repository') {
        return http.Response(jsonEncode({'id': 1, 'private': true}), 200);
      }
      if (request.url.path.endsWith('/collaborators')) {
        return http.Response('[]', 200);
      }
      return http.Response('{}', 500);
    });
    await _openWorkspace(tester, tokens: tokens, client: client);
    expect(find.text(_repository), findsNothing);
    expect(find.byTooltip('Sync problem'), findsOne);

    await tester.tap(find.byKey(const ValueKey('home-sync')));
    await _settle(tester);
    expect(find.text('Couldn’t sync'), findsOne);
    expect(find.textContaining('Your changes are safe'), findsOne);
    expect(find.text('Try again'), findsOne);
    await tester.pumpWidget(const SizedBox());
    await _settle(tester);
  });
}
