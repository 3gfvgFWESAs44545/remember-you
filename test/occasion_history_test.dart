import 'dart:convert';

import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/features/occasions/planning_page.dart';

import 'support/quick_add.dart';

void main() {
  testWidgets(
    'an occasion shows history by year, notes, gifts by person and saved ideas',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 1400);
      addTearDown(tester.view.reset);
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        await database.saveRecord(RecordKind.people, {'title': 'Emma'});
        final emma = (await database.loadRecords(RecordKind.people)).single;
        await database.saveRecord(RecordKind.occasions, {
          'title': 'Christmas',
          'date': dateValue(OccasionPreset.christmas.nextDate(DateTime.now())),
          'recurrence': 'Yearly',
          'occasionOccurrence': '2',
          'planHistory': jsonEncode([
            {
              'order': 0,
              'date': '2024-12-25',
              'tasks': [
                {'title': 'Book the restaurant', 'done': true},
              ],
            },
            {
              'order': 1,
              'date': '2025-12-25',
              'tasks': [
                {'title': 'Order the turkey', 'done': true},
              ],
            },
          ]),
        });
        final christmas = (await database.loadRecords(
          RecordKind.occasions,
        )).single;
        Future<void> gift(String title, int occurrence, String status) =>
            database.saveRecord(RecordKind.gifts, {
              'title': title,
              'person': 'Emma',
              'personId': '${emma.id}',
              'occasion': 'Christmas',
              'occasionId': '${christmas.id}',
              'occasionOccurrence': '$occurrence',
              'status': status,
            });
        await gift('Scarf', 1, 'Bought');
        await gift('Board game', 2, 'Idea');
        await database.saveRecord(RecordKind.gifts, {
          'title': 'Pottery class',
          'person': 'Emma',
          'personId': '${emma.id}',
          'status': 'Idea',
        });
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
      await tester.tap(find.text('Christmas'));
      await tester.pumpAndSettle();

      // Gifts sit under each person's name, and both lists fold away.
      expect(find.text('Emma'), findsOneWidget);
      expect(find.text('Board game'), findsOneWidget);
      await tester.tap(find.text('Gifts'));
      await tester.pumpAndSettle();
      expect(find.text('Board game'), findsNothing);
      await tester.tap(find.text('Gifts'));
      await tester.pumpAndSettle();

      // History opens on last year and steps back a year.
      await tester.tap(find.byTooltip('History'));
      await tester.pumpAndSettle();
      expect(find.text('Christmas 2025'), findsOneWidget);
      expect(find.text('Scarf'), findsOneWidget);
      expect(find.text('Order the turkey'), findsOneWidget);
      await tester.tap(find.byTooltip('Earlier'));
      await tester.pumpAndSettle();
      expect(find.text('Christmas 2024'), findsOneWidget);
      expect(find.text('Book the restaurant'), findsOneWidget);
      expect(find.text('Scarf'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Notes.
      await tester.tap(find.text('Add notes'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Dinner at Mum’s');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Dinner at Mum’s'), findsOneWidget);

      // A saved idea can be added to Christmas.
      await quickAdd(tester, 'gift');
      expect(find.text('Use a saved idea?'), findsOneWidget);
      await tester.tap(find.text('Pottery class'));
      await tester.pumpAndSettle();
      expect(find.text('Pottery class'), findsOneWidget);
      final pottery = (await tester.runAsync(
        () => database.loadRecords(RecordKind.gifts),
      ))!.singleWhere((gift) => gift.fields['title'] == 'Pottery class');
      expect(pottery.fields['occasionOccurrence'], '2');

      // Each gift can be deleted from the plan.
      await tester.tap(find.byTooltip('Delete Board game'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Board game'), findsNothing);
    },
  );

  testWidgets('the year that just passed takes notes and last changes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 1600);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    final yesterday = DateUtils.addDaysToDate(
      DateUtils.dateOnly(DateTime.now()),
      -1,
    );
    final label = 'Street party ${yesterday.year}';
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Street party',
        'date': dateValue(yesterday),
        'recurrence': 'Yearly',
        'tasks': writeOccasionTasks([(title: 'Hang the bunting', done: false)]),
      });
      final party = (await database.loadRecords(RecordKind.occasions)).single;
      await database.saveRecord(RecordKind.gifts, {
        'title': 'Plant pot',
        'status': 'Idea',
        ...giftOccasionFields(party),
      });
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
    await tester.tap(find.text('Street party'));
    await tester.pumpAndSettle();
    expect(find.text('Plant pot'), findsNothing);

    // The plan offers to add notes while it's fresh.
    await tester.tap(find.text('Add notes about $label'));
    await tester.pumpAndSettle();
    expect(find.text(label), findsOneWidget);
    await tester.tap(find.text('Add notes to look back on next time'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Borrow more chairs');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Borrow more chairs'), findsOneWidget);

    // Its tasks and gifts can still be ticked off.
    await tester.tap(find.text('Hang the bunting'));
    await tester.pumpAndSettle();
    expect(find.text('Not done'), findsNothing);
    await tester.tap(find.text('Plant pot'));
    await tester.pumpAndSettle();
    expect(find.text('Not bought'), findsNothing);
    // The + adds to the year showing, not next year's plan.
    await quickAdd(tester, 'task');
    await tester.enterText(find.byType(TextField), 'Hire a gazebo');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Hire a gazebo'), findsOneWidget);
    await quickAdd(tester, 'gift');
    await tester.enterText(find.byType(TextFormField).first, 'Jam');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save gift idea'));
    await tester.pumpAndSettle();
    expect(find.text('Jam'), findsOneWidget);

    // Next year's plan shows the notes and starts fresh.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Notes from $label'), findsOneWidget);
    expect(find.text('Borrow more chairs'), findsOneWidget);
    expect(find.text('Hire a gazebo'), findsNothing);
    expect(find.text('Jam'), findsNothing);
    expect(find.text('1 thing left to do'), findsOneWidget);
    expect(find.text('Add notes'), findsOneWidget);

    final saved = (await tester.runAsync(
      () => database.loadRecords(RecordKind.occasions),
    ))!.single.fields;
    final year = readPlanHistory(saved['planHistory']).single;
    expect(year.notes, 'Borrow more chairs');
    expect(year.tasks.map((task) => (task.title, task.done)), [
      ('Hang the bunting', true),
      ('Hire a gazebo', true),
    ]);
  });

  testWidgets('a past birthday keeps changes made in History', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 1600);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    final next = DateUtils.addDaysToDate(
      DateUtils.dateOnly(DateTime.now()),
      40,
    );
    final last = next.year - 1;
    late final int emma;
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.people, {
        'title': 'Emma',
        'date': dateValue(DateTime(1990, next.month, next.day)),
        'birthdayTaskYear': '$last',
        'birthdayTasks': writeOccasionTasks([
          (title: 'Bake a cake', done: false),
        ]),
      });
      emma = (await database.loadRecords(RecordKind.people)).single.id;
    });
    await tester.pumpWidget(
      MaterialApp(
        home: PlanningPage(
          database: database,
          kind: RecordKind.people,
          openBirthdayId: emma,
          title: 'Occasions',
          icon: Icons.event,
          tint: Colors.green,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bake a cake'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Starting this year's list doesn't undo it.
    await quickAdd(tester, 'task');
    await tester.enterText(find.byType(TextField), 'Post a card');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final fields = (await tester.runAsync(
      () => database.loadRecords(RecordKind.people),
    ))!.single.fields;
    final year = readPlanHistory(fields['birthdayTaskHistory']).single;
    expect(year.order, last);
    expect(year.tasks.single.done, isTrue);
  });
}
