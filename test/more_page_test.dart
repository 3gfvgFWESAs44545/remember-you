import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/features/home/home_page.dart';

void main() {
  testWidgets('More counts only the recommendations still to try', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1000);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeOptionalLists({AppList.recommendations});
      await database.saveRecord(RecordKind.recommendations, {
        'title': 'The Thursday Murder Club',
      });
      await database.saveRecord(RecordKind.recommendations, {
        'title': 'Bluey',
        'finished': 'yes',
      });
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('1 to try'), findsOneWidget);
  });

  testWidgets('a long page title stays on one line on a narrow phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    Future<double> titleHeight(String title) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PageHeader(
              title: title,
              actions: [
                for (var i = 0; i < 2; i++)
                  const SizedBox.square(dimension: 48),
              ],
            ),
          ),
        ),
      );
      return tester.getSize(find.byType(Highlighted)).height;
    }

    expect(await titleHeight('Recommendations'), await titleHeight('Home'));
  });
}
