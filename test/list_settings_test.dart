import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/lists/list_settings_page.dart';

void main() {
  testWidgets('Catch Up settings change how often to catch up', (tester) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(
      MaterialApp(
        home: ListSettingsPage(database: database, list: OptionalList.catchUp),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Catch Up settings'), findsOneWidget);
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 months').last);
    await tester.pumpAndSettle();
    final days = await tester.runAsync(() => loadCatchUpDefaultDays(database));
    expect(days, 60);
  });

  testWidgets('Wish List settings remember the sharing default', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(
      MaterialApp(
        home: ListSettingsPage(database: database, list: OptionalList.wishes),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share new wishes with the household'));
    await tester.pumpAndSettle();
    final share = await tester.runAsync(
      () => loadWishesShareByDefault(database),
    );
    expect(share, isTrue);
  });
}
