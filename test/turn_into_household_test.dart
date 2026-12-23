import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/keep_in_touch.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/household/personal_lists_page.dart';

void main() {
  late AppDatabase personal;
  late AppDatabase household;

  setUp(() async {
    personal = AppDatabase.withExecutor(NativeDatabase.memory());
    household = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: true,
    );
    addTearDown(personal.close);
    addTearDown(household.close);
    await personal.initialize();
    await household.initialize();
  });

  Future<HouseholdRecord> add(
    AppDatabase database,
    RecordKind kind,
    Map<String, String> fields,
  ) async {
    await database.saveRecord(kind, fields);
    return (await database.loadRecords(kind)).last;
  }

  Future<List<String?>> titles(AppDatabase database, RecordKind kind) async => [
    for (final record in await database.loadRecords(kind))
      record.fields['title'],
  ];

  test('personal lists move into a new household, leaving none', () async {
    final party = await add(personal, RecordKind.occasions, {
      'title': 'Street party',
      'date': '2027-06-05',
      'recurrence': 'Yearly',
    });
    final milo = await add(personal, RecordKind.people, {
      'title': 'Milo',
      'date': '2019-01-10',
      'giftOccasions': 'birthday,occasion-${party.id}',
    });
    await add(personal, RecordKind.gifts, {
      'title': 'Lego',
      'personId': '${milo.id}',
      'person': 'Milo',
      'visibility': 'Private surprise',
    });
    await add(personal, RecordKind.tasks, {
      'title': 'Arrange and buy a birthday gift for Milo',
      'personId': '${milo.id}',
      'autoGift': '${milo.id}:birthday:2027-01-10',
    });
    await personal.saveKeepInTouch(
      milo,
      gapDays: 30,
      counts: {CatchUpWay.saw},
      lastCatchUp: DateTime(2026, 12, 1),
    );
    await personal.addItem('Milk', 'Dairy', '', '');
    await personal.addItem('Bread', 'Bakery', '', '');
    final bread = (await personal.loadItems()).firstWhere(
      (item) => item.name == 'Bread',
    );
    await personal.setChecked(bread.id, true);
    await personal.writeSetting('notifications', 'enabled');
    await personal.writeSetting('mode', 'personal');

    await personal.moveInto(household);

    final newMilo = (await household.loadRecords(RecordKind.people)).single;
    final newParty = (await household.loadRecords(RecordKind.occasions)).single;
    expect(newMilo.fields['title'], 'Milo');
    expect(newMilo.fields['giftOccasions'], 'birthday,occasion-${newParty.id}');
    final gift = (await household.loadRecords(RecordKind.gifts)).single;
    expect(gift.fields['personId'], '${newMilo.id}');
    expect(gift.fields['visibility'], 'Private surprise');
    final task = (await household.loadRecords(RecordKind.tasks)).single;
    expect(task.fields['personId'], '${newMilo.id}');
    expect(task.fields['autoGift'], '${newMilo.id}:birthday:2027-01-10');
    final keep = (await household.loadKeepInTouch())[newMilo.id];
    expect(keep?.log, hasLength(1));
    expect(
      {for (final item in await household.loadItems()) item.name: item.checked},
      {'Milk': false, 'Bread': true},
    );

    // Only what's shared is ready to sync.
    final shared = await household.loadSharedHousehold();
    expect(
      shared.where((entry) => entry.kind == 'people').single.fields?['title'],
      'Milo',
    );
    expect(shared.where((entry) => entry.kind == 'gifts'), isEmpty);

    // Nothing is left behind, but the phone's settings stay.
    expect(await personal.hasPersonalLists(), isFalse);
    expect((await personal.leftoversBeside(household)).isEmpty, isTrue);
    expect(await personal.readSetting('notifications'), 'enabled');
    expect(await personal.readSetting('mode'), 'personal');
  });

  test('lists join a household without doubling what it has', () async {
    final theirSam = await add(household, RecordKind.people, {
      'title': 'Sam',
      'relationship': 'Brother',
    });
    final theirXmas = await add(household, RecordKind.occasions, {
      'title': 'Christmas',
      'date': '2027-12-25',
      'recurrence': 'Yearly',
      'occasionOccurrence': '1',
    });
    await household.addItem('Milk', 'Dairy', '2', '');
    await household.writeSetting('aisleOrder', '["Dairy"]');

    final sam = await add(personal, RecordKind.people, {
      'title': 'sam ',
      'date': '1990-04-02',
      'relationship': 'Friend',
    });
    final robin = await add(personal, RecordKind.people, {'title': 'Robin'});
    final xmas = await add(personal, RecordKind.occasions, {
      'title': 'Christmas',
      'date': '2026-12-25',
      'recurrence': 'Yearly',
    });
    final scarf = await add(personal, RecordKind.gifts, {
      'title': 'Scarf',
      'person': 'Sam',
      'personId': '${sam.id}',
      'occasion': 'Christmas',
      'occasionId': '${xmas.id}',
      'visibility': 'Private surprise',
    });
    await personal.saveKeepInTouch(sam, gapDays: 30, counts: {CatchUpWay.saw});
    await personal.addItem('Milk', 'Dairy', '', '');
    await personal.writeSetting('aisleOrder', '["Bakery"]');

    final left = await personal.leftoversBeside(household);
    expect(
      [for (final item in left.missing) item.record.id],
      [robin.id, scarf.id],
    );
    expect(left.shopping, isEmpty);

    // Robin isn't wanted.
    await personal.moveInto(household, records: {scarf.id});

    final people = await household.loadRecords(RecordKind.people);
    expect(people.single.id, theirSam.id);
    // A blank birthday is filled in. What they had already stays.
    expect(people.single.fields['date'], '1990-04-02');
    expect(people.single.fields['relationship'], 'Brother');
    expect(await titles(household, RecordKind.occasions), ['Christmas']);
    final gift = (await household.loadRecords(RecordKind.gifts)).single;
    expect(gift.fields['personId'], '${theirSam.id}');
    expect(gift.fields['occasionId'], '${theirXmas.id}');
    expect(gift.fields['occasionOccurrence'], '1');
    expect(await household.loadKeepInTouch(), contains(theirSam.id));
    expect((await household.loadItems()).single.quantity, '2');
    expect(await household.readSetting('aisleOrder'), '["Dairy"]');
    expect(await personal.hasPersonalLists(), isFalse);
  });

  test('people who share a name are kept apart by birthday', () async {
    await add(household, RecordKind.people, {
      'title': 'Sam',
      'date': '1990-04-02',
    });
    await add(personal, RecordKind.people, {
      'title': 'Sam',
      'date': '2015-09-20',
    });
    final left = await personal.leftoversBeside(household);
    expect(left.missing, hasLength(1));
  });

  test('a move that fails leaves the personal lists alone', () async {
    await add(personal, RecordKind.people, {'title': 'Milo'});
    await household.customStatement('DROP TABLE household_planning_journal');
    await expectLater(personal.moveInto(household), throwsA(anything));
    expect(await titles(personal, RecordKind.people), ['Milo']);
    expect(await household.loadRecords(RecordKind.people), isEmpty);
  });

  Future<void> openPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => PersonalListsPage(
                    personal: personal,
                    household: household,
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('unticked things are only deleted once you agree', (
    tester,
  ) async {
    final milo = await add(personal, RecordKind.people, {'title': 'Milo'});
    await add(personal, RecordKind.people, {'title': 'Robin'});
    await openPage(tester);
    expect(find.text('Move 2 things into the household'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('leftover-${milo.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move 1 thing into the household'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await titles(personal, RecordKind.people), ['Milo', 'Robin']);
    expect(await household.loadRecords(RecordKind.people), isEmpty);

    await tester.tap(find.text('Move 1 thing into the household'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move and delete'));
    await tester.pumpAndSettle();
    expect(await titles(household, RecordKind.people), ['Robin']);
    expect(await personal.hasPersonalLists(), isFalse);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('deleting the old lists leaves the household alone', (
    tester,
  ) async {
    await add(personal, RecordKind.people, {'title': 'Milo'});
    await add(household, RecordKind.people, {'title': 'Sam'});
    await openPage(tester);
    await tester.tap(find.text('Delete them all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(await personal.hasPersonalLists(), isFalse);
    expect(await titles(household, RecordKind.people), ['Sam']);
  });

  testWidgets('Home asks about old lists until they are dealt with', (
    tester,
  ) async {
    await add(personal, RecordKind.people, {'title': 'Milo'});
    Future<void> openHome() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: HomePage(
            database: household,
            notificationSettingsDatabase: personal,
            householdRepository: 'example/household-data',
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final card = find.byKey(const ValueKey('home-personal-lists'));
    // Nothing to compare them with until the household has synced.
    await openHome();
    expect(card, findsNothing);
    await household.writeSetting(
      lastHouseholdSyncKey,
      DateTime.now().toUtc().toIso8601String(),
    );
    await openHome();
    expect(card, findsOneWidget);

    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep them separate'));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(await personal.hasPersonalLists(), isTrue);
  });
}
