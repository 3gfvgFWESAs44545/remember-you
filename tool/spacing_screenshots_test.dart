// Renders the main screens in dark mode to check spacing. Not part of the
// test suite: run with
//   flutter test --update-goldens tool/spacing_screenshots_test.dart
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/palette.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/home/home_page.dart';

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
    );
  }
  await loader.load();
}

ThemeData _theme() {
  palette = buildPalette(dark: true);
  return rememberYouThemeFor(palette);
}

void main() {
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT']!;
    await _font('Plus Jakarta Sans', [
      for (final weight in [400, 500, 600, 700, 800])
        'assets/fonts/PlusJakartaSans-$weight.ttf',
    ]);
    await _font('Instrument Serif', [
      'assets/fonts/InstrumentSerif-Regular.ttf',
    ]);
    await _font('MaterialIcons', [
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
  });

  final out = Platform.environment['SHOTS'] ?? 'spacing';

  testWidgets('main screens', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    tester.view.padding = const FakeViewPadding(top: 63, bottom: 63);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addDummyData();
    });
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        home: HomePage(database: database),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> shoot(String name) async {
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../build/$out/$name.png'),
      );
    }

    await shoot('1-home');
    for (final (index, tab) in ['Occasions', 'People', 'More'].indexed) {
      final target = find.text(tab).last;
      if (target.evaluate().isEmpty) continue;
      await tester.tap(target);
      await shoot('${index + 2}-${tab.toLowerCase()}');
    }
  });
}
