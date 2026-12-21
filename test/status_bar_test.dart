import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/features/home/home_page.dart';

/// The top of the highest visible text on screen.
double _topOfText(WidgetTester tester) => find
    .byType(Text)
    .hitTestable()
    .evaluate()
    .map(
      (element) =>
          tester.getTopLeft(find.byElementPredicate((e) => e == element)).dy,
    )
    .reduce((a, b) => a < b ? a : b);

void main() {
  testWidgets('no screen draws under the status bar', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    tester.view.padding = const FakeViewPadding(top: 40, bottom: 20);
    tester.view.viewPadding = const FakeViewPadding(top: 40, bottom: 20);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeOptionalLists({
        AppList.tasks,
        AppList.wishes,
        AppList.recommendations,
      });
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    final seen = <String, double>{'Home': _topOfText(tester)};

    for (final label in ['Occasions', 'People', 'More']) {
      await tester.tap(find.text(label).hitTestable().last);
      await tester.pumpAndSettle();
      seen[label] = _topOfText(tester);
    }
    for (final list in [
      'Shopping',
      'Tasks',
      'Life Admin',
      'Wish List',
      'Recommendations',
    ]) {
      await tester.tap(find.text('More').hitTestable().last);
      await tester.pumpAndSettle();
      final entry = find.text(list).hitTestable();
      await tester.scrollUntilVisible(
        entry.first,
        200,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await tester.tap(entry.first);
      await tester.pumpAndSettle();
      seen[list] = _topOfText(tester);
    }
    expect(
      seen.entries.where((entry) => entry.value < 40).map((e) => e.key),
      isEmpty,
      reason: '$seen',
    );
  });
}
