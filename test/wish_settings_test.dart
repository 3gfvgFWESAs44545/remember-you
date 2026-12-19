import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/lists/wish_settings_page.dart';

void main() {
  testWidgets('Wish List settings remember the sharing default', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(
      MaterialApp(home: WishSettingsPage(database: database)),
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
