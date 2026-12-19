// dynamic_color 2.1 still hands back the deprecated CorePalette for the
// wallpaper colours. Move to CorePalettes when it offers them.
// ignore_for_file: deprecated_member_use

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

import '../data/shopping_database.dart';
import 'app_look.dart';

/// Light paper, dark ink or pure black for OLED screens.
enum ThemeShade {
  light('Light', 'Paper'),
  dark('Dark', 'Ink'),
  black('Black', 'OLED');

  const ThemeShade(this.label, this.subtitle);
  final String label;
  final String subtitle;
}

/// How the app is lit and coloured, chosen in Settings → Theme.
typedef ThemeChoice = ({ThemeShade shade, bool followPhone, bool wallpaper});

const defaultThemeChoice = (
  shade: ThemeShade.light,
  followPhone: false,
  wallpaper: false,
);

const themeShadeKey = 'themeShade';
const themeFollowPhoneKey = 'themeFollowPhone';
const themeWallpaperKey = 'themeWallpaper';

/// The theme choice in use now. The app rebuilds when it changes.
final appTheme = ValueNotifier<ThemeChoice>(defaultThemeChoice);

Future<ThemeChoice> loadThemeChoice(ShoppingDatabase database) async => (
  shade:
      ThemeShade.values.asNameMap()[await database.readSetting(
        themeShadeKey,
      )] ??
      defaultThemeChoice.shade,
  followPhone: await database.readSetting(themeFollowPhoneKey) == 'yes',
  wallpaper: await database.readSetting(themeWallpaperKey) == 'yes',
);

Future<void> saveThemeChoice(
  ShoppingDatabase database,
  ThemeChoice choice,
) async {
  await database.writeSetting(themeShadeKey, choice.shade.name);
  await database.writeSetting(
    themeFollowPhoneKey,
    choice.followPhone ? 'yes' : 'no',
  );
  await database.writeSetting(
    themeWallpaperKey,
    choice.wallpaper ? 'yes' : 'no',
  );
  appTheme.value = choice;
}

/// The phone's Material You colours, when it has them (Android 12 and
/// later). Null everywhere else, so the picked accent is used instead.
final wallpaperColours = ValueNotifier<CorePalette?>(null);

Future<void> loadWallpaperColours() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    wallpaperColours.value = await DynamicColorPlugin.getCorePalette();
  } catch (_) {
    wallpaperColours.value = null;
  }
}

/// Every colour the app paints with, for one shade and accent.
@immutable
class Palette {
  const Palette({
    required this.dark,
    required this.black,
    required this.ink,
    required this.muted,
    required this.paper,
    required this.card,
    required this.rule,
    required this.track,
    required this.outline,
    required this.switchOff,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.highlight,
  });

  final bool dark;
  final bool black;
  final Color ink;
  final Color muted;
  final Color paper;
  final Color card;
  final Color rule;
  final Color track;
  final Color outline;
  final Color switchOff;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color highlight;

  @override
  bool operator ==(Object other) =>
      other is Palette &&
      other.dark == dark &&
      other.black == black &&
      other.ink == ink &&
      other.paper == paper &&
      other.card == card &&
      other.accent == accent &&
      other.accentSoft == accentSoft &&
      other.highlight == highlight &&
      other.muted == muted &&
      other.rule == rule;

  @override
  int get hashCode =>
      Object.hash(dark, black, ink, paper, card, accent, accentSoft, highlight);
}

typedef _Accent = ({Color accent, Color on, Color soft, Color highlight});

_Accent _darkAccent(AccentColour choice) => switch (choice) {
  AccentColour.ink => (
    accent: const Color(0xff9db0ff),
    on: const Color(0xff0e1638),
    soft: const Color(0xff252d52),
    highlight: const Color(0xff2b3566),
  ),
  AccentColour.highlighter => (
    accent: const Color(0xfff2c230),
    on: const Color(0xff1e2433),
    soft: const Color(0xff3a3218),
    highlight: const Color(0xff5b4d1e),
  ),
  AccentColour.washi => (
    accent: const Color(0xff6fd3c0),
    on: const Color(0xff0b2620),
    soft: const Color(0xff173731),
    highlight: const Color(0xff1e4038),
  ),
  AccentColour.blush => (
    accent: const Color(0xffff8db6),
    on: const Color(0xff3e0a20),
    soft: const Color(0xff3e1f2d),
    highlight: const Color(0xff5a2a40),
  ),
  AccentColour.coral => (
    accent: const Color(0xffff9e87),
    on: const Color(0xff3e1408),
    soft: const Color(0xff3e2621),
    highlight: const Color(0xff5a3328),
  ),
  AccentColour.lavender => (
    accent: const Color(0xffb9b0ff),
    on: const Color(0xff1f1850),
    soft: const Color(0xff2a2752),
    highlight: const Color(0xff3a3570),
  ),
};

