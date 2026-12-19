import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/household/household_settings_page.dart';
import 'package:remember_you/features/household/household_setup_guide.dart';
import 'package:remember_you/features/household/household_workspace.dart';
import 'package:remember_you/sync/household_sync.dart';
import 'package:remember_you/sync/household_token_store.dart';

const _repository = 'example/household-data';

/// A private household repository that accepts [goodToken] only.
({MockClient client, List<String> writes}) _github(String goodToken) {
  final writes = <String>[];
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
        return http.Response('{}', 201);
      }
      return http.Response('{}', 404);
    }
    return http.Response('{}', 404);
  });
  return (client: client, writes: writes);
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
    final github = _github('good-token');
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
    await service.sync(repository: _repository, token: 'good-token', local: []);
  });

  test('the token link fills in a repo-only token with contents access', () {
    expect(householdTokenLink.path, '/settings/personal-access-tokens/new');
    expect(householdTokenLink.queryParameters['contents'], 'write');
    expect(householdTokenLink.queryParameters['expires_in'], '366');
    expect(newHouseholdRepositoryLink.queryParameters['visibility'], 'private');
  });

  testWidgets('a saved token syncs on open without asking', (tester) async {
    final tokens = MemoryHouseholdTokenStore();
    await tokens.write(_repository, 'good-token');
    final github = _github('good-token');
    await _openWorkspace(tester, tokens: tokens, client: github.client);

    expect(find.text('Sync household'), findsNothing);
    expect(github.writes, isNotEmpty);
    expect(await tokens.read(_repository), 'good-token');
    await tester.pumpWidget(const SizedBox());
    await _settle(tester);
  });

  testWidgets('a saved token GitHub refuses is forgotten and asked for again', (
    tester,
  ) async {
    final tokens = MemoryHouseholdTokenStore();
    await tokens.write(_repository, 'expired-token');
    final github = _github('good-token');
    await _openWorkspace(tester, tokens: tokens, client: github.client);

    expect(find.text('Sync household'), findsOneWidget);
    expect(
      find.textContaining('didn’t accept the saved token'),
      findsOneWidget,
    );
    expect(await tokens.read(_repository), isNull);

    await tester.enterText(
      find.byKey(const ValueKey('sync-token')),
      'good-token',
    );
    await tester.tap(find.text('Sync now'));
    await _settle(tester);
    expect(github.writes, isNotEmpty);
    expect(await tokens.read(_repository), 'good-token');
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
}
