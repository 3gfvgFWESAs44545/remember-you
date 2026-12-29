import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/life_admin/life_admin_steps.dart';
import 'package:remember_you/features/recommendations/recommendations_page.dart';

void main() {
  test('renewal steps wait until their lead time', () {
    final steps = [
      planTask('Get 3 quotes'),
      planTask('Save the new documents'),
    ];
    final far = lifeAdminStepPlan(steps, {
      'title': 'Car insurance',
      'date': '2028-12-24',
    }, today: DateTime(2026, 12, 12));
    expect(far.now, isNull);
    expect(far.upcoming, 'Get 3 quotes');
    expect(far.startsOn, DateTime(2028, 11, 12));
    final close = lifeAdminStepPlan(steps, {
      'title': 'Car insurance',
      'date': '2027-01-10',
      'stepLeads': '{"Get 3 quotes": 14}',
    }, today: DateTime(2026, 12, 30));
    expect(close.now, 'Get 3 quotes');
  });

  testWidgets('people are suggested and ticking off adds a thank-you task', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeOptionalLists(AppList.optional.toSet());
      await database.saveRecord(RecordKind.people, {'title': 'Sam Patel'});
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: rememberYouTheme(),
        home: RecommendationsPage(database: database, addOnOpen: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Dune');
    await tester.enterText(find.byType(TextFormField).last, 'sa');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Sam Patel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('From Sam Patel'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    final tasks = await tester.runAsync(
      () => database.loadRecords(RecordKind.tasks),
    );
    expect(
      tasks!.single.fields['title'],
      'Thank Sam Patel for recommending Dune',
    );
    expect(tasks.single.fields['personId'], isNotEmpty);
    expect(find.text('Thank Sam Patel is on your Task List'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    final after = await tester.runAsync(
      () => database.loadRecords(RecordKind.tasks),
    );
    expect(after, isEmpty);
  });
}
