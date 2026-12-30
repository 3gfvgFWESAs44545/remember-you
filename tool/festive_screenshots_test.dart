// Renders the festive Next up cards to PNGs, to check them after changing a
// drawing. Not part of the test suite: run with
//   flutter test --update-goldens tool/festive_screenshots_test.dart
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/app_look.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/palette.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/features/home/home_page.dart';

final _today = DateUtils.dateOnly(DateTime.now());

/// Each title, and the age for a birthday.
const _cards = <(String, String, int?)>[
  ('new-year', 'New Year’s Day', null),
  ('valentines', 'Valentine’s Day', null),
  ('st-patricks', 'St Patrick’s Day', null),
  ('mothers-day', 'Mother’s Day', null),
  ('easter', 'Easter', null),
  ('fathers-day', 'Father’s Day', null),
  ('halloween', 'Halloween', null),
  ('bonfire-night', 'Bonfire Night', null),
  ('thanksgiving', 'Thanksgiving', null),
  ('christmas', 'Christmas', null),
  ('boxing-day', 'Boxing Day', null),
  ('anniversary', 'Our anniversary', null),
  ('birthday', 'Emma', 34),
  ('birthday-60', 'Dad', 60),
  ('birthday-100', 'Nan', 100),
  ('birthday-1', 'Isla', 1),
  ('birthday-long', 'Alexandra Featherstone', 21),
  ('other', 'Summer party', null),
];

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
    );
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT']!;
    await _font(appFont, [
      for (final weight in [400, 500, 600, 700, 800])
        'assets/fonts/PlusJakartaSans-$weight.ttf',
    ]);
    await _font('MaterialIcons', [
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
  });

  Future<void> shoot(
    WidgetTester tester,
    String name,
    String title, {
    int? age,
    required bool dark,
    bool black = false,
    int days = 5,
    Size size = const Size(390, 420),
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    final due = DateUtils.addDaysToDate(_today, days);
    final tasks = days == 0
        ? <String, String>{}
        : {
            'tasks':
                '[{"title":"Send cards","done":true},{"title":"Order the food","done":false}]',
          };
    await tester.runAsync(() async {
      await database.initialize();
      if (age != null) {
        await database.saveRecord(RecordKind.people, {
          'title': title,
          'date': dateValue(DateTime(due.year - age, due.month, due.day)),
        });
      } else {
        await database.saveRecord(RecordKind.occasions, {
          'title': title,
          'date': dateValue(due),
          'recurrence': 'Yearly',
          ...tasks,
        });
      }
    });
    palette = buildPalette(
      dark: dark,
      black: black,
      accent: AccentColour.washi,
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: rememberYouThemeFor(palette),
        home: HomePage(database: database),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../build/festive/$name.png'),
    );
    await tester.pumpWidget(const SizedBox());
  }

  for (final (name, title, age) in _cards) {
    testWidgets(name, (tester) async {
      for (final dark in [true, false]) {
        final shade = dark ? 'dark' : 'light';
        await shoot(tester, '$shade-$name', title, age: age, dark: dark);
        await shoot(
          tester,
          '$shade-$name-today',
          title,
          age: age,
          dark: dark,
          days: 0,
        );
      }
    });
  }

  testWidgets('other sizes', (tester) async {
    const tablet = Size(800, 420);
    for (final title in ['Christmas', 'Easter']) {
      final key = title.toLowerCase();
      await shoot(tester, 'tablet-$key', title, dark: true, size: tablet);
      await shoot(tester, 'home-$key', title, dark: true);
      await shoot(tester, 'black-$key', title, dark: true, black: true);
    }
  });
}
