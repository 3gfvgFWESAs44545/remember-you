import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/planning/life_admin_steps.dart';
import 'package:remember_you/features/planning/planning_page.dart';

void main() {
  testWidgets('Life Admin shows the next step and lets you tick it off', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      final today = DateUtils.dateOnly(DateTime.now());
      await database.saveRecord(RecordKind.renewals, {
        'title': 'Car insurance',
        'date': dateValue(DateUtils.addDaysToDate(today, 10)),
        'recurrence': 'Yearly',
        'cost': '£425',
      });
    });
    await tester.pumpWidget(
      MaterialApp(
        home: PlanningPage(
          database: database,
          kind: RecordKind.renewals,
          title: 'Life Admin',
          icon: Icons.event_repeat,
          tint: Colors.blue,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Next: Check this year’s renewal price'), findsOneWidget);
    expect(find.text('0 of 4 steps done'), findsOneWidget);
    expect(find.text('DUE SOON'), findsOneWidget);
    expect(
      find.byTooltip('Life Admin settings: types, reminders, costs'),
      findsOneWidget,
    );
    await tester.tap(find.text('Car insurance'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('What to do now', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.text('Check this year’s renewal price').last);
    await tester.pumpAndSettle();
    final saved = await tester.runAsync(
      () => database.loadRecords(RecordKind.renewals),
    );
    final steps = await tester.runAsync(
      () => lifeAdminStepsFor(database, saved!.single.fields),
    );
    expect(steps!.where((step) => !step.done).first.title, 'Get 3 quotes');
  });

  testWidgets('Home warns about Life Admin that is due soon', (tester) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      final today = DateUtils.dateOnly(DateTime.now());
      await database.saveRecord(RecordKind.renewals, {
        'title': 'MOT',
        'date': dateValue(DateUtils.addDaysToDate(today, 3)),
        'recurrence': 'Yearly',
      });
      // Something sooner takes the Next up card, so the MOT gets a heads up.
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Lunch with Sam',
        'date': dateValue(DateUtils.addDaysToDate(today, 1)),
        'recurrence': 'One-off',
      });
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Heads up: MOT is due in 3 days. Next: Book the MOT.',
        findRichText: true,
      ),
      findsOneWidget,
    );

    await tester.runAsync(
      () => database.writeSetting(lifeAdminOnHomeKey, 'no'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HomePage(key: UniqueKey(), database: database),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Heads up', findRichText: true), findsNothing);
    expect(find.text('MOT'), findsNothing);
  });
}
