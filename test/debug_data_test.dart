import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/shopping_database.dart';

void main() {
  test(
    'debug data adds linked examples and preserves existing items',
    () async {
      final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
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
      for (final kind in RecordKind.values.where(
        (kind) => kind != RecordKind.settings,
      )) {
        expect(await database.loadRecords(kind), isEmpty);
      }
      expect(await database.readSetting('mode'), 'personal');
    },
  );

  test('debug operations do not modify a household workspace', () async {
    final database = ShoppingDatabase.withExecutor(
      NativeDatabase.memory(),
      sharedShopping: true,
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
