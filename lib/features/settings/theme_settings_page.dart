import 'package:material_ui/material_ui.dart';

import '../../app/app_look.dart';
import '../../app/design.dart';
import '../../app/palette.dart';
import '../../data/shopping_database.dart';
import '../../log_error.dart';

/// Settings → Look → Theme: light, dark or black, following the phone, and
/// the accent colour, including the phone's wallpaper colours.
class ThemeSettingsPage extends StatefulWidget {
  const ThemeSettingsPage({super.key, required this.database});

  /// The device's own settings, shared by every workspace on it.
  final ShoppingDatabase database;

  @override
  State<ThemeSettingsPage> createState() => _ThemeSettingsPageState();
}

/// A short name for the theme in use, such as "Dark · Ink blue".
String themeSummary(ThemeChoice theme, AppLook look) {
  final shade = theme.followPhone ? 'Follows the phone' : theme.shade.label;
  final colour = theme.wallpaper
      ? 'Wallpaper colours'
      : look.matchIcon
      ? 'Matches the icon'
      : look.accent.label;
  return '$shade · $colour';
}

class _ThemeSettingsPageState extends State<ThemeSettingsPage> {
  bool _saving = false;

  Future<void> _run(Future<void> Function() change) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await change();
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not change the theme.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _theme(ThemeChoice choice) =>
      _run(() => saveThemeChoice(widget.database, choice));

