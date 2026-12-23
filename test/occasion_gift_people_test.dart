import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_gift_people.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/features/lists/optional_list_page.dart';
import 'package:remember_you/features/occasions/planning_page.dart';

HouseholdRecord _record(int id, Map<String, String> fields) =>
    (id: id, fields: fields);

void main() {
  test('a reminder can say who or what is still to buy', () {
    final boxingDay = _record(1, {'title': 'Boxing Day', 'date': '2026-12-26'});
    HouseholdRecord gift(int id, String title, [Map<String, String>? more]) =>
        _record(id, {'title': title, 'occasionId': '1', ...?more});
    String? left(
      List<HouseholdRecord> gifts, [
      List<HouseholdRecord> people = const [],
    ]) => occasionStillToBuy(
      boxingDay,
      people: people,
      gifts: gifts,
      tasks: const [],
    );
    final sam = _record(10, {'title': 'Sam', 'giftOccasions': 'boxingDay'});
    final alex = _record(11, {'title': 'Alex', 'giftOccasions': 'boxingDay'});
    final robin = _record(12, {'title': 'Robin', 'giftOccasions': 'boxingDay'});

    expect(left(const []), isNull);
    expect(
      left([
        gift(20, 'Scarf', {'status': 'Bought'}),
      ]),
      isNull,
    );
    expect(left([gift(20, 'Scarf')]), 'Still to buy: Scarf');
    expect(left(const [], [sam]), 'Still to buy for Sam');
    expect(
      left(
        [
          gift(20, 'Scarf', {'personId': '10'}),
        ],
        [sam, alex],
      ),
      'Still to buy for Sam and Alex',
    );
    expect(
      left(const [], [sam, alex, robin]),
      'Still to buy for Alex, Robin and 1 more',
    );
  });

  test('an occasion lists everyone with it ticked and counts them', () {
    final christmas = _record(1, {'title': 'Christmas', 'date': '2026-12-25'});
    final party = _record(2, {'title': 'Summer party', 'date': '2026-07-01'});
    final people = [
      _record(10, {'title': 'Blake', 'giftOccasions': 'christmas'}),
      _record(11, {'title': 'Avery', 'giftOccasions': 'birthday,christmas'}),
      _record(12, {'title': 'Casey', 'giftOccasions': 'birthday'}),
      _record(13, {'title': 'Drew', 'giftOccasions': 'occasion-2'}),
    ];
    final gifts = [
      _record(20, {
        'title': 'Cookbook',
        'personId': '11',
        'occasionId': '1',
        'status': 'Bought',
      }),
    ];
    final tasks = [
      _record(30, {'autoGift': '10:christmas:2026-12-25', 'complete': 'no'}),
    ];

    expect(giftOccasionKey(christmas), 'christmas');
    expect(giftOccasionKey(party), 'occasion-2');
    expect(
      giftOccasionKey(_record(3, {'title': 'Sam', 'milestone': 'yes'})),
      isNull,
    );

    final list = occasionGiftPeople(
      christmas,
      people: people,
      gifts: gifts,
      tasks: tasks,
    );
    expect(
      [for (final entry in list) entry.person.fields['title']],
      ['Avery', 'Blake'],
    );
    expect(list.first.sorted, isTrue);
    expect(list.last.stillToBuyFor, isTrue);
    expect(list.last.task?.id, 30);
    expect(
      occasionGiftPeople(
        party,
        people: people,
        gifts: gifts,
        tasks: tasks,
      ).single.person.fields['title'],
      'Drew',
    );

    // Avery's bought gift and Blake, who has nothing yet.
    var progress = occasionPlanProgress(
      christmas,
      people: people,
      gifts: gifts,
      tasks: tasks,
    );
    expect((progress.total, progress.left), (2, 1));

    // Ticking off Blake's gift task sorts them.
    progress = occasionPlanProgress(
      christmas,
      people: people,
      gifts: gifts,
      tasks: [
        _record(30, {'autoGift': '10:christmas:2026-12-25', 'complete': 'yes'}),
      ],
    );
    expect((progress.total, progress.left), (2, 0));
  });

  testWidgets(
    'Christmas shows who is still to buy for and keeps gift tasks in step',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 1400);
      addTearDown(tester.view.reset);
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      final date = dateValue(DateUtils.addDaysToDate(DateTime.now(), 20));
      late int averyId;
      late int blakeId;
      await tester.runAsync(() async {
        await database.initialize();
        await database.saveRecord(RecordKind.occasions, {
          'title': 'Christmas',
          'date': date,
          'recurrence': 'Yearly',
        });
        final occasion = (await database.loadRecords(
          RecordKind.occasions,
        )).single;
        await database.saveRecord(RecordKind.people, {
          'title': 'Avery',
          'giftOccasions': 'birthday,christmas',
        });
        await database.saveRecord(RecordKind.people, {
          'title': 'Blake',
          'giftOccasions': 'christmas',
        });
        await database.saveRecord(RecordKind.people, {
          'title': 'Casey',
          'giftOccasions': 'birthday',
        });
        final people = await database.loadRecords(RecordKind.people);
        averyId = people.firstWhere((p) => p.fields['title'] == 'Avery').id;
        blakeId = people.firstWhere((p) => p.fields['title'] == 'Blake').id;
        await database.saveRecord(RecordKind.gifts, {
          'title': 'Cookbook',
          'person': 'Avery',
          'personId': '$averyId',
          'occasion': 'Christmas',
          'occasionId': '${occasion.id}',
          'status': 'To buy',
        });
        for (final (id, name) in [(averyId, 'Avery'), (blakeId, 'Blake')]) {
          await database.saveRecord(RecordKind.tasks, {
            'title': 'Arrange and buy a Christmas gift for $name',
            'personId': '$id',
            'person': name,
            'occasion': 'Christmas',
            'autoGift': '$id:christmas:$date',
            'date': date,
          });
        }
      });
      await tester.pumpWidget(
        MaterialApp(
          home: PlanningPage(
            database: database,
            kind: RecordKind.occasions,
            title: 'Occasions',
            icon: Icons.event,
            tint: Colors.green,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Avery's cookbook and Blake, who has no gift yet.
      expect(find.text('2 things left to do'), findsOneWidget);
      await tester.tap(find.text('Christmas'));
      await tester.pumpAndSettle();

      expect(find.text('0 of 1 bought · 2 to buy for'), findsOneWidget);
      expect(find.text('Still to buy for: Avery, Blake'), findsOneWidget);
      expect(find.text('Avery'), findsOneWidget);
      expect(find.text('Blake'), findsOneWidget);
      expect(find.text('Casey'), findsNothing);
      expect(find.text('Not for anyone yet'), findsNothing);
      expect(find.text('No gift picked for Blake yet'), findsOneWidget);

      // Buying Avery's gift ticks off Avery's gift task too.
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Cookbook'));
      await tester.pumpAndSettle();
      Future<Map<int, String?>> taskStatus() async => {
        for (final task in await database.loadRecords(RecordKind.tasks))
          int.parse(task.fields['personId']!): task.fields['complete'],
      };
      expect((await taskStatus())[averyId], 'yes');
      expect((await taskStatus())[blakeId], isNot('yes'));
      expect(find.text('Still to buy for: Blake'), findsOneWidget);
      expect(find.text('1 thing left to do'), findsOneWidget);

      // Adding a gift for Blake picks Blake as the recipient.
      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey('no-gift-$blakeId')),
          matching: find.text('Add gift'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Scarf');
      await tester.pump();
      await tester.tap(find.text('Save gift idea'));
      await tester.pumpAndSettle();
      final scarf = (await database.loadRecords(
        RecordKind.gifts,
      )).singleWhere((gift) => gift.fields['title'] == 'Scarf');
      expect(scarf.fields['personId'], '$blakeId');
      expect(scarf.fields['occasion'], 'Christmas');
      expect(find.text('No gift picked for Blake yet'), findsNothing);
      expect(find.widgetWithText(CheckboxListTile, 'Scarf'), findsOneWidget);
      expect(find.text('1 of 2 bought · 1 to buy for'), findsOneWidget);
    },
  );

  testWidgets('Tasks shows one row per occasion for its gift tasks', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    const date = '2026-12-25';
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'date': date,
        'recurrence': 'Yearly',
      });
      for (final (id, name) in [(1, 'Martin'), (2, 'Linda'), (3, 'Max')]) {
        await database.saveRecord(RecordKind.tasks, {
          'title': 'Arrange and buy a Christmas gift for $name',
          'personId': '$id',
          'person': name,
          'occasion': 'Christmas',
          'autoGift': '$id:christmas:$date',
          'date': '2026-12-20',
          'assignedTo': 'me',
          if (name == 'Max') 'complete': 'yes',
        });
      }
      await database.saveRecord(RecordKind.tasks, {
        'title': 'Thank Luke for the book',
        'date': '2026-12-19',
        'assignedTo': 'sam',
      });
    });
    await tester.pumpWidget(
      MaterialApp(
        home: OptionalListPage(
          database: database,
          list: AppList.tasks,
          onChanged: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Arrange and buy'), findsNothing);
    expect(find.text('Christmas gifts'), findsOneWidget);
    expect(find.textContaining('2 still to buy · Due'), findsOneWidget);
    // Other tasks fit on one short line.
    expect(find.textContaining('· @sam'), findsOneWidget);
    expect(find.textContaining('Assigned to'), findsNothing);

    await tester.tap(find.text('Christmas gifts'));
    await tester.pumpAndSettle();
    expect(find.text('Occasion plan'), findsOneWidget);
    expect(find.text('Christmas'), findsWidgets);
  });
}
