import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/data/extra_tools.dart';

void main() {
  test(
    'personal restore keeps links, private records and shopping details',
    () async {
      final source = ShoppingDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(source.close);
      final target = ShoppingDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(target.close);
      await source.initialize();
      await target.initialize();
      await target.writeSetting('mode', 'personal');
      await source.saveRecord(RecordKind.people, {
        'title': 'Avery',
        'date': '1993-11-27',
      });
      final person = (await source.loadRecords(RecordKind.people)).single;
      await source.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'date': '2026-12-25',
        'recurrence': 'Yearly',
        'person': 'Avery',
        'personId': '${person.id}',
        'tasks': '[{"title":"Wrap presents","done":true}]',
      });
      final occasion = (await source.loadRecords(RecordKind.occasions)).single;
      await source.saveRecord(RecordKind.gifts, {
        'title': 'Cookbook',
        'visibility': 'Private surprise',
        'occasionId': '${occasion.id}',
        'person': 'Avery',
        'personId': '${person.id}',
      });
      await source.saveRecord(RecordKind.renewals, {
        'title': 'Insurance',
        'date': '2027-02-01',
        'recurrence': 'Yearly',
        'person': 'Avery',
        'personId': '${person.id}',
        'history': '[{"cost":"425","provider":"Example Cover"}]',
      });
      await source.addItem('Sourdough', 'Bakery', '2', 'Sliced');
      await source.setChecked((await source.loadItems()).single.id, true);
      await source.writeSetting('aisleOrder', '["bakery"]');
      await source.writeSetting('notifications', 'enabled');
      await source.writeExtraTools((shopping: false, lifeAdmin: true));
      await source.setRecommendationsEnabled(true);
      const recommendation = {
        'title': 'The Iron Giant',
        'recommendedBy': 'Avery',
        'category': 'movie',
        'addedAt': '2026-11-29T10:00:00.000Z',
        'finished': 'yes',
      };
      await source.saveRecord(RecordKind.recommendations, recommendation);
      await source.writeOptionalLists({
        OptionalList.recommendations,
        OptionalList.tasks,
        OptionalList.catchUp,
        OptionalList.wishes,
      });
      await source.saveRecord(RecordKind.tasks, {
        'title': 'Buy paint',
        'date': '2027-02-05',
      });
      await source.saveRecord(RecordKind.catchUp, {
        'title': 'Avery',
        'personId': '${person.id}',
        'visitDates': '["2026-11-25"]',
      });
      await source.saveRecord(RecordKind.wishes, {
        'title': 'Headphones',
        'visibility': 'Private',
      });
      final backup = await source.exportPersonalBackup();

      await target.restorePersonalBackup(backup);
      final restoredPerson = (await target.loadRecords(
        RecordKind.people,
      )).single;
      final restored = (await target.loadRecords(RecordKind.occasions)).single;
      final gift = (await target.loadRecords(RecordKind.gifts)).single;
      expect(restored.fields, {
        ...occasion.fields,
        'personId': '${restoredPerson.id}',
      });
      expect(gift.fields['occasionId'], '${restored.id}');
      expect(gift.fields['personId'], '${restoredPerson.id}');
      expect(gift.fields['visibility'], 'Private surprise');
      expect(restoredPerson.fields['date'], '1993-11-27');
      final renewal = (await target.loadRecords(RecordKind.renewals)).single;
      expect(renewal.fields['personId'], '${restoredPerson.id}');
      expect(
        renewal.fields['history'],
        '[{"cost":"425","provider":"Example Cover"}]',
      );
      final item = (await target.loadItems()).single;
      expect(
        (item.name, item.aisle, item.checked, item.quantity, item.notes),
        ('Sourdough', 'Bakery', true, '2', 'Sliced'),
      );
      expect(await target.readSetting('aisleOrder'), '["bakery"]');
      expect(await target.readSetting('notifications'), isNull);
      expect(await target.readExtraTools(), (shopping: false, lifeAdmin: true));
      expect(await target.recommendationsEnabled(), isTrue);
      expect(await target.readOptionalLists(), OptionalList.values.toSet());
      expect(
        (await target.loadRecords(RecordKind.tasks)).single.fields['date'],
        '2027-02-05',
      );
      final visit = (await target.loadRecords(RecordKind.catchUp)).single;
      expect(visit.fields['personId'], '${restoredPerson.id}');
      expect(visit.fields['visitDates'], '["2026-11-25"]');
      expect(
        (await target.loadRecords(RecordKind.wishes)).single.fields['title'],
        'Headphones',
      );
      expect(
        (await target.loadRecords(RecordKind.recommendations)).single.fields,
        recommendation,
      );
      await expectLater(
        target.restorePersonalBackup(backup),
        throwsA(isA<PersonalRestoreNotEmptyException>()),
      );
    },
  );

  test('a malformed backup rolls back earlier inserts', () async {
    final target = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(target.close);
    await target.initialize();
    final backup = jsonEncode({
      'version': 1,
      'records': {
        'people': [
          {
            'id': 1,
            'fields': {'title': 'Avery'},
          },
        ],
        'occasions': [],
        'gifts': [],
        'renewals': [],
      },
      'items': [
        {'name': 'Milk'},
      ],
    });
    await expectLater(
      target.restorePersonalBackup(backup),
      throwsFormatException,
    );
    expect(await target.loadRecords(RecordKind.people), isEmpty);
    expect(await target.loadItems(), isEmpty);
    expect(await target.readSetting('mode'), isNull);
  });
}
