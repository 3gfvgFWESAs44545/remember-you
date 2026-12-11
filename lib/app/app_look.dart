import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/shopping_database.dart';

/// The heart-and-tick app icon comes in eight colours.
enum AppIconColour {
  highlighter(
    'Highlighter',
    Color(0xfffbe38a),
    Color(0xff1e2433),
    Color(0xfffbe38a),
  ),
  ink('Ink blue', Color(0xff2f4bb8), Color(0xffffffff), Color(0xff2f4bb8)),
  night('Midnight', Color(0xff1e2433), Color(0xfffbe38a), Color(0xff1e2433)),
  blush('Blush', Color(0xfffadde8), Color(0xffc23e6c), Color(0xffffffff)),
  coral('Coral', Color(0xffc4553c), Color(0xfffff4ec), Color(0xffc4553c)),
  washi('Washi green', Color(0xff21786a), Color(0xffffffff), Color(0xff21786a)),
  paper('Paper', Color(0xfff7f5f0), Color(0xff1e2433), Color(0xfff7f5f0)),
  lavender('Lavender', Color(0xffe3e0f7), Color(0xff4b3f9e), Color(0xffffffff));

  const AppIconColour(this.label, this.background, this.heart, this.tick);
  final String label;
  final Color background;
  final Color heart;
  final Color tick;

  /// The accent the app uses when "Match the app icon" is on.
  AccentColour get matchingAccent => switch (this) {
    highlighter || night || paper => AccentColour.highlighter,
    ink => AccentColour.ink,
    washi => AccentColour.washi,
    blush => AccentColour.blush,
    coral => AccentColour.coral,
    lavender => AccentColour.lavender,
  };
}

/// The colour used for buttons, switches and highlights.
enum AccentColour {
  ink('Ink blue', Color(0xff2f4bb8), Color(0xffe3e8fa), Color(0xffcfd9ff)),
  highlighter(
    'Highlighter',
    Color(0xff1e2433),
    Color(0xfffdf1c4),
    Color(0xfffbe38a),
  ),
  washi('Washi green', Color(0xff21786a), Color(0xffd8efe9), Color(0xffb9e3d8)),
  // Only reachable through "Match the app icon".
  blush('Blush', Color(0xffc23e6c), Color(0xfffadde8), Color(0xfff6c4d6)),
  coral('Coral', Color(0xffc4553c), Color(0xfffbe4dc), Color(0xfff6cbbd)),
  lavender('Lavender', Color(0xff4b3f9e), Color(0xffe3e0f7), Color(0xffcfc9f2));

  const AccentColour(this.label, this.colour, this.soft, this.highlight);
  final String label;
  final Color colour;
  final Color soft;
  final Color highlight;

  /// The three accents someone can pick by hand.
  static const choices = [ink, highlighter, washi];
}

typedef AppLook = ({AppIconColour icon, AccentColour accent, bool matchIcon});

const defaultAppLook = (
  icon: AppIconColour.highlighter,
  accent: AccentColour.ink,
  matchIcon: false,
);

extension AppLookAccent on AppLook {
  /// The accent in use once "Match the app icon" is taken into account.
  AccentColour get effectiveAccent => matchIcon ? icon.matchingAccent : accent;
}

const appIconKey = 'appIcon';
const accentColourKey = 'accentColour';
const accentMatchesIconKey = 'accentMatchesIcon';

/// The look in use now. The app rebuilds its theme when it changes.
final appLook = ValueNotifier<AppLook>(defaultAppLook);

Future<AppLook> loadAppLook(ShoppingDatabase database) async {
  final icon = await database.readSetting(appIconKey);
  final accent = await database.readSetting(accentColourKey);
  return (
    icon: AppIconColour.values.asNameMap()[icon] ?? defaultAppLook.icon,
    accent: AccentColour.values.asNameMap()[accent] ?? defaultAppLook.accent,
    matchIcon: await database.readSetting(accentMatchesIconKey) == 'yes',
  );
}

Future<void> saveAppLook(ShoppingDatabase database, AppLook look) async {
  await database.writeSetting(appIconKey, look.icon.name);
  await database.writeSetting(accentColourKey, look.accent.name);
  await database.writeSetting(
    accentMatchesIconKey,
    look.matchIcon ? 'yes' : 'no',
  );
  appLook.value = look;
}

/// Switches the home screen icon. Only Android can do this.
class AppIconSwitcher {
  const AppIconSwitcher();

  static const _channel = MethodChannel('remember_you/app_icon');

  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> set(AppIconColour colour) async {
    if (!supported) return;
    await _channel.invokeMethod<void>('set', colour.name);
  }
}

/// The heart-and-tick icon drawn in Flutter, for the picker and previews.
class AppIconPreview extends StatelessWidget {
  const AppIconPreview({super.key, required this.colour, this.size = 64});

  final AppIconColour colour;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .23),
    child: CustomPaint(
      size: Size.square(size),
      painter: _HeartTickPainter(colour),
    ),
  );
}

class _HeartTickPainter extends CustomPainter {
  const _HeartTickPainter(this.colour);

  final AppIconColour colour;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.drawRect(Offset.zero & size, Paint()..color = colour.background);
    if (colour == AppIconColour.paper) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          Radius.circular(s * .23),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xffe7e3da),
      );
    }
    // Heart: two lobes meeting in a point.
    final heart = Path()
      ..moveTo(s * .5, s * .78)
      ..cubicTo(s * .2, s * .58, s * .18, s * .42, s * .22, s * .34)
      ..cubicTo(s * .28, s * .22, s * .44, s * .22, s * .5, s * .34)
      ..cubicTo(s * .56, s * .22, s * .72, s * .22, s * .78, s * .34)
      ..cubicTo(s * .82, s * .42, s * .8, s * .58, s * .5, s * .78)
      ..close();
    canvas.drawPath(heart, Paint()..color = colour.heart);
    final tick = Path()
      ..moveTo(s * .37, s * .47)
      ..lineTo(s * .47, s * .57)
      ..lineTo(s * .64, s * .39);
    canvas.drawPath(
      tick,
      Paint()
        ..color = colour.tick
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * .065
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_HeartTickPainter oldDelegate) =>
      oldDelegate.colour != colour;
}
