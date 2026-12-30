import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/app/app_look.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/festive_art.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/settings/look_settings_page.dart';

class _FakeSwitcher extends AppIconSwitcher {
  _FakeSwitcher(this.changes);

  final List<AppIconColour> changes;

  @override
  bool get supported => true;

  @override
  Future<void> set(AppIconColour colour) async => changes.add(colour);
}

void main() {
  tearDown(() {
    appLook.value = defaultAppLook;
    festiveCards.value = true;
  });

  testWidgets('Festive cards can be turned off and on again', (tester) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    expect(await tester.runAsync(() => loadFestiveCards(database)), isTrue);
    await tester.pumpWidget(
      MaterialApp(home: LookSettingsPage(database: database)),
    );
    await tester.pumpAndSettle();
    final option = find.byKey(const ValueKey('festive-cards'));
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    for (final on in [false, true]) {
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(festiveCards.value, on);
      expect(tester.widget<SwitchListTile>(option).value, on);
      expect(await tester.runAsync(() => loadFestiveCards(database)), on);
    }
  });

  testWidgets('Look settings switches the app icon and accent colour', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    final changes = <AppIconColour>[];
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: appLook,
        builder: (context, look, _) => MaterialApp(
          theme: rememberYouTheme(look.effectiveAccent),
          home: LookSettingsPage(
            database: database,
            switcher: _FakeSwitcher(changes),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('APP ICON'), findsOneWidget);
    expect(find.text('Light · Ink blue'), findsOneWidget);
    expect(find.bySemanticsLabel('Highlighter app icon'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Washi green app icon'));
    await tester.pumpAndSettle();
    expect(changes, [AppIconColour.washi]);
    expect(find.text('Your icon will update in a moment.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('open-theme')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Match the app icon'));
    await tester.pumpAndSettle();
    final saved = await tester.runAsync(() => loadAppLook(database));
    expect(saved!.icon, AppIconColour.washi);
    expect(saved.matchIcon, isTrue);
    expect(
      Theme.of(tester.element(find.text('Theme').first)).colorScheme.primary,
      AccentColour.washi.colour,
    );
  });
}
