import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'festive_art.dart';
import 'painted_drawings.dart';
import 'palette.dart';

/// An everyday painted icon on its rounded tile, such as the basket for
/// Shopping. These stay painted when Festive cards is off.
class PaintedTile extends StatelessWidget {
  const PaintedTile(this.name, {super.key, this.size = 40, this.colour});

  /// A key from [paintedIcons].
  final String name;
  final double size;

  /// Tints the tile instead of its usual colour.
  final Color? colour;

  static bool has(String name) => paintedIcons.containsKey(name);

  /// The name of the tile colour the icon was drawn for, such as 'sky'.
  static String? colourOf(String name) => paintedIcons[name]?.colour;

  @override
  Widget build(BuildContext context) {
    final icon = paintedIcons[name]!;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: switch (colour) {
            final colour? => tileWash(colour),
            _ when !palette.dark => icon.tile,
            _ when palette.black => Color.lerp(
              icon.darkTile,
              const Color(0xff000000),
              .3,
            ),
            _ => icon.darkTile,
          },
          borderRadius: BorderRadius.circular(size * .3),
        ),
        child: RepaintBoundary(
          child: CustomPaint(painter: _still(icon.drawing)),
        ),
      ),
    );
  }
}

/// [colour] mixed into a card, enough to see and still calm behind an icon.
Color tileWash(Color colour) =>
    Color.lerp(porcelain, colour, palette.dark ? .3 : .34)!;

FestivePainter _still(FestiveDrawing drawing) => FestivePainter(
  drawing.on(dark: palette.dark),
  play: const AlwaysStoppedAnimation(0),
  unitsWide: drawing.size.width,
);

/// The painted padlock on its own, beside a note about who can't see
/// something.
class PaintedPadlock extends StatelessWidget {
  const PaintedPadlock({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _still(padlockDrawing),
    ),
  );
}
