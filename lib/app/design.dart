import 'package:material_ui/material_ui.dart';

import 'app_look.dart';
import 'palette.dart';
import 'ry_icons.dart';

// Notebook palette: warm paper ground, ink text, one accent and a colour per
// area. These read the palette in use, so they follow Settings → Theme.
Color get ink => palette.ink;
Color get muted => palette.muted;
Color get paper => palette.paper;
Color get porcelain => palette.card;
Color get rule => palette.rule;
Color get track => palette.track;

/// Text and icons on the accent colour.
Color get warmWhite => palette.onAccent;
Color get accent => palette.accent;
Color get accentSoft => palette.accentSoft;
Color get highlight => palette.highlight;
Color get pine =>
    palette.dark ? const Color(0xff6fd3c0) : const Color(0xff21786a);
Color get coral =>
    palette.dark ? const Color(0xffff9e87) : const Color(0xffc4553c);

/// Each area of the notebook has its own ink and wash. Birthdays stay pink
/// and occasions stay coral whatever the accent, so they can be told apart.
enum AreaColour {
  occasions(
    Color(0xffc4553c),
    Color(0xfffbe4dc),
    Color(0xffff9e87),
    Color(0xff3e2621),
  ),
  birthdays(
    Color(0xffc23e6c),
    Color(0xfffadde8),
    Color(0xffff8db6),
    Color(0xff3e1f2d),
  ),
  lists(
    Color(0xff21786a),
    Color(0xffd8efe9),
    Color(0xff6fd3c0),
    Color(0xff173731),
  ),
  admin(
    Color(0xff8a6512),
    Color(0xfff6eacb),
    Color(0xffe8c46a),
    Color(0xff3a3019),
  ),
  ink(
    Color(0xff2f4bb8),
    Color(0xffe3e8fa),
    Color(0xff9db0ff),
    Color(0xff252d52),
  );

  const AreaColour(
    this._foreground,
    this._background,
    this._darkForeground,
    this._darkBackground,
  );
  final Color _foreground;
  final Color _background;
  final Color _darkForeground;
  final Color _darkBackground;

  Color get foreground => palette.dark ? _darkForeground : _foreground;
  Color get background {
    if (!palette.dark) return _background;
    if (!palette.black) return _darkBackground;
    return Color.lerp(_darkBackground, const Color(0xff000000), .3)!;
  }

  /// A card filled with the area's colour, for the day itself. On paper it's
  /// a touch deeper than the ink, so white text is easy to read on it.
  Color get fill => palette.dark
      ? _darkForeground
      : Color.lerp(_foreground, const Color(0xff000000), .04)!;

  /// Text and icons on [fill].
  Color get onFill => palette.dark
      ? Color.lerp(_darkForeground, const Color(0xff000000), .82)!
      : const Color(0xffffffff);
}

const appFont = 'Plus Jakarta Sans';
const cardRadius = BorderRadius.all(Radius.circular(22));

const pageHeading = TextStyle(
  fontSize: 30,
  fontWeight: FontWeight.w800,
  letterSpacing: -0.8,
  height: 1.1,
);

const _fieldRadius = BorderRadius.all(Radius.circular(12));
OutlineInputBorder get _fieldBorder => OutlineInputBorder(
  borderRadius: _fieldRadius,
  borderSide: BorderSide(color: rule),
);

class HouseholdIllustration extends StatelessWidget {
  const HouseholdIllustration({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) =>
      Center(child: RyIconTile('section-household', size: height * .6));
}

/// The plain paper background used behind settings-style pages.
class LandscapeBackdrop extends StatelessWidget {
  const LandscapeBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(color: paper, child: child);
}

/// The theme for a light page in one accent. Also makes that palette the
/// one in use, so the colour names above match the theme.
ThemeData rememberYouTheme([AccentColour choice = AccentColour.ink]) {
  palette = buildPalette(dark: false, accent: choice);
  return rememberYouThemeFor(palette);
}

/// The theme for any palette: light, dark, black or wallpaper colours.
ThemeData rememberYouThemeFor(Palette p) {
  final accent = p.accent;
  final accentSoft = p.accentSoft;
  final colors = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: p.dark ? Brightness.dark : Brightness.light,
    primary: accent,
    onPrimary: p.onAccent,
    primaryContainer: accentSoft,
    onPrimaryContainer: p.ink,
    secondaryContainer: accentSoft,
    onSecondaryContainer: p.ink,
    surface: p.card,
    onSurface: p.ink,
    onSurfaceVariant: p.muted,
    outline: p.outline,
    outlineVariant: p.rule,
    tertiaryContainer: p.highlight,
    surfaceContainerLowest: p.paper,
    surfaceContainerLow: p.card,
    surfaceContainer: p.card,
    surfaceContainerHigh: p.card,
    surfaceContainerHighest: p.track,
    inverseSurface: p.ink,
    onInverseSurface: p.paper,
  );
  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(14)),
  );
  const buttonText = TextStyle(
    fontFamily: appFont,
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );
  return ThemeData(
    brightness: p.dark ? Brightness.dark : Brightness.light,
    fontFamily: appFont,
    colorScheme: colors,
    scaffoldBackgroundColor: paper,
    dividerColor: rule,
    dividerTheme: DividerThemeData(color: rule, space: 1, thickness: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: paper,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: appFont,
        color: ink,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: porcelain,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: rule),
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: TextStyle(
        fontFamily: appFont,
        color: ink,
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: appFont,
        color: muted,
        fontSize: 13,
      ),
      iconColor: muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        minimumSize: const Size(64, 46),
        shape: buttonShape,
        side: BorderSide(color: rule, width: 1.5),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        textStyle: buttonText,
      ),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      thumbColor: WidgetStateProperty.all(porcelain),
      trackColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? accent : p.switchOff,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      side: BorderSide(color: p.outline, width: 2),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: ink,
      contentTextStyle: TextStyle(fontFamily: appFont, color: paper),
      actionTextColor: p.dark ? p.onAccent : p.highlight,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: porcelain,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(22)),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: warmWhite,
      elevation: 2,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: porcelain,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
      border: _fieldBorder,
      enabledBorder: _fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: _fieldRadius,
        borderSide: BorderSide(color: accent, width: 1.6),
      ),
      floatingLabelStyle: TextStyle(color: accent, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: muted),
    ),
  );
}

