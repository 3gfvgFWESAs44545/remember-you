import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/sync/household_sync.dart';

/// A GitHub stand-in that keeps the household files in memory.
GitHubHouseholdSync fakeGitHub() {
  final files = <String, String>{};
  var version = 0;
  final client = MockClient((request) async {
    final path = request.url.path;
    if (path == '/user') return http.Response('{"login":"Avery"}', 200);
    if (path.endsWith('/collaborators')) return http.Response('[]', 200);
    if (!path.contains('/contents/')) {
      return http.Response('{"private":true}', 200);
    }
    if (request.method == 'PUT') {
      files[path] = jsonDecode(request.body)['content'] as String;
      version++;
      return http.Response('{}', 201);
    }
    final content = files[path];
    if (content == null) return http.Response('{}', 404);
    return http.Response(
      jsonEncode({
        'encoding': 'base64',
        'sha': 'v$version',
        'content': content,
      }),
      200,
    );
  });
  addTearDown(client.close);
  return GitHubHouseholdSync(client: client);
}

Future<AppDatabase> household() async {
  final database = AppDatabase.withExecutor(
    NativeDatabase.memory(),
    isHousehold: true,
  );
  addTearDown(database.close);
  await database.initialize();
  return database;
}

void main() {
  test('another member\'s edit keeps fields that were added later', () async {
    final service = fakeGitHub();
    final first = await household();
    final second = await household();
    Future<void> sync(AppDatabase database) => database.syncHousehold(
      service: service,
      repository: 'owner/household-data',
      token: 'token',
      isOpen: () => true,
      includeOptionalLists: true,
    );

    await first.saveRecord(RecordKind.people, {
      'title': 'Sam',
      'date': '1990-03-04',
      'group': 'Family',
    });
    final sam = (await first.loadRecords(RecordKind.people)).single;
    await first.saveRecord(RecordKind.occasions, {
      'title': 'Christmas',
      'date': '2027-12-25',
      'recurrence': 'Yearly',
      'occasionArt': 'christmas',
    });
    await first.saveRecord(RecordKind.tasks, {
      'title': 'Put the bins out',
      'date': '2027-01-05',
      'repeat': 'weekly',
      'notes': 'Green bin',
      'person': 'Sam',
      'personId': '${sam.id}',
      // Stays on this phone: it holds this phone's number for Sam.
      'autoGift': '${sam.id}:birthday:2027-03-04',
    });
    await sync(first);
    await sync(second);

    final secondTask = (await second.loadRecords(RecordKind.tasks)).single;
    final secondSam = (await second.loadRecords(RecordKind.people)).single;
    expect(secondTask.fields['repeat'], 'weekly');
    expect(secondTask.fields['notes'], 'Green bin');
    expect(secondTask.fields['personId'], '${secondSam.id}');
    expect(secondTask.fields.containsKey('autoGift'), isFalse);
    expect(secondSam.fields['group'], 'Family');
    expect(
      (await second.loadRecords(
        RecordKind.occasions,
      )).single.fields['occasionArt'],
      'christmas',
    );

    for (final kind in [RecordKind.occasions, RecordKind.tasks]) {
      final record = (await second.loadRecords(kind)).single;
      await second.saveRecord(kind, {
        ...record.fields,
        'title': '${record.fields['title']} (edited)',
      }, id: record.id);
    }
    await sync(second);
    await sync(first);

    final task = (await first.loadRecords(RecordKind.tasks)).single;
    expect(task.fields['title'], 'Put the bins out (edited)');
    expect(task.fields['repeat'], 'weekly');
    expect(task.fields['notes'], 'Green bin');
    expect(task.fields['personId'], '${sam.id}');
    expect(task.fields['autoGift'], '${sam.id}:birthday:2027-03-04');
    final occasion = (await first.loadRecords(RecordKind.occasions)).single;
    expect(occasion.fields['title'], 'Christmas (edited)');
    expect(occasion.fields['occasionArt'], 'christmas');
  });

  test('settings saved as records by older builds move to their table', () async {
    // How a database written by an older build looks before it opens.
    final database = AppDatabase.withExecutor(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute('''
            CREATE TABLE household_records (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              kind TEXT NOT NULL,
              fields TEXT NOT NULL
            )
          ''');
          for (final (kind, fields) in [
            ('settings', {'mode': 'personal'}),
            ('settings', {'themeShade': 'dark', 'americanDates': 'yes'}),
            ('people', {'title': 'Sam'}),
            ('settings', {'mode': 'household'}),
          ]) {
            raw.execute(
              'INSERT INTO household_records (kind, fields) VALUES (?, ?)',
              [kind, jsonEncode(fields)],
            );
          }
        },
      ),
    );
    addTearDown(database.close);
    await database.initialize();

    expect(await database.readSettings(), {
      'mode': 'personal',
      'themeShade': 'dark',
      'americanDates': 'yes',
    });
    expect(await database.loadRecords(RecordKind.people), hasLength(1));
    final left = await database
        .customSelect(
          "SELECT COUNT(*) AS count FROM household_records WHERE kind = 'settings'",
        )
        .getSingle();
    expect(left.read<int>('count'), 0);
  });

  test('a backup carries your settings but not this phone\'s', () async {
    final source = AppDatabase.withExecutor(NativeDatabase.memory());
    final target = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(source.close);
    addTearDown(target.close);
    await source.initialize();
    await target.initialize();
    await source.saveRecord(RecordKind.people, {'title': 'Sam'});
    final sam = (await source.loadRecords(RecordKind.people)).single;
    for (final (key, value) in [
      ('themeShade', 'dark'),
      ('navigationLayout', '["home","people"]'),
      ('shoppingAisles', '[{"name":"Bakery","hidden":true}]'),
      ('tasksAllowRepeats', 'yes'),
      ('peopleSkippedGiftTasks', '${sam.id}:birthday:2027-03-04'),
      ('tasksOrder', '["${sam.id}"]'),
      ('shoppingOrder', '["bread","milk"]'),
      ('activeHousehold', 'owner/house'),
      ('taskAssignmentNotice.4', 'avery'),
      ('lastPersonalBackupSavedAt', '2026-12-01T00:00:00Z'),
    ]) {
      await source.writeSetting(key, value);
    }
    final backup = await source.exportPersonalBackup();

    // Something saved and deleted earlier, so the numbers can't line up.
    await target.customStatement(
      "INSERT INTO household_records (kind, fields) VALUES ('old', '{}')",
    );
    await target.writeSetting('themeShade', 'light');
    await target.writeSetting('lastPersonalBackupSavedAt', 'kept');
    await target.restorePersonalBackup(backup);

    final restoredSam = (await target.loadRecords(RecordKind.people)).single;
    final settings = await target.readSettings();
    expect(settings['themeShade'], 'dark');
    expect(settings['navigationLayout'], '["home","people"]');
    expect(settings['shoppingAisles'], '[{"name":"Bakery","hidden":true}]');
    expect(settings['tasksAllowRepeats'], 'yes');
    expect(
      settings['peopleSkippedGiftTasks'],
      '${restoredSam.id}:birthday:2027-03-04',
    );
    // The order holds record numbers, which move with the records.
    expect(restoredSam.id, isNot(sam.id));
    expect(settings['tasksOrder'], '["${restoredSam.id}"]');
    expect(settings['shoppingOrder'], '["bread","milk"]');
    expect(settings['lastPersonalBackupSavedAt'], 'kept');
    expect(settings.containsKey('activeHousehold'), isFalse);
    expect(
      settings.keys.where((key) => key.startsWith('taskAssignment')),
      isEmpty,
    );
  });

  test('a restore keeps recommendation and task links together', () async {
    final source = AppDatabase.withExecutor(NativeDatabase.memory());
    final target = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(source.close);
    addTearDown(target.close);
    await source.initialize();
    await target.initialize();
    await source.saveRecord(RecordKind.people, {'title': 'Jordan'});
    final jordan = (await source.loadRecords(RecordKind.people)).single;
    await source.saveRecord(RecordKind.recommendations, {
      'title': 'A film',
      'recommendedById': '${jordan.id}',
    });
    final film = (await source.loadRecords(RecordKind.recommendations)).single;
    await source.saveRecord(RecordKind.tasks, {
      'title': 'Thank Jordan',
      'personId': '${jordan.id}',
      'fromRecommendation': '${film.id}',
    });
    final thanks = (await source.loadRecords(RecordKind.tasks)).single;
    await source.saveRecord(RecordKind.recommendations, {
      ...film.fields,
      'thankTaskId': '${thanks.id}',
    }, id: film.id);

    // Records on the target phone have come and gone, so numbers differ.
    await target.saveRecord(RecordKind.people, {'title': 'Temporary'});
    final temporary = (await target.loadRecords(RecordKind.people)).single;
    await target.deleteRecord(RecordKind.people, temporary.id);
    await target.restorePersonalBackup(await source.exportPersonalBackup());

    final person = (await target.loadRecords(RecordKind.people)).single;
    final recommendation = (await target.loadRecords(
      RecordKind.recommendations,
    )).single;
    final task = (await target.loadRecords(RecordKind.tasks)).single;
    expect(recommendation.fields['recommendedById'], '${person.id}');
    expect(recommendation.fields['thankTaskId'], '${task.id}');
    expect(task.fields['personId'], '${person.id}');
    expect(task.fields['fromRecommendation'], '${recommendation.id}');
  });
}
