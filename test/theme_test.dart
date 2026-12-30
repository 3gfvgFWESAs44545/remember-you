// dynamic_color 2.1 still hands back the deprecated CorePalette for the
// wallpaper colours. Move to CorePalettes when it offers them.
// ignore_for_file: deprecated_member_use

import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:remember_you/app/sheet.dart';
import 'package:remember_you/app/app_look.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/palette.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/settings/theme_settings_page.dart';

void main() {
  tearDown(() {
    appTheme.value = defaultThemeChoice;
    appLook.value = defaultAppLook;
    wallpaperColours.value = null;
    palette = buildPalette(dark: false);
  });

  test('the theme follows the phone, and black only when dark', () {
    const follow = (
      shade: ThemeShade.black,
      followPhone: true,
      wallpaper: false,
    );
    final day = paletteFor(follow, AccentColour.ink, Brightness.light);
    final night = paletteFor(follow, AccentColour.ink, Brightness.dark);
    expect(day.dark, isFalse);
    expect(day.paper, const Color(0xfff7f5f0));
    expect(night.dark, isTrue);
    expect(night.paper, const Color(0xff000000));
    const dark = (shade: ThemeShade.dark, followPhone: false, wallpaper: false);
    final ink = paletteFor(dark, AccentColour.ink, Brightness.light);
    expect(ink.paper, const Color(0xff14171f));
    expect(ink.accent, const Color(0xff9db0ff));
  });

  test('wallpaper colours replace the accent, and fall back without them', () {
    const you = (shade: ThemeShade.light, followPhone: false, wallpaper: true);
    final fallback = paletteFor(you, AccentColour.washi, Brightness.light);
    expect(fallback.accent, AccentColour.washi.colour);
    final core = CorePalette.of(0xff3b6939);
    final wallpaper = paletteFor(
      you,
      AccentColour.washi,
      Brightness.light,
      wallpaper: core,
    );
    expect(wallpaper.accent, Color(core.primary.get(40)));
  });

  test('birthdays stay pink and occasions coral in every theme', () {
    palette = buildPalette(dark: false, wallpaper: CorePalette.of(0xff3b6939));
    expect(AreaColour.birthdays.foreground, const Color(0xffc23e6c));
    expect(AreaColour.occasions.foreground, const Color(0xffc4553c));
    palette = buildPalette(dark: true);
    expect(AreaColour.birthdays.foreground, const Color(0xffff8db6));
    expect(ink, const Color(0xffeceef3));
  });

  testWidgets('Theme settings saves the shade, phone and wallpaper choice', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: rememberYouTheme(),
        home: ThemeSettingsPage(database: database),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('theme-black')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('theme-follow-phone')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('theme-wallpaper')));
    await tester.pumpAndSettle();
    expect(find.textContaining('need Android 12'), findsOneWidget);
    final saved = await tester.runAsync(() => loadThemeChoice(database));
    expect(saved!.shade, ThemeShade.black);
    expect(saved.followPhone, isTrue);
    expect(saved.wallpaper, isTrue);
    expect(
      themeSummary(saved, appLook.value),
      'Follows the phone · Wallpaper colours',
    );

    await tester.tap(find.text('Washi green'));
    await tester.pumpAndSettle();
    expect(appTheme.value.wallpaper, isFalse);
    expect(appLook.value.accent, AccentColour.washi);
  });

  test('a pull-up menu is lighter than the page behind on dark shades', () {
    addTearDown(() => palette = buildPalette(dark: false));
    for (final black in [false, true]) {
      palette = buildPalette(dark: true, black: black);
      final page = palette.paper.computeLuminance();
      final sheet = sheetColour.computeLuminance();
      expect(sheet, greaterThan(page));
      expect(sheetCard.computeLuminance(), greaterThan(sheet));
    }
  });
}
