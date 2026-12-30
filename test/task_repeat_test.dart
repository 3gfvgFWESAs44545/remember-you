import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/task_repeat.dart';
import 'package:remember_you/features/lists/optional_list_page.dart';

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
