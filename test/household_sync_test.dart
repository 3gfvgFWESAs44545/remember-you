import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/sync/household_sync.dart';

SharedEntry item(
  String id, {
  int revision = 1,
  String actor = 'device-a',
  bool deleted = false,
}) => SharedEntry(
  id: id,
  kind: 'shopping',
  revision: revision,
  actor: actor,
  fields: deleted ? null : {'name': id, 'aisle': 'Bakery', 'checked': '0'},
);

http.Response snapshot(List<SharedEntry> entries, String sha) => http.Response(
  jsonEncode({
    'encoding': 'base64',
    'sha': sha,
    'content': base64Encode(
      utf8.encode(
        jsonEncode({
          'version': 1,
          'entries': entries.map((entry) => entry.toJson()).toList(),
        }),
      ),
    ),
  }),
  200,
);

void main() {
  test(
    'tasks and shared wishes sync in a separate file and retain the assignee',
    () async {
      final first = AppDatabase.withExecutor(
        NativeDatabase.memory(),
        isHousehold: true,
      );
      final second = AppDatabase.withExecutor(
        NativeDatabase.memory(),
        isHousehold: true,
      );
      addTearDown(first.close);
      addTearDown(second.close);
      await first.initialize();
      await second.initialize();
      await first.saveRecord(RecordKind.tasks, {
        'title': 'Buy paint',
        'assignedTo': 'Jordan',
        'date': '2027-01-15',
      });
      await first.saveRecord(RecordKind.wishes, {
        'title': 'Shared headphones',
        'addedBy': 'Avery',
        'visibility': 'Household',
      });
      await first.saveRecord(RecordKind.wishes, {
        'title': 'Private idea',
        'visibility': 'Private',
      });
      final files = <String, String>{};
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/user') {
          final login =
              request.headers['authorization'] == 'Bearer jordan-token'
              ? 'Jordan'
              : 'Avery';
          return http.Response(jsonEncode({'login': login}), 200);
        }
        if (path.endsWith('/collaborators')) {
          return http.Response('[{"login":"Avery"},{"login":"Jordan"}]', 200);
        }
        if (!path.contains('/contents/')) {
          return http.Response('{"private":true}', 200);
        }
        if (request.method == 'PUT') {
          files[path] = jsonDecode(request.body)['content'] as String;
          return http.Response('{}', 201);
        }
        final content = files[path];
        if (content == null) return http.Response('{}', 404);
        return http.Response(
          jsonEncode({
            'encoding': 'base64',
            'sha': 'existing',
            'content': content,
          }),
          200,
        );
      });
      addTearDown(client.close);
      final service = GitHubHouseholdSync(client: client);
      for (final (database, token) in [
        (first, 'avery-token'),
        (second, 'jordan-token'),
      ]) {
        await database.syncHousehold(
          service: service,
          repository: 'owner/household-data',
          token: token,
          isOpen: () => true,
          includeOptionalLists: true,
          refreshMembership: true,
        );
      }
      expect(await second.readSetting(householdLoginKey), 'Jordan');
      expect(
        jsonDecode((await second.readSetting(householdMembersKey))!),
        contains('Avery'),
      );
      expect(
        (await second.loadRecords(
          RecordKind.tasks,
        )).single.fields['assignedTo'],
        'Jordan',
      );
      expect(
        (await second.loadRecords(RecordKind.wishes)).single.fields['title'],
        'Shared headphones',
      );
      // Household data, the shared lists and the member list.
      expect(files, hasLength(3));
      final members = files.entries.singleWhere(
        (file) => file.key.endsWith('/remember-you-members.json'),
      );
      expect(jsonDecode(utf8.decode(base64Decode(members.value)))['members'], [
        'Avery',
        'Jordan',
      ]);
      final core = files.entries.singleWhere(
        (file) => file.key.endsWith('/remember-you-household.json'),
      );
      expect(
        utf8.decode(base64Decode(core.value)),
        isNot(contains('Buy paint')),
      );
      final optional = files.entries.singleWhere(
        (file) => file.key.endsWith('/remember-you-optional-lists.json'),
      );
      expect(
        utf8.decode(base64Decode(optional.value)),
        isNot(contains('Private idea')),
      );
    },
  );

  test(
    'household setup creates a private repository with an initial commit',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url, Uri.https('api.github.com', '/user/repos'));
        expect(request.headers['authorization'], 'Bearer fake');
        expect(jsonDecode(request.body), containsPair('private', true));
        expect(jsonDecode(request.body), containsPair('auto_init', true));
        return http.Response(
          '{"private":true,"full_name":"Avery/household-data"}',
          201,
        );
      });
      addTearDown(client.close);
      final service = GitHubHouseholdSync(client: client);
      expect(
        await service.createPrivateRepository(
          name: 'household-data',
          token: 'fake',
        ),
        'avery/household-data',
      );
      await expectLater(
        service.createPrivateRepository(name: 'remember-you', token: 'fake'),
        throwsA(isA<HouseholdSyncException>()),
      );
    },
  );

  test(
    'a failed repository creation does not attach an existing repository',
    () async {
      final client = MockClient((request) async => http.Response('{}', 422));
      addTearDown(client.close);
      await expectLater(
        GitHubHouseholdSync(
          client: client,
        ).createPrivateRepository(name: 'taken', token: 'fake'),
        throwsA(isA<HouseholdSyncException>()),
      );
    },
  );
  test(
    'an older journal recovers the gift date still saved on device',
    () async {
      final database = AppDatabase.withExecutor(
        NativeDatabase.memory(),
        isHousehold: true,
      );
      addTearDown(database.close);
      await database.initialize();
      await database.saveRecord(RecordKind.gifts, {
        'title': 'Board game',
        'visibility': 'Household',
        'occasionOccurrence': '1',
        'occasionDate': '2027-12-25',
      });
      final entry = (await database.loadSharedHousehold()).single;
      final legacyFields = {...entry.fields!}
        ..remove('occasionOccurrence')
        ..remove('occasionDate');
      await database.customStatement(
        'UPDATE household_planning_journal SET entry = ? WHERE id = ?',
        [
          jsonEncode({...entry.toJson(), 'fields': legacyFields}),
          entry.id,
        ],
      );
      await database.writeSetting('sharedFieldsBackfilled', '');

      await database.initialize();
      final repaired = (await database.loadSharedHousehold()).single;
      expect(repaired.id, entry.id);
      expect(repaired.fields, entry.fields);
      expect(repaired.revision, entry.revision + 1);
      await database.initialize();
      expect(
        (await database.loadSharedHousehold()).single.revision,
        repaired.revision,
      );
    },
  );

  test(
    'member lookup checks privacy and reads all collaborator pages',
    () async {
      final calls = <String>[];
      var private = false;
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.host, 'api.github.com');
        expect(request.headers['Authorization'], 'Bearer fixture-token');
        calls.add(request.url.path);
        if (request.url.path == '/repos/owner/household-data') {
          return http.Response(jsonEncode({'private': private}), 200);
        }
        expect(request.url.path, '/repos/owner/household-data/collaborators');
        expect(request.url.queryParameters['per_page'], '100');
        final page = request.url.queryParameters['page'];
        expect(page, anyOf('1', '2'));
        return http.Response(
          jsonEncode([
            if (page == '1')
              for (var index = 1; index <= 100; index++)
                {'login': 'test-member-$index'}
            else
              {'login': 'Fixture-owner', 'role_name': 'admin'},
          ]),
          200,
        );
      });
      addTearDown(client.close);
      final service = GitHubHouseholdSync(client: client);
      Future<List<HouseholdMember>> lookup() => service.listMembers(
        repository: 'owner/household-data',
        token: 'fixture-token',
      );
      await expectLater(lookup(), throwsA(isA<HouseholdSyncException>()));
      expect(calls, ['/repos/owner/household-data']);
      private = true;
      final members = await lookup();
      expect(members.length, 101);
      expect(members.first, (login: 'Fixture-owner', role: 'admin'));
      expect(calls.where((path) => path.endsWith('/collaborators')).length, 2);
    },
  );

  test(
    'private gifts and local-only settings stay out of the merged snapshot',
    () {
      const privateGift = SharedEntry(
        id: 'gift',
        kind: 'gifts',
        revision: 1,
        actor: 'device-a',
        fields: {'title': 'Surprise', 'visibility': 'Private surprise'},
      );
      const settings = SharedEntry(
        id: 'settings',
        kind: 'settings',
        revision: 1,
        actor: 'device-a',
        fields: {'mode': 'personal'},
      );
      expect(() => privateGift.toJson(), throwsStateError);
      expect(
        mergeHouseholdEntries(
          [privateGift, settings],
          [item('Bread')],
        ).single.id,
        'Bread',
      );
    },
  );

  test('a concurrent deletion converges in either merge order', () {
    final keep = item('Bread');
    final remove = item('Bread', actor: 'device-b', deleted: true);
    expect(mergeHouseholdEntries([keep], [remove]).single.fields, isNull);
    expect(mergeHouseholdEntries([remove], [keep]).single.fields, isNull);
  });

  test('a shared gift removal wins over a concurrent edit at any revision', () {
    const removed = SharedEntry(
      id: 'gifts:old-share',
      kind: 'gifts',
      revision: 2,
      actor: 'device-a',
      fields: null,
    );
    const offline = SharedEntry(
      id: 'gifts:old-share',
      kind: 'gifts',
      revision: 6,
      actor: 'device-b',
      fields: {'title': 'Older copy', 'visibility': 'Household'},
    );
    final left = mergeHouseholdEntries([removed], [offline]);
    final right = mergeHouseholdEntries([offline], [removed]);
    expect(left.single, same(removed));
    expect(right.single, same(removed));
    expect(mergeHouseholdEntries(right, [offline]).single.fields, isNull);
  });

  test(
    'sync refuses public repositories before reading or writing data',
    () async {
      final methods = <String>[];
      final sync = GitHubHouseholdSync(
        client: MockClient((request) async {
          methods.add(request.method);
          return http.Response('{"private":false}', 200);
        }),
      );
      await expectLater(
        sync.sync(
          repository: 'owner/household-data',
          token: 'test-token',
          local: [item('Bread')],
        ),
        throwsA(isA<HouseholdSyncException>()),
      );
      expect(methods, ['GET']);
    },
  );

  test('sync refuses the development repository after a rename', () async {
    final sync = GitHubHouseholdSync(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/repos/owner/renamed-source');
        return http.Response('{"private":true,"id":1464170095}', 200);
      }),
    );

    await expectLater(
      sync.sync(
        repository: 'owner/renamed-source',
        token: 'test-token',
        local: [item('Bread')],
      ),
      throwsA(
        isA<HouseholdSyncException>().having(
          (error) => error.toString(),
          'message',
          contains('holds the app source code'),
        ),
      ),
    );
  });

  test(
    'household invitations request write access on a private repository',
    () async {
      final service = GitHubHouseholdSync(
        client: MockClient((request) async {
          if (request.method == 'GET') {
            expect(request.url.path, '/repos/owner/household-data');
            return http.Response('{"private":true}', 200);
          }
          expect(request.method, 'PUT');
          expect(
            request.url.path,
            '/repos/owner/household-data/collaborators/avery',
          );
          expect(jsonDecode(request.body), {'permission': 'push'});
          return http.Response('{}', 201);
        }),
      );
      expect(
        await service.inviteMember(
          repository: 'owner/household-data',
          token: 'fixture-token',
          username: 'avery',
        ),
        isTrue,
      );
    },
  );

  test('household setup accepts GitHub repository and invitation links', () {
    for (final input in [
      ' Avery/Family-Data ',
      'https://github.com/Avery/Family-Data/',
      'https://github.com/Avery/Family-Data/invitations?tracking=1',
    ]) {
      expect(
        GitHubHouseholdSync.repositoryFromAddress(input),
        'avery/family-data',
      );
    }
    for (final input in [
      'https://github.com.example.com/Avery/Family-Data/invitations',
      'https://github.com@other.site/Avery/Family-Data',
      'https://github.com:8443/Avery/Family-Data',
      'http://github.com/Avery/Family-Data',
      'https://github.com/Avery/Family-Data/settings',
      'https://github.com/Avery/%2FFamily-Data',
      'https://github.com/Avery/remember-you/invitations',
    ]) {
      expect(GitHubHouseholdSync.repositoryFromAddress(input), isNull);
    }
  });

  test('sync re-reads a collision and sends both devices’ items', () async {
    final writes = <Map<String, dynamic>>[];
    final readUrls = <Uri>[];
    var reads = 0;
    final sync = GitHubHouseholdSync(
      client: MockClient((request) async {
        expect(request.url.host, 'api.github.com');
        if (request.method == 'PUT') {
          expect(request.url.hasQuery, isFalse);
          writes.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response('{}', writes.length == 1 ? 409 : 200);
        }
        readUrls.add(request.url);
        if (!request.url.path.contains('/contents/')) {
          return http.Response('{"private":true,"archived":false}', 200);
        }
        reads++;
        return reads == 1
            ? snapshot([], 'old')
            : snapshot([item('Milk')], 'new');
      }),
    );
    final merged = await sync.sync(
      repository: 'owner/household-data',
      token: 'test-token',
      local: [item('Bread')],
    );
    expect(merged.map((entry) => entry.id), ['Bread', 'Milk']);
    expect(readUrls, hasLength(3));
    expect(readUrls.every((url) => url.hasQuery), isTrue);
    expect(readUrls.toSet(), hasLength(3));
    expect(writes.map((write) => write['sha']), ['old', 'new']);
    final contents = utf8.decode(
      base64Decode(writes.last['content'] as String),
    );
    expect(contents, contains('Milk'));
    expect(contents, contains('Bread'));
  });

  test(
    'two offline workspaces converge through the repository sync path',
    () async {
      final first = AppDatabase.withExecutor(
        NativeDatabase.memory(),
        isHousehold: true,
      );
      final second = AppDatabase.withExecutor(
        NativeDatabase.memory(),
        isHousehold: true,
      );
      addTearDown(first.close);
      addTearDown(second.close);
      await first.initialize();
      await second.initialize();

      final firstRequest = Completer<void>();
      final continueFirstSync = Completer<void>();
      String? remoteContent;
      var version = 0;
      final client = MockClient((request) async {
        expect(request.url.host, 'api.github.com');
        if (request.url.path == '/repos/owner/household-data') {
          if (!firstRequest.isCompleted) {
            firstRequest.complete();
            await continueFirstSync.future;
          }
          return http.Response('{"private":true,"archived":false}', 200);
        }
        expect(
          request.url.path,
          '/repos/owner/household-data/contents/remember-you-household.json',
        );
        if (request.method == 'GET') {
          if (remoteContent == null) return http.Response('{}', 404);
          return http.Response(
            jsonEncode({
              'encoding': 'base64',
              'sha': 'version-$version',
              'content': remoteContent,
            }),
            200,
          );
        }
        expect(request.method, 'PUT');
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        expect(payload['sha'], version == 0 ? null : 'version-$version');
        final content = payload['content'] as String;
        final decoded = utf8.decode(base64Decode(content));
        expect(decoded, isNot(contains('Private cookbook')));
        expect(decoded, isNot(contains('Private policy')));
        remoteContent = content;
        version++;
        return http.Response('{}', 200);
      });
      addTearDown(client.close);
      final service = GitHubHouseholdSync(client: client);
      Future<void> sync(AppDatabase database) => database.syncHousehold(
        service: service,
        repository: 'owner/household-data',
        token: 'fixture-token',
        isOpen: () => true,
      );

      const incompleteTasks = '[{"title":"Wrap gifts","done":false}]';
      const completedTasks = '[{"title":"Wrap gifts","done":true}]';
      final renewalHistory = jsonEncode([
        {
          'date': '2026-11-25',
          'due': '2026-11-25',
          'nextDue': '2027-11-25',
          'provider': 'Example Cover',
          'cost': '425',
          'reference': 'SAMPLE-456',
          'link': 'https://new.example/policy',
        },
      ]);
      await first.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'date': '2026-12-25',
        'recurrence': 'Yearly',
        'tasks': incompleteTasks,
      });
      final occasion = (await first.loadRecords(RecordKind.occasions)).single;
      await first.saveRecord(RecordKind.gifts, {
        'title': 'Shared biscuit tin',
        'visibility': 'Household',
        'occasion': 'Christmas',
        'occasionId': '${occasion.id}',
        'occasionOccurrence': '0',
        'occasionDate': '2026-12-25',
      });
      await first.saveRecord(RecordKind.gifts, {
        'title': 'Private cookbook',
        'visibility': 'Private surprise',
      });
      await first.saveRecord(RecordKind.renewals, {
        'title': 'Private policy',
        'visibility': 'Private',
      });
      await first.quickAddItem('Milk', 'Fresh');
      await second.quickAddItem('Sourdough', 'Bakery');

      final inProgress = sync(first);
      await Future.any([firstRequest.future, inProgress]);
      try {
        await first.quickAddItem('Tea', 'Drinks');
      } finally {
        continueFirstSync.complete();
      }
      await inProgress;
      expect(
        (await first.loadItems()).map((item) => item.name),
        contains('Tea'),
      );
      await sync(second);
      expect((await second.loadItems()).map((item) => item.name), [
        'Sourdough',
        'Milk',
      ]);

      final received = (await second.loadRecords(RecordKind.occasions)).single;
      final sharedGift = (await second.loadRecords(RecordKind.gifts)).single;
      expect(sharedGift.fields['occasionId'], '${received.id}');
      await second.saveRecord(
        RecordKind.occasions,
        {...received.fields, 'tasks': completedTasks},
        id: received.id,
        expected: received.fields,
      );
      final milk = (await second.loadItems()).singleWhere(
        (item) => item.name == 'Milk',
      );
      await second.setChecked(milk.id, true);
      await second.saveRecord(RecordKind.renewals, {
        'title': 'Car insurance',
        'date': '2027-11-25',
        'recurrence': 'Yearly',
        'visibility': 'Household',
        'history': renewalHistory,
      });
      await sync(second);
      await sync(first);
      await sync(second);

      for (final database in [first, second]) {
        final items = await database.loadItems();
        expect(items.map((item) => item.name).toSet(), {
          'Milk',
          'Sourdough',
          'Tea',
        });
        expect(
          items.singleWhere((item) => item.name == 'Milk').checked,
          isTrue,
        );
        expect(
          (await database.loadRecords(
            RecordKind.occasions,
          )).single.fields['tasks'],
          completedTasks,
        );
        final renewal = (await database.loadRecords(
          RecordKind.renewals,
        )).singleWhere((record) => record.fields['title'] == 'Car insurance');
        expect(renewal.fields['date'], '2027-11-25');
        expect(renewal.fields['history'], renewalHistory);
      }
      expect((await first.loadRecords(RecordKind.gifts)).length, 2);
      expect((await second.loadRecords(RecordKind.gifts)).length, 1);
      expect((await second.loadRecords(RecordKind.renewals)).length, 1);

      final lastChristmas = (await second.loadRecords(
        RecordKind.occasions,
      )).single;
      await second.saveRecord(
        RecordKind.occasions,
        {
          ...lastChristmas.fields,
          'date': '2027-12-25',
          'occasionOccurrence': '1',
          'tasks': incompleteTasks,
        },
        id: lastChristmas.id,
        expected: lastChristmas.fields,
      );
      await second.saveRecord(RecordKind.gifts, {
        'title': 'Shared board game',
        'visibility': 'Household',
        'occasion': 'Christmas',
        'occasionId': '${lastChristmas.id}',
        'occasionOccurrence': '1',
        'occasionDate': '2027-12-25',
      });
      await sync(second);
      await sync(first);

      for (final database in [first, second]) {
        final nextChristmas = (await database.loadRecords(
          RecordKind.occasions,
        )).single;
        expect(nextChristmas.fields['occasionOccurrence'], '1');
        final gifts = await database.loadRecords(RecordKind.gifts);
        expect(
          gifts
              .where((gift) => isCurrentOccasionGift(gift, nextChristmas))
              .map((gift) => gift.fields['title']),
          ['Shared board game'],
        );
        expect(
          gifts
              .singleWhere(
                (gift) => gift.fields['title'] == 'Shared biscuit tin',
              )
              .fields['occasionDate'],
          '2026-12-25',
        );
      }
    },
  );
}
