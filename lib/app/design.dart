import 'package:flutter/material.dart';

const pine = Color(0xff203e33);
const ink = Color(0xff21192e);
const paper = Color(0xfff7f7f1);
const porcelain = Color(0xfffffefa);
const rule = Color(0xffdce2da);
const warmWhite = Color(0xfffff7f5);
const coral = Color(0xffb62850);
const plum = Color(0xff46335f);
const sage = Color(0xff365e4e);
const softSage = Color(0xffe5eee7);
const christmasArt = 'assets/art/christmas.png';

const editorial = TextStyle(fontFamily: 'Instrument Serif', height: 1);
const blushWash = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xfffcfaf4), Color(0xfff4f6ef), Color(0xffeaf1eb)],
);

const _fieldRadius = BorderRadius.all(Radius.circular(12));
const _fieldBorder = OutlineInputBorder(
  borderRadius: _fieldRadius,
  borderSide: BorderSide(color: Color(0xffcbd5cc)),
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

ThemeData rememberYouTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: sage,
    primary: sage,
    onPrimary: warmWhite,
    surface: porcelain,
    onSurface: ink,
    outlineVariant: rule,
  );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: paper,
    dividerColor: rule,
    appBarTheme: const AppBarTheme(
      backgroundColor: paper,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: ink,
        fontSize: 19,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: const CardThemeData(
      color: porcelain,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: rule),
        borderRadius: BorderRadius.all(Radius.circular(22)),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: sage,
      foregroundColor: warmWhite,
      elevation: 2,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Color(0xfffcfdf9),
      contentPadding: EdgeInsets.symmetric(horizontal: 15, vertical: 15),
      border: _fieldBorder,
      enabledBorder: _fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: _fieldRadius,
        borderSide: BorderSide(color: sage, width: 1.6),
      ),
      floatingLabelStyle: TextStyle(color: sage, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: Color(0xff626c66)),
    ),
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
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(26),
        ),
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
                          style: editorial.copyWith(
                            color: foreground,
                            fontSize: wide ? 58 : 44,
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
