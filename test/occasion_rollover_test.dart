import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/data/occasion_rollover.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/occasions/planning_page.dart';

Map<String, String> christmas({Map<String, String> extra = const {}}) => {
  'title': 'Christmas',
  'date': '2026-12-25',
  'recurrence': 'Yearly',
  ...extra,
};

void main() {
  group('a repeating occasion', () {
    test('stays put on the day and moves on the day after', () {
      final fields = christmas(
        extra: {
          'tasks': writeOccasionTasks([
            (title: 'Order the turkey', done: true),
            (title: 'Post the cards', done: false),
          ]),
        },
      );
      expect(movedOnOccasion(fields, DateTime(2026, 12, 25)), isNull);

      final moved = movedOnOccasion(fields, DateTime(2026, 12, 26))!;
      expect(moved['date'], '2027-12-25');
      expect(moved['occasionOccurrence'], '1');
      expect(moved['complete'], isNot('yes'));
      expect(readOccasionTasks(moved['tasks']).map((task) => task.done), [
        false,
        false,
      ]);
      // What was and wasn't done is kept as it was.
      final year = readPlanHistory(moved['planHistory']).single;
      expect(year.order, 0);
      expect(year.date, '2026-12-25');
      expect(year.tasks.map((task) => task.done), [true, false]);
      expect(movedOnOccasion(moved, DateTime(2026, 12, 26)), isNull);
    });

    test('follows its calendar rule', () {
      final easter = {
        'title': 'Easter',
        'date': '2026-04-05',
        'recurrence': easterRecurrence,
      };
      final moved = movedOnOccasion(easter, DateTime(2026, 4, 6))!;
      expect(moved['date'], '2027-03-28');
    });

    test('catches up after years away, counting each one', () {
      final moved = movedOnOccasion(christmas(), DateTime(2029, 1, 3))!;
      expect(moved['date'], '2029-12-25');
      expect(moved['occasionOccurrence'], '3');
    });

    test('keeps its notes with the year they were about', () {
      final moved = movedOnOccasion(christmas(), DateTime(2026, 12, 26))!;
      // Even with nothing planned, there's a year to add notes to.
      expect(readPlanHistory(moved['planHistory']).single.notes, isEmpty);

      final noted = movedOnOccasion(
        christmas(extra: {'notes': 'Order the turkey sooner'}),
        DateTime(2026, 12, 26),
      )!;
      expect(noted['notes'], isEmpty);
      expect(
        readPlanHistory(noted['planHistory']).single.notes,
        'Order the turkey sooner',
      );
    });
  });

  test('a one-off occasion is completed the day after', () {
    final party = {
      'title': 'Leaving party',
      'date': '2026-07-01',
      'recurrence': 'One-off',
    };
    expect(movedOnOccasion(party, DateTime(2026, 7, 1)), isNull);
    final moved = movedOnOccasion(party, DateTime(2026, 7, 2))!;
    expect(moved['complete'], 'yes');
    expect(moved['date'], '2026-07-01');
    expect(movedOnOccasion(moved, DateTime(2026, 7, 3)), isNull);
  });

  test('two household phones moving it on agree', () async {
    final results = <Map<String, String>>[];
    for (var phone = 0; phone < 2; phone++) {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, christmas());
      final now = DateTime(2026, 12, 26, 9 + phone);
      expect(await moveOccasionsOn(database, now: now), 1);
      expect(await moveOccasionsOn(database, now: now), 0);
      results.add(
        (await database.loadRecords(RecordKind.occasions)).single.fields,
      );
    }
    expect(results.first, results.last);
  });

  testWidgets('Home moves past occasions on and never calls them overdue', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 1600);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = dateValue(DateUtils.addDaysToDate(today, -1));
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Street party',
        'date': yesterday,
        'recurrence': 'Yearly',
        'tasks': writeOccasionTasks([(title: 'Bunting', done: true)]),
      });
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Leaving do',
        'date': yesterday,
        'recurrence': 'One-off',
      });
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Family lunch',
        'date': dateValue(today),
        'recurrence': 'Yearly',
      });
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();

    final nextUp = find.byKey(const ValueKey('home-next-up'));
    expect(
      find.descendant(of: nextUp, matching: find.text('Family lunch')),
      findsOneWidget,
    );
    expect(find.text('It’s happening right now!'), findsOneWidget);
    // The yearly one waits further down for next year; the one-off is done.
    expect(find.text('Street party'), findsOneWidget);
    expect(find.text('Leaving do'), findsNothing);
    expect(
      find.textContaining(RegExp('overdue', caseSensitive: false)),
      findsNothing,
    );
  });

  testWidgets('a finished one-off is on again once it has a new date', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    final today = DateUtils.dateOnly(DateTime.now());
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Leaving do',
        'date': dateValue(DateUtils.addDaysToDate(today, -1)),
        'recurrence': 'One-off',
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
    expect(find.textContaining('Completed'), findsOneWidget);
    expect(find.textContaining('Overdue'), findsNothing);

    await tester.tap(find.text('Leaving do'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit occasion'));
    await tester.pumpAndSettle();
    // Repeating it gives it a date to come, which switches it back on.
    await tester.tap(find.text('One-off'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yearly').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('Completed'), findsNothing);
    final saved = (await tester.runAsync(
      () => database.loadRecords(RecordKind.occasions),
    ))!.single.fields;
    expect(saved['complete'], isNot('yes'));
    expect(DateTime.parse(saved['date']!).isAfter(today), isTrue);
  });
}
