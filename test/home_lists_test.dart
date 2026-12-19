import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/home/home_page.dart';

void main() {
  testWidgets(
    'Home shows Shopping and Tasks only when they have things to do',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1400);
      addTearDown(tester.view.reset);
      final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        await database.writeOptionalLists({OptionalList.tasks});
      });
      await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
      await tester.pumpAndSettle();
      expect(find.text('Your lists'), findsNothing);

      await tester.runAsync(() async {
        await database.quickAddItem('Milk', 'Dairy');
        await database.quickAddItem('Bread', 'Bakery');
        await database.saveRecord(RecordKind.tasks, {
          'title': 'Water the plants',
          'date': dateValue(DateTime.now()),
        });
        await database.saveRecord(RecordKind.tasks, {
          'title': 'Old task',
          'complete': 'yes',
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          home: HomePage(key: UniqueKey(), database: database),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your lists'), findsOneWidget);
      expect(find.text('2 to get'), findsOneWidget);
      expect(find.text('1 due today'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('home-list-shopping')));
      await tester.pumpAndSettle();
      expect(find.text('Milk'), findsOneWidget);
    },
  );

  testWidgets('Add gift idea on the Next up card adds to that plan', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1000);
    addTearDown(tester.view.reset);
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      final birthday = DateUtils.addDaysToDate(DateTime.now(), 5);
      await database.saveRecord(RecordKind.people, {
        'title': 'Emma Reed',
        'date': dateValue(DateTime(1990, birthday.month, birthday.day)),
      });
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    expect(find.text('NEXT UP · IN 5 DAYS'), findsOneWidget);
    expect(find.text('Open Emma’s page'), findsOneWidget);
    await tester.tap(find.text('Add gift idea'));
    await tester.pumpAndSettle();
    // The gift flow opens over Emma's birthday plan.
    expect(find.text('Birthday plan', skipOffstage: false), findsOneWidget);
    expect(find.text('Private surprise'), findsOneWidget);
  });
}
