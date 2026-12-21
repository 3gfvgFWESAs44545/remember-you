import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/extra_tools.dart';

void main() {
  test(
    'debug data adds linked examples and preserves existing items',
    () async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      await database.writeSetting('mode', 'personal');
      await database.addItem('Apples', 'Fruit & Veg', '5', 'Existing notes');
      await database.addDummyData();
      await database.addDummyData();
      final people = await database.loadRecords(RecordKind.people);
      final gifts = await database.loadRecords(RecordKind.gifts);
      expect(people, hasLength(6));
      expect(gifts, hasLength(9));
      expect(await database.loadItems(), hasLength(26));
      expect(await database.loadRecords(RecordKind.tasks), hasLength(6));
      expect(await database.loadRecords(RecordKind.wishes), hasLength(4));
      expect(
        await database.loadRecords(RecordKind.recommendations),
        hasLength(5),
      );
      expect(await database.readEnabledLists(), containsAll(AppList.values));
      expect(
        (await database.loadItems())
            .firstWhere((item) => item.name == 'Apples')
            .notes,
        'Existing notes',
      );
      expect(
        gifts.any((gift) => gift.fields['personId'] == '${people.first.id}'),
        isTrue,
      );

      await database.clearDebugSections({DebugSection.people});
      expect(await database.loadRecords(RecordKind.people), isEmpty);
      final remainingGifts = await database.loadRecords(RecordKind.gifts);
      expect(remainingGifts, hasLength(9));
      expect(
        remainingGifts.every((gift) => !gift.fields.containsKey('personId')),
        isTrue,
      );
      expect(
        remainingGifts.where((gift) => gift.fields.containsKey('occasionId')),
        hasLength(3),
      );

      await database.clearDebugSections(DebugSection.values.toSet());
      expect(await database.loadItems(), isEmpty);
      for (final kind in RecordKind.values) {
        expect(await database.loadRecords(kind), isEmpty);
      }
      expect(await database.readSetting('mode'), 'personal');
    },
  );

  test('debug operations do not modify a household workspace', () async {
    final database = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: true,
    );
    addTearDown(database.close);
    await database.initialize();
    await expectLater(database.addDummyData(), throwsStateError);
    await expectLater(
      database.clearDebugSections(DebugSection.values.toSet()),
      throwsStateError,
    );
  });
}