Color _tone(TonalPalette palette, int tone) => Color(palette.get(tone));

/// Builds the palette for a shade, an accent and, when chosen and
/// available, the phone's wallpaper colours.
Palette buildPalette({
  required bool dark,
  bool black = false,
  AccentColour accent = AccentColour.ink,
  CorePalette? wallpaper,
}) {
  if (wallpaper case final you?) {
    if (!dark) {
      return Palette(
        dark: false,
        black: false,
        ink: _tone(you.neutral, 10),
        muted: _tone(you.neutralVariant, 40),
        paper: _tone(you.neutral, 98),
        card: const Color(0xffffffff),
        rule: _tone(you.neutralVariant, 90),
        track: _tone(you.neutralVariant, 93),
        outline: _tone(you.neutralVariant, 60),
        switchOff: _tone(you.neutralVariant, 82),
        accent: _tone(you.primary, 40),
        onAccent: const Color(0xffffffff),
        accentSoft: _tone(you.primary, 92),
        highlight: _tone(you.primary, 85),
      );
    }
    return Palette(
      dark: true,
      black: black,
      ink: _tone(you.neutral, 92),
      muted: _tone(you.neutralVariant, 70),
      paper: black ? const Color(0xff000000) : _tone(you.neutral, 6),
      card: _tone(you.neutral, black ? 6 : 12),
      rule: _tone(you.neutralVariant, black ? 16 : 24),
      track: _tone(you.neutralVariant, black ? 14 : 20),
      outline: _tone(you.neutralVariant, 45),
      switchOff: _tone(you.neutralVariant, 28),
      accent: _tone(you.primary, 80),
      onAccent: _tone(you.primary, 20),
      accentSoft: _tone(you.primary, 25),
      highlight: _tone(you.primary, 30),
    );
  }
  if (!dark) {
    return Palette(
      dark: false,
      black: false,
      ink: const Color(0xff1e2433),
      muted: const Color(0xff596074),
      paper: const Color(0xfff7f5f0),
      card: const Color(0xffffffff),
      rule: const Color(0xffe7e3da),
      track: const Color(0xffefece4),
      outline: const Color(0xffa3a8b5),
      switchOff: const Color(0xffd6d2c8),
      accent: accent.colour,
      onAccent: const Color(0xffffffff),
      accentSoft: accent.soft,
      highlight: accent.highlight,
    );
  }
  final a = _darkAccent(accent);
  return Palette(
    dark: true,
    black: black,
    ink: const Color(0xffeceef3),
    muted: const Color(0xff9aa1b2),
    paper: black ? const Color(0xff000000) : const Color(0xff14171f),
    card: black ? const Color(0xff101114) : const Color(0xff1e222d),
    rule: black ? const Color(0xff22252c) : const Color(0xff2c3140),
    track: black ? const Color(0xff1a1c21) : const Color(0xff2a2f3b),
    outline: const Color(0xff5d6475),
    switchOff: const Color(0xff3a3f4d),
    accent: a.accent,
    onAccent: a.on,
    accentSoft: a.soft,
    highlight: a.highlight,
  );
}

/// The palette in use now. Set by the app before it builds; widgets read
/// it through the colour names in design.dart.
Palette palette = buildPalette(dark: false);

/// Whether the app should be dark right now.
bool themeIsDark(ThemeChoice choice, Brightness phone) => choice.followPhone
    ? phone == Brightness.dark
    : choice.shade != ThemeShade.light;

/// The palette for a theme choice, an accent and the phone's state.
Palette paletteFor(
  ThemeChoice choice,
  AccentColour accent,
  Brightness phone, {
  CorePalette? wallpaper,
}) {
  final dark = themeIsDark(choice, phone);
  return buildPalette(
    dark: dark,
    black: dark && choice.shade == ThemeShade.black,
    accent: accent,
    wallpaper: choice.wallpaper ? wallpaper : null,
  );
}

/// A coloured ink that stays readable on the dark shades: a light tint of
/// the same hue. Unchanged on paper.
Color inkFor(Color colour) {
  if (!palette.dark) return colour;
  final hsl = HSLColor.fromColor(colour);
  return hsl
      .withLightness(0.76)
      .withSaturation((hsl.saturation * 1.1).clamp(0, 0.85))
      .toColor();
}

/// A pale wash behind an icon or chip, turned into a deep wash of the same
/// hue on the dark shades. Unchanged on paper.
Color washFor(Color colour) {
  if (!palette.dark) return colour;
  final hsl = HSLColor.fromColor(colour);
  return hsl
      .withLightness(palette.black ? 0.13 : 0.18)
      .withSaturation((hsl.saturation * 0.45).clamp(0, 0.5))
      .toColor();
}
