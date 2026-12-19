import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/app_database.dart';

void main() {
  test('a personal workspace can be copied into a new household', () async {
    final personal = AppDatabase.withExecutor(NativeDatabase.memory());
    final household = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: true,
    );
    addTearDown(personal.close);
    addTearDown(household.close);
    await personal.initialize();
    await household.initialize();

    await personal.saveRecord(RecordKind.people, {
      'title': 'Milo',
      'date': '2019-01-10',
    });
    final milo = (await personal.loadRecords(RecordKind.people)).single;
    await personal.saveRecord(RecordKind.gifts, {
      'title': 'Lego',
      'personId': '${milo.id}',
      'person': 'Milo',
      'visibility': 'Private surprise',
    });
    await personal.saveRecord(RecordKind.tasks, {
      'title': 'Arrange and buy a birthday gift for Milo',
      'personId': '${milo.id}',
      'autoGift': '${milo.id}:birthday:2027-01-10',
    });
    await personal.addItem('Milk', 'Dairy', '', '');

    final copied = await personal.copyPersonalInto(household);
    expect(copied, 4);

    final people = await household.loadRecords(RecordKind.people);
    final newMilo = people.single;
    expect(newMilo.fields['title'], 'Milo');
    final gift = (await household.loadRecords(RecordKind.gifts)).single;
    expect(gift.fields['personId'], '${newMilo.id}');
    expect(gift.fields['visibility'], 'Private surprise');
    final task = (await household.loadRecords(RecordKind.tasks)).single;
    expect(task.fields['personId'], '${newMilo.id}');
    expect(task.fields['autoGift'], '${newMilo.id}:birthday:2027-01-10');
    expect((await household.loadItems()).single.name, 'Milk');

    // People and the gift link are in the household's shared data.
    final shared = await household.loadSharedHousehold();
    expect(
      shared.where((entry) => entry.kind == 'people').single.fields?['title'],
      'Milo',
    );

    // A second copy is refused, so nothing is doubled.
    await expectLater(
      personal.copyPersonalInto(household),
      throwsA(isA<PersonalRestoreNotEmptyException>()),
    );
  });
}
