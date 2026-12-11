import 'package:flutter/material.dart';

import 'app_look.dart';

// Notebook palette: warm paper ground, ink text, one accent and a colour per area.
const ink = Color(0xff1e2433);
const muted = Color(0xff596074);
const paper = Color(0xfff7f5f0);
const porcelain = Color(0xffffffff);
const rule = Color(0xffe7e3da);
const track = Color(0xffefece4);
const warmWhite = Color(0xffffffff);
const accent = Color(0xff2f4bb8);
const accentSoft = Color(0xffe3e8fa);
const highlight = Color(0xffcfd9ff);
const sage = accent;
const softSage = accentSoft;
const pine = Color(0xff21786a);
const coral = Color(0xffc4553c);
const plum = accent;

/// Each area of the notebook has its own ink and wash.
enum AreaColour {
  occasions(Color(0xffc4553c), Color(0xfffbe4dc)),
  birthdays(Color(0xffc23e6c), Color(0xfffadde8)),
  lists(Color(0xff21786a), Color(0xffd8efe9)),
  admin(Color(0xff8a6512), Color(0xfff6eacb)),
  ink(Color(0xff2f4bb8), Color(0xffe3e8fa));

  const AreaColour(this.foreground, this.background);
  final Color foreground;
  final Color background;
}

const appFont = 'Plus Jakarta Sans';
const christmasArt = 'assets/art/christmas.png';
const cardRadius = BorderRadius.all(Radius.circular(22));

const editorial = TextStyle(fontFamily: 'Instrument Serif', height: 1);
const pageHeading = TextStyle(
  fontSize: 30,
  fontWeight: FontWeight.w800,
  letterSpacing: -0.8,
  height: 1.1,
);
const blushWash = LinearGradient(colors: [paper, paper]);

const _fieldRadius = BorderRadius.all(Radius.circular(12));
const _fieldBorder = OutlineInputBorder(
  borderRadius: _fieldRadius,
  borderSide: BorderSide(color: rule),
);

class HouseholdIllustration extends StatelessWidget {
  const HouseholdIllustration({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => Center(
    child: Image.asset(
      'assets/art/household-cottage.png',
      height: height,
      width: height * 2,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    ),
  );
}

class LandscapeBackdrop extends StatelessWidget {
  const LandscapeBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: blushWash),
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xbbffffff)],
                    stops: [0.03, 0.7],
                  ).createShader(bounds),
                  child: Image.asset(
                    'assets/art/pastel-landscape.png',
                    width: double.infinity,
                    height: 164,
                    fit: BoxFit.cover,
                    alignment: Alignment.bottomCenter,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

ThemeData rememberYouTheme([AccentColour choice = AccentColour.ink]) {
  final accent = choice.colour;
  final accentSoft = choice.soft;
  final colors = ColorScheme.fromSeed(
    seedColor: accent,
    primary: accent,
    onPrimary: warmWhite,
    primaryContainer: accentSoft,
    onPrimaryContainer: ink,
    secondaryContainer: accentSoft,
    onSecondaryContainer: ink,
    surface: porcelain,
    onSurface: ink,
    onSurfaceVariant: muted,
    outline: const Color(0xffa3a8b5),
    outlineVariant: rule,
    tertiaryContainer: choice.highlight,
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
    fontFamily: appFont,
    colorScheme: colors,
    scaffoldBackgroundColor: paper,
    dividerColor: rule,
    dividerTheme: const DividerThemeData(color: rule, space: 1, thickness: 1),
    appBarTheme: const AppBarTheme(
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
    cardTheme: const CardThemeData(
      color: porcelain,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: rule),
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    ),
    listTileTheme: const ListTileThemeData(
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
        side: const BorderSide(color: rule, width: 1.5),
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
        (states) => states.contains(WidgetState.selected)
            ? accent
            : const Color(0xffd6d2c8),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      side: const BorderSide(color: Color(0xffa3a8b5), width: 2),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: ink,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: porcelain,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(22)),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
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
      hintStyle: const TextStyle(color: muted),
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
            if (subtitle.isNotEmpty)
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
            const SizedBox(height: 2),
            Highlighted(title),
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
      side: const BorderSide(color: rule),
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
      style: const TextStyle(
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

enum SectionArtwork {
  occasions('occasions', Color(0xfff1edf4)),
  shopping('shopping', Color(0xffedf2e7)),
  lifeAdmin('life-admin', Color(0xfff5efe2)),
  people('people', Color(0xffedf1e9)),
  gifts('gifts', Color(0xfff2edf4)),
  recommendations('recommendations', Color(0xffecf1ec)),
  household('household', Color(0xffedf1e9));

  const SectionArtwork(this.assetName, this.background);

  final String assetName;
  final Color background;
}

class SectionBanner extends StatelessWidget {
  const SectionBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.art,
    this.actions = const [],
  });

  final String title;
  final String subtitle;
  final SectionArtwork art;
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
    this.background = plum,
    this.foreground = warmWhite,
    this.footer,
    this.artColor,
    this.artwork,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color? artColor;
  final Widget? footer;
  final String? artwork;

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
            if (artwork != null)
              Positioned.fill(
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xf0301739), Color(0x50431e36)],
                    ),
                  ),
                  child: Image.asset(
                    artwork!,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, .56),
                    excludeFromSemantics: true,
                  ),
                ),
              )
            else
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
              padding: EdgeInsets.all(wide ? 30 : 22),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: pageHeading.copyWith(
                            color: foreground,
                            fontSize: wide ? 36 : 30,
                          ),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 8),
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
                          const SizedBox(height: 16),
                          footer!,
                        ],
                      ],
                    ),
                  ),
                  if (wide && artwork == null) ...[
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
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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
