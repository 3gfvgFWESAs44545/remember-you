import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/home/home_page.dart';

void main() {
  test('Thanksgiving and St Patrick’s Day recur on their calendar dates', () {
    expect(OccasionPreset.thanksgiving.inYear(2026), DateTime(2026, 11, 26));
    expect(OccasionPreset.thanksgiving.inYear(2027), DateTime(2027, 11, 25));
    expect(OccasionPreset.stPatricks.inYear(2027), DateTime(2027, 3, 17));
  });

  testWidgets('persistent dock opens Settings, People and quick-add forms', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Life Admin'), findsOneWidget);
    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Shopping'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    await tester.tap(find.text('Occasions'));
    await tester.pumpAndSettle();
    expect(
      find.text('Give yourself time to plan for the dates that matter.'),
      findsOneWidget,
    );
    expect(find.byType(BackButton), findsNothing);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Quick add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shopping list item'));
    await tester.pumpAndSettle();
    expect(find.text('Add shopping item'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    for (final (action, editor) in [
      ('Gift idea', 'What’s the gift idea?'),
      ('Person', 'Add person'),
    ]) {
      await tester.tap(find.byTooltip('Quick add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(find.text(editor), findsOneWidget);
      if (action == 'Gift idea') {
        await tester.tap(find.byTooltip('Cancel gift idea'));
      } else {
        await tester.tap(find.text('Cancel'));
      }
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byTooltip('Quick add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Life Admin reminder'));
    await tester.pumpAndSettle();
    expect(find.text('Custom reminder'), findsOneWidget);
    await tester.tap(find.text('Boiler service').last);
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(TextFormField, 'Boiler service'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Quick add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Occasion'));
    await tester.pumpAndSettle();
    expect(find.text('Add an occasion'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Thanksgiving'),
      250,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('occasion-presets')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.text('Thanksgiving'));
    await tester.pumpAndSettle();
    expect(find.text('US Thanksgiving'), findsOneWidget);
  });
}
