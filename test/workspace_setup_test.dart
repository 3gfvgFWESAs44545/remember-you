import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/data/workspace_setup.dart';

void main() {
  test('household setup seeds a shareable plan only once', () async {
    final household = ShoppingDatabase.withExecutor(
      NativeDatabase.memory(),
      sharedShopping: true,
    );
    addTearDown(household.close);
    await household.initialize();
    final setup = (
      people: <SetupPerson>[(name: 'Avery', birthday: DateTime(1993, 4, 19))],
      presets: {OccasionPreset.christmas},
      anniversary: DateTime(2027, 8, 9),
      tools: (shopping: true, lifeAdmin: false),
    );

    await finishWorkspaceSetup(household, setup);
    await finishWorkspaceSetup(household, setup);

    expect(await household.readSetting('mode'), 'household');
    expect(await household.readExtraTools(), setup.tools);
    final shared = await household.loadSharedHousehold();
    expect(
      shared.map((entry) => entry.fields?['title']),
      unorderedEquals(['Avery', 'Christmas', 'Our Anniversary']),
    );
    expect(
      shared.singleWhere((entry) => entry.kind == 'people').fields?['date'],
      '1993-04-19',
    );
  });

  test(
    'household setup preserves planning records already on the device',
    () async {
      final household = ShoppingDatabase.withExecutor(
        NativeDatabase.memory(),
        sharedShopping: true,
      );
      addTearDown(household.close);
      await household.initialize();
      await household.saveRecord(RecordKind.people, {'title': 'Alex'});
      await household.writeExtraTools((shopping: false, lifeAdmin: true));

      await finishWorkspaceSetup(household, (
        people: [(name: 'Avery', birthday: null)],
        presets: {OccasionPreset.christmas},
        anniversary: null,
        tools: allExtraTools,
      ));

      expect(
        (await household.loadRecords(RecordKind.people)).single.fields['title'],
        'Alex',
      );
      expect(await household.loadRecords(RecordKind.occasions), isEmpty);
      expect(await household.readExtraTools(), (
        shopping: false,
        lifeAdmin: true,
      ));
    },
  );
}