  void _accent(AccentColour colour) => _run(() async {
    final theme = appTheme.value;
    if (theme.wallpaper) {
      await saveThemeChoice(widget.database, (
        shade: theme.shade,
        followPhone: theme.followPhone,
        wallpaper: false,
      ));
    }
    final look = appLook.value;
    await saveAppLook(widget.database, (
      icon: look.icon,
      accent: colour,
      matchIcon: false,
    ));
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([appTheme, appLook, wallpaperColours]),
    builder: (context, _) {
      final theme = appTheme.value;
      final look = appLook.value;
      final hasWallpaper = wallpaperColours.value != null;
      return SettingsScaffold(
        title: 'Theme',
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                for (final shade in ThemeShade.values) ...[
                  if (shade != ThemeShade.light) const SizedBox(width: 10),
                  Expanded(
                    child: _ShadeChoice(
                      shade: shade,
                      selected: shade == theme.shade,
                      onTap: _saving
                          ? null
                          : () => _theme((
                              shade: shade,
                              followPhone:
                                  shade != ThemeShade.light &&
                                  theme.followPhone,
                              wallpaper: theme.wallpaper,
                            )),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          SettingsGroup(
            children: [
              SwitchListTile(
                key: const ValueKey('theme-follow-phone'),
                title: const Text('Follow the phone'),
                subtitle: Text(
                  theme.shade == ThemeShade.black
                      ? 'Light when your phone is light, black when it’s dark'
                      : 'Light when your phone is light, dark when it’s dark',
                ),
                value: theme.followPhone,
                onChanged: _saving
                    ? null
                    : (on) => _theme((
                        shade: on && theme.shade == ThemeShade.light
                            ? ThemeShade.dark
                            : theme.shade,
                        followPhone: on,
                        wallpaper: theme.wallpaper,
                      )),
              ),
            ],
          ),
          const SettingsLabel('Colours'),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final colour in AccentColour.choices)
                Expanded(
                  child: _ColourChoice(
                    label: colour.label,
                    swatch: [colour.colour, colour.soft],
                    selected:
                        !theme.wallpaper &&
                        !look.matchIcon &&
                        look.accent == colour,
                    onTap: _saving ? null : () => _accent(colour),
                  ),
                ),
              Expanded(
                child: _ColourChoice(
                  key: const ValueKey('theme-wallpaper'),
                  label: 'From your wallpaper',
                  swatch: _wallpaperSwatch(),
                  selected: theme.wallpaper,
                  onTap: _saving
                      ? null
                      : () => _theme((
                          shade: theme.shade,
                          followPhone: theme.followPhone,
                          wallpaper: true,
                        )),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
            child: Text(
              theme.wallpaper && !hasWallpaper
                  ? 'Wallpaper colours need Android 12 or later, so '
                        '${look.effectiveAccent.label.toLowerCase()} is used '
                        'for now. Birthdays stay pink and occasions stay coral.'
                  : 'From your wallpaper uses your phone’s Material You '
                        'colours. Birthdays stay pink and occasions stay coral '
                        'so you can still tell them apart.',
              style: TextStyle(color: muted, fontSize: 12.5, height: 1.45),
            ),
          ),
          const SizedBox(height: 10),
          SettingsGroup(
            children: [
              SwitchListTile(
                title: const Text('Match the app icon'),
                subtitle: const Text(
                  'Use your icon’s colour for buttons and highlights',
                ),
                value: look.matchIcon && !theme.wallpaper,
                onChanged: _saving
                    ? null
                    : (on) => _run(() async {
                        if (on && theme.wallpaper) {
                          await saveThemeChoice(widget.database, (
                            shade: theme.shade,
                            followPhone: theme.followPhone,
                            wallpaper: false,
                          ));
                        }
                        await saveAppLook(widget.database, (
                          icon: look.icon,
                          accent: look.accent,
                          matchIcon: on,
                        ));
                      }),
              ),
            ],
          ),
        ],
      );
    },
  );

  List<Color> _wallpaperSwatch() {
    if (wallpaperColours.value case final you?) {
      return [
        Color(you.primary.get(40)),
        Color(you.primary.get(90)),
        Color(you.secondary.get(60)),
        Color(you.neutralVariant.get(92)),
      ];
    }
    return const [
      Color(0xff3b6939),
      Color(0xffd2ebcb),
      Color(0xff7a9a73),
      Color(0xffe5ebdd),
    ];
  }
}

/// A small picture of a page in one shade.
class _ShadeChoice extends StatelessWidget {
  const _ShadeChoice({
    required this.shade,
    required this.selected,
    required this.onTap,
  });

  final ThemeShade shade;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = buildPalette(
      dark: shade != ThemeShade.light,
      black: shade == ThemeShade.black,
    );
    Widget bar(double height, {double? width, Color? colour}) => Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: colour ?? p.card,
        borderRadius: BorderRadius.circular(height > 10 ? 8 : 4),
        border: colour == null ? Border.all(color: p.rule) : null,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: '${shade.label} theme',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('theme-${shade.name}'),
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Column(
          children: [
            Container(
              height: 118,
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
              decoration: BoxDecoration(
                color: p.paper,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: p.rule),
                boxShadow: selected
                    ? [
                        BoxShadow(color: paper, spreadRadius: 2),
                        BoxShadow(color: accent, spreadRadius: 4.5),
                      ]
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FractionallySizedBox(
                    widthFactor: .6,
                    child: bar(8, colour: p.ink),
                  ),
                  const SizedBox(height: 6),
                  bar(30),
                  const SizedBox(height: 6),
                  bar(30),
                  const Spacer(),
                  Center(
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: p.accent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 7),
            Text(
              shade.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            Text(
              shade.subtitle,
              style: TextStyle(fontSize: 11.5, color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// A round swatch with its name under it.
class _ColourChoice extends StatelessWidget {
  const _ColourChoice({
    super.key,
    required this.label,
    required this.swatch,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final List<Color> swatch;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            const SizedBox(height: 4),
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: selected
                    ? [
                        BoxShadow(color: paper, spreadRadius: 3),
                        BoxShadow(color: ink, spreadRadius: 5.5),
                      ]
                    : null,
              ),
              child: CustomPaint(painter: _SwatchPainter(swatch)),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.25,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                color: ink,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Two colours split on the diagonal, or four in quarters.
class _SwatchPainter extends CustomPainter {
  const _SwatchPainter(this.colours);

  final List<Color> colours;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    if (colours.length == 2) {
      canvas.drawRect(rect, Paint()..color = colours[1]);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(size.width, 0)
          ..lineTo(0, size.height)
          ..close(),
        Paint()..color = colours[0],
      );
    } else {
      for (var i = 0; i < colours.length; i++) {
        canvas.drawArc(
          rect,
          -1.5708 + i * 1.5708,
          1.5708,
          true,
          Paint()..color = colours[i],
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SwatchPainter oldDelegate) =>
      oldDelegate.colours != colours;
}