/// A word underlined with a highlighter stroke, as in the notebook design.
class Highlighted extends StatelessWidget {
  const Highlighted(this.text, {super.key, this.style = pageHeading});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: CustomPaint(
      painter: _HighlightPainter(
        Theme.of(context).colorScheme.tertiaryContainer,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Text(text, style: style),
      ),
    ),
  );
}

class _HighlightPainter extends CustomPainter {
  const _HighlightPainter(this.colour);

  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTRB(0, size.height * .58, size.width, size.height * .92),
      Paint()..color = colour,
    );
  }

  @override
  bool shouldRepaint(_HighlightPainter oldDelegate) =>
      oldDelegate.colour != colour;
}

/// The heading at the top of an area: a small line above a highlighted title.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle = '',
    this.actions = const [],
  });

  final String title;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // One line on every screen, so titles sit at the same height
            // when switching tabs.
            // A blank subtitle keeps its line for the same reason.
            Text(
              subtitle.isEmpty ? ' ' : subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
            const SizedBox(height: 2),
            // Shrinks to fit, so a long title such as Recommendations never
            // breaks in the middle on a narrow phone.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Highlighted(title),
            ),
          ],
        ),
      ),
      for (final action in actions) ...[const SizedBox(width: 8), action],
    ],
  );
}

/// A round white button with a hairline border, used for gear and back.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: porcelain,
      foregroundColor: ink,
      fixedSize: const Size.square(44),
      side: BorderSide(color: rule),
    ),
    icon: Icon(icon, size: 20),
  );
}

/// A rounded square with the area's wash behind its icon.
class AreaTile extends StatelessWidget {
  const AreaTile({
    super.key,
    required this.icon,
    required this.colour,
    this.size = 40,
  });

  final IconData icon;
  final AreaColour colour;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: colour.background,
      borderRadius: BorderRadius.circular(size * .3),
    ),
    child: Icon(icon, size: size * .55, color: colour.foreground),
  );
}

/// The small capitalised label above a group of settings.
class SettingsLabel extends StatelessWidget {
  const SettingsLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        color: muted,
      ),
    ),
  );
}

/// A white card holding rows separated by hairlines.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0) const Divider(height: 1),
          children[index],
        ],
      ],
    ),
  );
}

/// The standard layout for a settings page in the notebook style.
class SettingsScaffold extends StatelessWidget {
  const SettingsScaffold({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
          children: children,
        ),
      ),
    ),
  );
}

class SectionBanner extends StatelessWidget {
  const SectionBanner({
    super.key,
    required this.title,
    required this.subtitle,
    this.actions = const [],
  });

  final String title;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: PageHeader(title: title, subtitle: subtitle, actions: actions),
  );
}

class FeatureBanner extends StatelessWidget {
  const FeatureBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    Color? background,
    Color? foreground,
    this.footer,
    this.artColor,
    this.leading,
  }) : _background = background,
       _foreground = foreground;

  final String title;
  final String subtitle;
  final IconData icon;
  final Color? _background;
  final Color? _foreground;
  Color get background => _background ?? accent;
  Color get foreground => _foreground ?? warmWhite;
  final Color? artColor;
  final Widget? footer;

  /// An icon tile shown before the title, in place of the decorative rings.
  final Widget? leading;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 480;
      final accent = artColor ?? foreground;
      return Card(
        margin: EdgeInsets.zero,
        color: background,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (leading == null)
              Positioned(
                right: wide ? -24 : -84,
                top: -55,
                child: ExcludeSemantics(
                  child: Container(
                    width: 230,
                    height: 230,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withValues(alpha: 0.07),
                      border: Border.all(color: accent.withValues(alpha: 0.18)),
                    ),
                    child: Center(
                      child: Container(
                        width: 150,
                        height: 150,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: accent.withValues(alpha: 0.18),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.all(
                leading != null ? (wide ? 22 : 16) : (wide ? 30 : 22),
              ),
              child: Row(
                crossAxisAlignment: leading == null
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  if (leading case final tile?) ...[
                    tile,
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: pageHeading.copyWith(
                            color: foreground,
                            fontSize: leading != null
                                ? (wide ? 30 : 26)
                                : (wide ? 36 : 30),
                          ),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          SizedBox(height: leading == null ? 8 : 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: foreground.withValues(alpha: 0.9),
                              fontSize: 15,
                              height: 1.5,
                            ),
                          ),
                        ],
                        if (footer != null) ...[
                          SizedBox(height: leading == null ? 16 : 10),
                          footer!,
                        ],
                      ],
                    ),
                  ),
                  if (wide && leading == null) ...[
                    const SizedBox(width: 25),
                    ExcludeSemantics(
                      child: Icon(icon, size: 66, color: accent),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class CoralButton extends StatelessWidget {
  const CoralButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        gradient: onPressed == null
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xffd94965), Color(0xffad224b)],
              ),
      ),
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(54),
          textStyle: const TextStyle(
            fontFamily: appFont,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: Text(label, textAlign: TextAlign.center)),
            const SizedBox(width: 9),
            const Icon(Icons.arrow_forward_rounded, size: 19),
          ],
        ),
      ),
    );
  }
}
