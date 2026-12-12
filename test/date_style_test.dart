import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/app/date_style.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/settings/look_settings_page.dart';

void main() {
  tearDown(() => americanDates.value = false);

  test('short dates put the day or the month first', () {
    final date = DateTime(2026, 12, 16);
    expect(shortDayDate(date), 'Wed 16 Dec');
    americanDates.value = true;
    expect(shortDayDate(date), 'Wed, Dec 16');
  });

  testWidgets('American dates can be switched on in Look settings', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 2400);
    addTearDown(tester.view.reset);
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: americanDates,
        builder: (context, _, _) => MaterialApp(
          locale: dateLocale,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('en', 'GB'), Locale('en', 'US')],
          home: Builder(
            builder: (context) => Column(
              children: [
                Text(
                  MaterialLocalizations.of(
                    context,
                  ).formatShortDate(DateTime(2026, 12, 24)),
                  key: const ValueKey('sample'),
                ),
                Expanded(child: LookSettingsPage(database: database)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    String sample() =>
        tester.widget<Text>(find.byKey(const ValueKey('sample'))).data!;
    expect(sample(), '24 Dec 2026');
    final toggle = find.byKey(const ValueKey('american-dates'));
    await tester.tap(toggle);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(americanDates.value, isTrue);
    expect(sample(), 'Dec 24, 2026');
    expect(
      await tester.runAsync(() => database.readSetting(americanDatesKey)),
      'yes',
    );
  });
}
