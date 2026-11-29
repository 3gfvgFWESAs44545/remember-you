import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/sync/household_sync.dart';

void main() {
  test(
    'birthday plans sync shared gifts without sending a private surprise',
    () async {
      final first = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      final second = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      addTearDown(first.close);
      addTearDown(second.close);
      await first.initialize();
      await second.initialize();
      await second.saveRecord(RecordKind.people, {
        'title': 'Different local ID',
      });
      const checklist = '[{"title":"Post a card","done":true}]';
      await first.saveRecord(RecordKind.people, {
        'title': 'Emma',
        'date': '1994-01-17',
        'birthdayTaskYear': '2027',
        'birthdayTasks': checklist,
      });
      final emma = (await first.loadRecords(RecordKind.people)).single;
      for (final (title, visibility) in [
        ('Garden gloves', 'Household'),
        ('Surprise party tickets', 'Private surprise'),
      ]) {
        await first.saveRecord(RecordKind.gifts, {
          'title': title,
          'person': 'Emma',
          'personId': '${emma.id}',
          'occasion': 'Birthday',
          'occasionDate': '2027-01-17',
          'birthdayGiftYear': '2027',
          'visibility': visibility,
        });
      }

      final outgoing = await first.loadSharedHousehold();
      await second.applySharedHousehold(
        outgoing.map((entry) => SharedEntry.fromJson(entry.toJson())),
      );
      final syncedEmma = (await second.loadRecords(
        RecordKind.people,
      )).singleWhere((person) => person.fields['title'] == 'Emma');
      expect(syncedEmma.id, isNot(emma.id));
      expect(syncedEmma.fields['birthdayTaskYear'], '2027');
      expect(syncedEmma.fields['birthdayTasks'], checklist);
      final syncedGift = (await second.loadRecords(RecordKind.gifts)).single;
      expect(syncedGift.fields['title'], 'Garden gloves');
      expect(syncedGift.fields['personId'], '${syncedEmma.id}');
      expect(syncedGift.fields['birthdayGiftYear'], '2027');
      expect((await first.loadRecords(RecordKind.gifts)).length, 2);
    },
  );

  test(
    'a shared aisle move survives offline edits and allows an explicit re-add',
    () async {
      final first = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      final second = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      addTearDown(first.close);
      addTearDown(second.close);
      await first.initialize();
      await second.initialize();
      await first.addItem('Bread', 'Bakery', '2', 'Sliced');
      await second.applySharedShopping(await first.loadSharedShopping());
      final before = (await first.loadItems()).single;
      await first.setChecked(before.id, true);
      await first.editItem(
        before,
        name: 'Bread',
        aisle: 'Frozen',
        quantity: '3',
        notes: 'Sliced',
      );
      final remoteId = (await second.loadItems()).single.id;
      await second.setChecked(remoteId, true);
      await second.setChecked(remoteId, false);
      await second.setChecked(remoteId, true);
      await second.applySharedShopping(await first.loadSharedShopping());
      await first.applySharedShopping(await second.loadSharedShopping());

      for (final database in [first, second]) {
        final moved = (await database.loadItems()).single;
        expect(
          (moved.aisle, moved.checked, moved.quantity),
          ('Frozen', true, '3'),
        );
      }
      await second.quickAddItem('Bread', 'Bakery');
      await first.applySharedShopping(await second.loadSharedShopping());
      expect((await first.loadItems()).map((item) => item.aisle), [
        'Bakery',
        'Frozen',
      ]);
    },
  );

  test(
    'occasion checklists survive a round trip through household sync',
    () async {
      final first = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      final second = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      addTearDown(first.close);
      addTearDown(second.close);
      await first.initialize();
      await second.initialize();

      String? content;
      var version = 0;
      final client = MockClient((request) async {
        if (!request.url.path.contains('/contents/')) {
          return http.Response('{"private":true,"archived":false}', 200);
        }
        if (request.method == 'GET') {
          if (content == null) return http.Response('{}', 404);
          return http.Response(
            jsonEncode({
              'encoding': 'base64',
              'content': content,
              'sha': 'version-$version',
            }),
            200,
          );
        }
        expect(request.method, 'PUT');
        final update = jsonDecode(request.body) as Map<String, dynamic>;
        expect(update['sha'], version == 0 ? null : 'version-$version');
        content = update['content'] as String;
        version++;
        return http.Response('{}', 201);
      });
      addTearDown(client.close);
      final sync = GitHubHouseholdSync(client: client);
      Future<void> syncDevice(ShoppingDatabase database) async {
        await database.applySharedHousehold(
          await sync.sync(
            repository: 'test-owner/household-data',
            token: 'test-token',
            local: await database.loadSharedHousehold(),
          ),
        );
      }

      const initial = '[{"title":"Wrap presents","done":false}]';
      const completed = '[{"title":"Wrap presents","done":true}]';
      await first.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'date': '2026-12-25',
        'recurrence': 'Yearly',
        'tasks': initial,
      });
      await first.saveRecord(RecordKind.gifts, {
        'title': 'Private gift test',
        'visibility': 'Private surprise',
      });
      await syncDevice(first);
      await syncDevice(second);
      final copied = (await second.loadRecords(RecordKind.occasions)).single;
      expect(copied.fields['tasks'], initial);
      expect(await second.loadRecords(RecordKind.gifts), isEmpty);
      await second.saveRecord(
        RecordKind.occasions,
        {...copied.fields, 'tasks': completed},
        id: copied.id,
        expected: copied.fields,
      );
      await syncDevice(second);
      await syncDevice(first);
      expect(
        (await first.loadRecords(RecordKind.occasions)).single.fields['tasks'],
        completed,
      );
      expect(
        utf8.decode(base64Decode(content!)),
        isNot(contains('Private gift test')),
      );
      expect(version, 2);
    },
  );

  test('an older editor cannot overwrite a newer saved record', () async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await database.initialize();
    await database.saveRecord(RecordKind.people, {'title': 'Avery'});
    final original = (await database.loadRecords(RecordKind.people)).single;
    await database.saveRecord(
      RecordKind.people,
      {'title': 'Avery Quinn'},
      id: original.id,
      expected: original.fields,
    );
    await expectLater(
      database.saveRecord(
        RecordKind.people,
        {'title': 'Old copy'},
        id: original.id,
        expected: original.fields,
      ),
      throwsA(isA<StaleRecordException>()),
    );
    expect(
      (await database.loadRecords(RecordKind.people)).single.fields['title'],
      'Avery Quinn',
    );
  });

  test(
    'household sync imports linked records and keeps surprises on the originating device',
    () async {
      final first = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      final second = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      addTearDown(first.close);
      addTearDown(second.close);
      await first.initialize();
      await second.initialize();
      await second.saveRecord(RecordKind.gifts, {
        'title': 'Local only',
        'visibility': 'Private surprise',
      });
      await first.saveRecord(RecordKind.people, {'title': 'Avery'});
      final person = (await first.loadRecords(RecordKind.people)).single;
      await first.saveRecord(RecordKind.gifts, {
        'title': 'Shared idea',
        'visibility': 'Household',
        'person': 'Avery',
        'personId': person.id.toString(),
      });
      await first.saveRecord(RecordKind.gifts, {
        'title': 'Private from the start',
        'visibility': 'Private surprise',
      });
      final outgoing = await first.loadSharedHousehold();
      expect(outgoing.where((entry) => entry.kind == 'gifts').length, 1);
      await second.applySharedHousehold(
        outgoing.where((entry) => entry.kind == 'gifts'),
      );
      final early = (await second.loadRecords(
        RecordKind.gifts,
      )).singleWhere((record) => record.fields['title'] == 'Shared idea');
      expect(early.fields['personId'], isNull);
      await second.saveRecord(RecordKind.gifts, {
        ...early.fields,
        'notes': 'Edited offline while the person was unavailable',
      }, id: early.id);
      await second.applySharedHousehold(outgoing);
      final importedPerson = (await second.loadRecords(
        RecordKind.people,
      )).single;
      final received = (await second.loadRecords(
        RecordKind.gifts,
      )).singleWhere((record) => record.fields['title'] == 'Shared idea');
      expect(received.fields['personId'], importedPerson.id.toString());
      expect(
        received.fields['notes'],
        'Edited offline while the person was unavailable',
      );
      // Let the first device see that edit before it changes the visibility.
      await first.applySharedHousehold(await second.loadSharedHousehold());
      for (final note in ['First offline edit', 'Second offline edit']) {
        final oldCopy = (await second.loadRecords(
          RecordKind.gifts,
        )).singleWhere((record) => record.fields['title'] == 'Shared idea');
        await second.saveRecord(
          RecordKind.gifts,
          {...oldCopy.fields, 'notes': note},
          id: oldCopy.id,
          expected: oldCopy.fields,
        );
      }
      final original = (await first.loadRecords(
        RecordKind.gifts,
      )).singleWhere((record) => record.fields['title'] == 'Shared idea');
      await first.saveRecord(RecordKind.gifts, {
        ...original.fields,
        'visibility': 'Private surprise',
      }, id: original.id);
      await first.applySharedHousehold(await second.loadSharedHousehold());
      await second.applySharedHousehold(await first.loadSharedHousehold());
      expect(
        (await second.loadRecords(RecordKind.gifts)).single.fields['title'],
        'Local only',
      );
      expect((await first.loadRecords(RecordKind.gifts)).length, 2);
    },
  );

  test(
    'an existing shopping database upgrades without losing an item',
    () async {
      final database = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(
          setup: (db) {
            db.execute('''
          CREATE TABLE shopping_items (
            id INTEGER PRIMARY KEY,
            name TEXT COLLATE NOCASE, aisle TEXT COLLATE NOCASE,
            checked INTEGER DEFAULT 0, UNIQUE(name, aisle)
          );
          INSERT INTO shopping_items (name, aisle, checked)
            VALUES ('Bread', 'Bakery', 1);
          PRAGMA user_version = 1;
        ''');
          },
        ),
      );
      addTearDown(database.close);
      await database.initialize();
      await database.initialize();
      final items = await database.loadItems();
      expect(items.single.name, 'Bread');
      expect(items.single.checked, isTrue);
      expect(items.single.quantity, '');
      await database.saveRecord(RecordKind.people, {'title': 'Example'});
      expect(
        (await database.loadRecords(RecordKind.people)).single.fields['title'],
        'Example',
      );
    },
  );

  test(
    'household shopping exchanges changes independently of personal storage',
    () async {
      final personal = ShoppingDatabase.withExecutor(NativeDatabase.memory());
      final first = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      final second = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      addTearDown(personal.close);
      addTearDown(first.close);
      addTearDown(second.close);
      await Future.wait([
        personal.initialize(),
        first.initialize(),
        second.initialize(),
      ]);
      await personal.addItem('Private groceries', 'Fresh', '', '');
      await first.addItem('Bread', 'Bakery', '2', 'Wholemeal');
      await second.applySharedShopping(await first.loadSharedShopping());
      final imported = (await second.loadItems()).single;
      expect(imported.quantity, '2');
      expect(imported.notes, 'Wholemeal');
      await second.setChecked(imported.id, true);
      await first.applySharedShopping(await second.loadSharedShopping());
      expect((await first.loadItems()).single.checked, isTrue);
      expect((await personal.loadItems()).single.name, 'Private groceries');
    },
  );

  test('catalogue deletion syncs and ignores a stale collected copy', () async {
    final owner = ShoppingDatabase.withExecutor(
      NativeDatabase.memory(),
      sharedShopping: true,
    );
    final partner = ShoppingDatabase.withExecutor(
      NativeDatabase.memory(),
      sharedShopping: true,
    );
    addTearDown(owner.close);
    addTearDown(partner.close);
    await owner.initialize();
    await partner.initialize();
    await owner.addItem('Bread', 'Bakery', '2', '');
    final active = (await owner.loadItems()).single;
    await owner.setChecked(active.id, true);
    final collected = (await owner.loadItems()).single;
    await owner.setChecked(collected.id, false);
    await expectLater(
      owner.deleteCollectedItem(collected),
      throwsA(isA<StaleRecordException>()),
    );
    await owner.setChecked(collected.id, true);
    await partner.applySharedHousehold(await owner.loadSharedHousehold());
    await owner.saveRecord(RecordKind.recommendations, {
      'title': 'Private recommendation',
      'recommendedBy': 'Avery',
    });
    await owner.deleteCollectedItem(collected);
    final shared = await owner.loadSharedHousehold();
    expect(shared.single.fields, isNull);
    await partner.applySharedHousehold(shared);
    expect(await partner.loadItems(), isEmpty);
    expect(await partner.loadRecords(RecordKind.recommendations), isEmpty);
    expect(await owner.loadRecords(RecordKind.recommendations), hasLength(1));
  });
}
