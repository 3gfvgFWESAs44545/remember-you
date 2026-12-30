import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The tick box on the row called [title].
Finder tickBox(String title) => find.descendant(
  of: find.widgetWithText(ListTile, title),
  matching: find.byType(Checkbox),
);

/// Picks something from the ⋯ of whatever's open, such as "Past years".
Future<void> pickOption(
  WidgetTester tester,
  String title,
  String option,
) async {
  await tester.tap(find.byTooltip('Options for $title').hitTestable());
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, option).hitTestable());
  await tester.pumpAndSettle();
}

/// Opens the row called [title], then taps its pencil.
Future<void> openAndEdit(WidgetTester tester, String title) async {
  await tester.tap(find.widgetWithText(ListTile, title).last);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Edit $title').hitTestable());
  await tester.pumpAndSettle();
}

/// Opens the row called [title] and picks something from its ⋯.
Future<void> openAndPick(
  WidgetTester tester,
  String title,
  String option,
) async {
  await tester.tap(find.widgetWithText(ListTile, title).last);
  await tester.pumpAndSettle();
  await pickOption(tester, title, option);
}
