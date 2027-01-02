import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/task_repeat.dart';
import 'package:remember_you/features/lists/optional_list_page.dart';
import 'package:remember_you/features/lists/repeat_options.dart';

void main() {
  test('repeat rules parse, label and find the next date', () {
    expect(TaskRepeat.parse('weekly:4')!.label, 'Every Thursday');
    expect(TaskRepeat.parse('every:3')!.label, 'Every 3 days');
    expect(TaskRepeat.parse('nonsense'), isNull);
    // Thursday 11 December 2026 → Thursday 18 December.
    expect(
      TaskRepeat.parse('weekly:4')!.next(DateTime(2026, 12, 11)),
      DateTime(2026, 12, 17),
    );
    expect(
      TaskRepeat.parse('weekly:1,4')!.next(DateTime(2026, 12, 14)),
      DateTime(2026, 12, 17),
    );
    expect(const Monthly().next(DateTime(2026, 1, 31)), DateTime(2026, 2, 28));
    expect(const Yearly().next(DateTime(2028, 2, 29)), DateTime(2029, 2, 28));
  });

  test('ticking a repeating task keeps history and brings it back', () async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await database.initialize();
    await database.saveRecord(RecordKind.tasks, {
      'title': 'Water the plants',
      'date': '2026-12-10',
      'repeat': 'every:3',
      'complete': 'no',
    });
    final task = (await database.loadRecords(RecordKind.tasks)).single;
    await completeTask(
      database,
      task,
      repeatFromDone: false,
      now: DateTime(2026, 12, 11),
    );
    final tasks = await database.loadRecords(RecordKind.tasks);
    expect(tasks, hasLength(2));
    expect(tasks.first.fields['complete'], 'yes');
    expect(tasks.first.fields['completedAt'], '2026-12-11');
    expect(tasks.last.fields['complete'], 'no');
    expect(tasks.last.fields['date'], '2026-12-13');

    await completeTask(
      database,
      tasks.last,
      repeatFromDone: true,
      now: DateTime(2026, 12, 12),
    );
    final latest = (await database.loadRecords(RecordKind.tasks)).last;
    expect(latest.fields['date'], '2026-12-15');
  });

  DateTime day(String date) => DateTime.parse(date);

  test('detailed repeats keep their value, label and dates', () {
    for (final (value, label, from, next) in [
      // Saturday 2 January 2027 is the first weekend.
      (
        'weekly*4:6;due',
        'Every 4 weeks on Saturday',
        '2027-01-02',
        '2027-01-30',
      ),
      ('weekly*2:1,4', 'Every 2 weeks on Mon, Thu', '2027-01-04', '2027-01-07'),
      ('weekly*2:1,4', 'Every 2 weeks on Mon, Thu', '2027-01-07', '2027-01-18'),
      ('monthly:3;due', 'Monthly on the 3rd', '2027-01-03', '2027-02-03'),
      ('monthly:last', 'Monthly on the last day', '2027-02-28', '2027-03-31'),
      (
        'monthly*3:30',
        'Every 3 months on the 30th',
        '2026-11-30',
        '2027-02-28',
      ),
      (
        'monthly:1-weekend',
        'Monthly on the first weekend',
        '2027-01-02',
        '2027-02-06',
      ),
      (
        'monthly:last-5',
        'Monthly on the last Friday',
        '2027-01-29',
        '2027-02-26',
      ),
      // Started on the Sunday of the last weekend in January.
      (
        'monthly:last-weekend',
        'Monthly on the last weekend',
        '2026-02-01',
        '2026-02-28',
      ),
      ('yearly*2', 'Every 2 years', '2027-01-02', '2029-01-02'),
      (
        'monthly;done',
        'Monthly, from when it’s done',
        '2027-01-02',
        '2027-02-02',
      ),
    ]) {
      final repeat = TaskRepeat.parse(value)!;
      expect(repeat.value, value);
      expect(repeat.label, label);
      expect(repeat.next(day(from)), day(next), reason: '$value from $from');
    }
    for (final value in [
      'monthly:0',
      'monthly:32',
      'monthly:5-6',
      'monthly:1-0',
      'monthly:x',
      'monthly:',
      'weekly*0',
      'weekly*x',
      'daily;later',
      'daily;due;done',
    ]) {
      expect(TaskRepeat.parse(value), isNull, reason: value);
    }
  });

  test('a repeat starts on the first day it can fall on', () {
    for (final (value, from, first) in [
      ('daily', '2027-01-02', '2027-01-02'),
      ('weekly*4:3', '2027-01-02', '2027-01-06'),
      ('monthly:3', '2027-01-02', '2027-01-03'),
      ('monthly:1', '2027-01-02', '2027-02-01'),
      ('monthly:1-weekend', '2027-01-02', '2027-01-02'),
      ('monthly:1-weekend', '2027-01-03', '2027-01-03'),
      ('monthly:1-weekend', '2027-01-04', '2027-02-06'),
      // A Sunday that starts a month belongs to the month before.
      ('monthly:1-weekend', '2026-02-01', '2026-02-07'),
    ]) {
      expect(
        TaskRepeat.parse(value)!.firstFrom(day(from)),
        day(first),
        reason: '$value from $from',
      );
    }
  });

  test('ticking one off late keeps to the schedule', () async {
    for (final (value, due, ticked, next) in [
      // A little late, or early.
      ('monthly:1-weekend;due', '2027-01-02', '2027-01-20', '2027-02-06'),
      ('monthly:1-weekend;due', '2027-02-06', '2027-01-30', '2027-03-06'),
      ('weekly*4:6;due', '2027-01-02', '2027-01-19', '2027-01-30'),
      // So late that the next one has come round: that's still to do.
      ('monthly:1-weekend;due', '2027-01-02', '2027-02-10', '2027-02-06'),
      ('monthly:3;due', '2027-01-03', '2027-02-03', '2027-02-03'),
      // Missed ones don't pile up.
      ('monthly:3;due', '2027-01-03', '2027-05-20', '2027-05-03'),
      ('monthly;done', '2027-01-03', '2027-01-20', '2027-02-20'),
      ('weekly*4;done', '2027-01-03', '2027-01-20', '2027-02-17'),
    ]) {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      await database.saveRecord(RecordKind.tasks, {
        'title': 'Check the car',
        'date': due,
        'repeat': value,
        'complete': 'no',
      });
      await completeTask(
        database,
        (await database.loadRecords(RecordKind.tasks)).single,
        // The task's own choice comes before the setting.
        repeatFromDone: value.endsWith(';due'),
        now: day(ticked),
      );
      final tasks = await database.loadRecords(RecordKind.tasks);
      expect(tasks, hasLength(2));
      expect(tasks.last.fields['date'], next, reason: '$value ticked $ticked');
    }
  });

  group('putting a repeating task back', () {
    Future<AppDatabase> ticked(Map<String, String> fields) async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      await database.saveRecord(RecordKind.tasks, {
        'title': 'Clean the oven',
        'repeat': 'monthly',
        'complete': 'no',
        ...fields,
      });
      await setTaskDone(
        database,
        (await database.loadRecords(RecordKind.tasks)).single,
        true,
      );
      expect(await database.loadRecords(RecordKind.tasks), hasLength(2));
      return database;
    }

    Future<List<HouseholdRecord>> putBack(AppDatabase database) async {
      final done = (await database.loadRecords(
        RecordKind.tasks,
      )).firstWhere((task) => task.fields['complete'] == 'yes');
      await setTaskDone(database, done, false);
      return database.loadRecords(RecordKind.tasks);
    }

    test('takes away the next one', () async {
      for (final date in ['', '2026-12-10', '2099-01-31']) {
        final database = await ticked({'date': date});
        // Counting from the other date since doesn't matter.
        await database.writeSetting(tasksRepeatFromKey, 'done');
        final task = (await putBack(database)).single;
        expect(task.fields['complete'], 'no');
        expect(task.fields['date'], date);
      }
    });

    test('keeps the next one once it has been changed', () async {
      final database = await ticked({'date': '2026-12-10'});
      final next = (await database.loadRecords(RecordKind.tasks)).last;
      await database.saveRecord(RecordKind.tasks, {
        ...next.fields,
        'notes': 'Buy cleaner first',
      }, id: next.id);
      expect(await putBack(database), hasLength(2));
    });

    test('leaves other tasks alone', () async {
      final database = await ticked({'date': '2026-12-10'});
      final next = (await database.loadRecords(RecordKind.tasks)).last;
      await database.saveRecord(RecordKind.tasks, {
        ...next.fields,
        'title': 'Clean the fridge',
      });
      expect(
        (await putBack(database)).map((task) => task.fields['title']),
        unorderedEquals(['Clean the oven', 'Clean the fridge']),
      );
    });
  });

  group('the first date of a repeating task', () {
    Future<AppDatabase> open(
      WidgetTester tester, {
      Map<String, String>? task,
    }) async {
      await tester.binding.setSurfaceSize(const Size(390, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(database.initialize);
      if (task != null) await database.saveRecord(RecordKind.tasks, task);
      await tester.pumpWidget(
        MaterialApp(
          home: OptionalListPage(
            database: database,
            list: AppList.tasks,
            onChanged: () async {},
            addOnOpen: task == null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return database;
    }

    Future<void> repeat(WidgetTester tester, String from, String to) async {
      await tester.tap(find.text(from));
      await tester.pumpAndSettle();
      await tester.tap(find.text(to).last);
      await tester.pumpAndSettle();
    }

    bool chosen(WidgetTester tester, String label) => tester
        .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
        .selected;

    Future<Map<String, String>> save(
      WidgetTester tester,
      AppDatabase database, [
      String button = 'Save task',
    ]) async {
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      return (await database.loadRecords(RecordKind.tasks)).single.fields;
    }

    final today = dateOnly(DateTime.now());

    testWidgets('is today unless one is picked', (tester) async {
      final database = await open(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'What needs doing?'),
        'Clean the oven',
      );
      expect(chosen(tester, 'No date'), isTrue);
      await repeat(tester, 'Doesn’t repeat', 'Monthly');
      expect(chosen(tester, 'Today'), isTrue);

      // Turning the repeat off again takes the date it added away.
      await repeat(tester, 'Monthly', 'Doesn’t repeat');
      expect(chosen(tester, 'No date'), isTrue);

      await repeat(tester, 'Doesn’t repeat', 'Monthly');
      final task = await save(tester, database);
      expect(task['date'], dateValue(today));
      expect(task['repeat'], 'monthly:${OnDate(today.day).value};due');
    });

    testWidgets('leaves a picked date alone', (tester) async {
      final database = await open(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'What needs doing?'),
        'Clean the oven',
      );
      await tester.tap(find.text('Tomorrow'));
      await tester.pumpAndSettle();
      await repeat(tester, 'Doesn’t repeat', 'Monthly');
      expect(chosen(tester, 'Tomorrow'), isTrue);

      // No date turns the repeat off.
      await tester.tap(find.text('No date'));
      await tester.pumpAndSettle();
      expect(find.text('Doesn’t repeat'), findsOneWidget);
      final task = await save(tester, database);
      expect(task['date'], '');
      expect(task['repeat'], '');
    });

    testWidgets('follows the chosen weekdays', (tester) async {
      final database = await open(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'What needs doing?'),
        'Bins out',
      );
      await repeat(tester, 'Doesn’t repeat', 'Weekly');
      final later = DateTime(today.year, today.month, today.day + 3);
      for (final day in [later, today]) {
        await tester.tap(find.byTooltip(Weekly.names[day.weekday - 1]));
        await tester.pumpAndSettle();
      }
      final task = await save(tester, database);
      expect(task['repeat'], 'weekly:${later.weekday};due');
      expect(task['date'], dateValue(later));
    });

    testWidgets('follows a monthly weekend every few months', (tester) async {
      final database = await open(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'What needs doing?'),
        'Check the car',
      );
      await repeat(tester, 'Doesn’t repeat', 'Monthly');
      // The extra choices stay out of the way until they're wanted.
      expect(find.text('A weekday or weekend'), findsNothing);
      await repeat(tester, 'Monthly', 'Custom…');
      await tester.tap(find.text('A weekday or weekend'));
      await tester.pumpAndSettle();
      for (final (key, label) in [
        ('repeat-week', 'first'),
        ('repeat-weekday', 'weekend'),
      ]) {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.byTooltip('Further apart'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Further apart'));
      await tester.pumpAndSettle();
      expect(find.text('Every 2 months on the first weekend'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      // The task says what was chosen.
      expect(find.text('Every 2 months on the first weekend'), findsOneWidget);
      expect(find.text('Custom…'), findsOneWidget);
      final task = await save(tester, database);
      expect(task['repeat'], 'monthly*2:1-weekend;due');
      expect(
        task['date'],
        dateValue(
          const Monthly(on: OnWeekday(1, OnWeekday.weekend)).firstFrom(today),
        ),
      );
    });

    testWidgets('stays put when one is moved to another day', (tester) async {
      final database = await open(
        tester,
        task: {
          'title': 'Clean the oven',
          'date': '2099-01-03',
          'repeat': 'monthly:3;due',
          'complete': 'no',
        },
      );
      await tester.tap(find.text('Clean the oven'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit Clean the oven'));
      await tester.pumpAndSettle();
      expect(find.text('Monthly'), findsOneWidget);
      await tester.tap(find.text('Tomorrow'));
      await tester.pumpAndSettle();
      // Looking at the choices without changing them keeps that day too.
      await tester.tap(find.byType(RepeatSummary));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      final task = await save(tester, database, 'Save changes');
      expect(
        task['date'],
        dateValue(DateTime(today.year, today.month, today.day + 1)),
      );
      expect(task['repeat'], 'monthly:3;due');
    });

    testWidgets('can count from the day it’s done', (tester) async {
      final database = await open(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'What needs doing?'),
        'Water the plants',
      );
      await repeat(tester, 'Doesn’t repeat', 'Weekly');
      expect(find.byType(FilterChip), findsNWidgets(7));
      // Tapping the summary opens the same choices.
      await tester.tap(find.byType(RepeatSummary));
      await tester.pumpAndSettle();
      await tester.tap(find.text('The day I tick it'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(FilterChip), findsNothing);
      expect(
        find.textContaining('then a week after you tick it off'),
        findsOneWidget,
      );
      final task = await save(tester, database);
      expect(task['repeat'], 'weekly;done');
      expect(task['date'], dateValue(today));
    });

    testWidgets('is filled in when an older task is edited', (tester) async {
      final database = await open(
        tester,
        task: {
          'title': 'Clean the oven',
          'repeat': 'monthly',
          'complete': 'no',
        },
      );
      await tester.tap(find.text('Clean the oven'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit Clean the oven'));
      await tester.pumpAndSettle();
      final task = await save(tester, database, 'Save changes');
      expect(task['date'], dateValue(today));
    });
  });

  testWidgets('a task can be set to repeat from the editor', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(
      MaterialApp(
        home: OptionalListPage(
          database: database,
          list: AppList.tasks,
          onChanged: () async {},
          addOnOpen: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'What needs doing?'),
      'Bins out',
    );
    await tester.tap(find.text('Doesn’t repeat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekly').last);
    await tester.pumpAndSettle();
    expect(find.byType(FilterChip), findsNWidgets(7));
    await tester.tap(find.text('Save task'));
    await tester.pumpAndSettle();
    final task = (await database.loadRecords(RecordKind.tasks)).single;
    expect(task.fields['repeat'], startsWith('weekly:'));
    expect(find.textContaining('↻ Every'), findsOneWidget);

    await tester.tap(find.byTooltip('Task options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow repeating tasks'));
    await tester.pumpAndSettle();
    expect(await database.readSetting(tasksAllowRepeatsKey), 'no');
  });
}
