import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:path_drawing/path_drawing.dart';

import '../data/app_database.dart';
import 'design.dart';
import 'festive_drawings.dart';
import 'painted_drawings.dart';
import 'palette.dart';

const festiveCardsKey = 'festiveCards';

/// Whether the app dresses up for birthdays and occasions: Next up, plans,
/// painted icons and the pictures on empty screens.
final festiveCards = ValueNotifier<bool>(true);

/// On unless it's been turned off in Settings → Look.
Future<bool> loadFestiveCards(AppDatabase database) async =>
    await database.readSetting(festiveCardsKey) != 'no';

Future<void> saveFestiveCards(AppDatabase database, bool on) async {
  await database.writeSetting(festiveCardsKey, on ? 'yes' : 'no');
  festiveCards.value = on;
}

/// How a piece of a drawing moves while the card plays.
enum FestiveMove { twinkle, bob, sway, drop, fall, rise, flicker }

/// One filled or outlined path, already placed on its drawing.
class FestiveShape {
  const FestiveShape(
    this.path, {
    this.fill,
    this.stroke,
    this.width = 1,
    this.clip,
  });

  final String path;
  final int? fill;
  final int? stroke;
  final double width;

  /// A path the shape is kept inside, such as the stripes on an egg.
  final String? clip;
}

/// Shapes that move together.
class FestivePiece {
  const FestivePiece(
    this.shapes, {
    this.move,
    this.delay = 0,
    this.at,
    this.top = false,
  });

  final List<FestiveShape> shapes;
  final FestiveMove? move;

  /// 0 to 3. Keeps neighbours from moving in step.
  final int delay;

  /// The point a swaying or flickering piece moves around.
  final Offset? at;

  /// Stays along the card's top edge when the rest moves down.
  final bool top;
}

class FestiveDrawing {
  const FestiveDrawing({
    required this.dark,
    List<FestivePiece>? light,
    this.size = const Size.square(52),
  }) : light = light ?? dark;

  final List<FestivePiece> dark;

  /// Deeper colours for a white card.
  final List<FestivePiece> light;

  /// How big an icon or picture is drawn. Decorations are pinned to a card
  /// instead.
  final Size size;

  List<FestivePiece> on({required bool dark}) => dark ? this.dark : light;
}

/// An everyday icon, painted the same way as the festive ones.
class PaintedIcon {
  const PaintedIcon(this.drawing, this.colour, this.tile, this.darkTile);

  final FestiveDrawing drawing;

  /// The name of the tile's colour, such as "sky".
  final String colour;
  final Color tile;
  final Color darkTile;
}

/// The colours and drawings one occasion gives the Next up card.
class FestiveLook {
  const FestiveLook._(
    this._ink,
    this._darkInk,
    this._tint,
    this._darkTint, {
    required this.decoration,
    this.icon,
    this.garland = false,
    this.hangs = false,
    this.stripedBar = false,
    this.number,
  });

  final Color _ink;
  final Color _darkInk;
  final Color _tint;
  final Color _darkTint;

  /// A key in [festiveDecorations].
  final String decoration;

  /// A key in [festiveIcons]. Without one, the card keeps its line icon.
  final String? icon;

  /// The decoration hangs along the whole top edge.
  final bool garland;

  /// The decoration hangs from the top edge, so it can't move down to clear a
  /// long title.
  final bool hangs;

  /// Fills the progress bar with candy-cane stripes.
  final bool stripedBar;

  /// The age to show as gold balloons.
  final int? number;

  Color get ink => palette.dark ? _darkInk : _ink;
  Color get tint {
    if (!palette.dark) return _tint;
    if (!palette.black) return _darkTint;
    return Color.lerp(_darkTint, const Color(0xff000000), .3)!;
  }

  static const _looks = <String, FestiveLook>{
    'christmas': FestiveLook._(
      Color(0xff1f7a4d),
      Color(0xff7fdca8),
      Color(0xffdcf1e3),
      Color(0xff173b2c),
      decoration: 'christmas',
      icon: 'christmas',
      garland: true,
      stripedBar: true,
    ),
    'boxing-day': FestiveLook._(
      Color(0xff1f6a9c),
      Color(0xff8cc8f0),
      Color(0xffdcedf8),
      Color(0xff183448),
      decoration: 'boxing-day',
      hangs: true,
      icon: 'boxing-day',
    ),
    'new-year': FestiveLook._(
      Color(0xff8a6100),
      Color(0xffffd772),
      Color(0xffebe7fb),
      Color(0xff2f2a52),
      decoration: 'new-year',
      icon: 'new-year',
    ),
    'valentines': FestiveLook._(
      Color(0xffc2325c),
      Color(0xffff9bb3),
      Color(0xfffbdde5),
      Color(0xff4a1c2c),
      decoration: 'valentines',
      icon: 'valentines',
    ),
    'st-patricks': FestiveLook._(
      Color(0xff1f7a44),
      Color(0xff6fdca0),
      Color(0xffdcf2e2),
      Color(0xff17382a),
      decoration: 'st-patricks',
      icon: 'st-patricks',
    ),
    'mothers-day': FestiveLook._(
      Color(0xffb93a72),
      Color(0xffff9ec4),
      Color(0xfffbe1ec),
      Color(0xff3a2436),
      decoration: 'mothers-day',
      hangs: true,
      icon: 'mothers-day',
    ),
    'easter': FestiveLook._(
      Color(0xff6a4fc4),
      Color(0xffc8baff),
      Color(0xffebe6fd),
      Color(0xff2e2a4e),
      decoration: 'easter',
      icon: 'easter',
    ),
    'fathers-day': FestiveLook._(
      Color(0xff2f5bb8),
      Color(0xff9dbdff),
      Color(0xffdfe9fb),
      Color(0xff1c2c4c),
      decoration: 'fathers-day',
      hangs: true,
      icon: 'fathers-day',
    ),
    'halloween': FestiveLook._(
      Color(0xffb04a0c),
      Color(0xffffab6b),
      Color(0xffece4f8),
      Color(0xff33234d),
      decoration: 'halloween',
      hangs: true,
      icon: 'halloween',
    ),
    'bonfire-night': FestiveLook._(
      Color(0xffa8500a),
      Color(0xffffb35c),
      Color(0xfffdeadb),
      Color(0xff2b2433),
      decoration: 'bonfire-night',
      icon: 'bonfire-night',
    ),
    'thanksgiving': FestiveLook._(
      Color(0xff95570a),
      Color(0xfff5b65a),
      Color(0xfffbecd6),
      Color(0xff3d2a1a),
      decoration: 'thanksgiving',
      icon: 'thanksgiving',
    ),
    'anniversary': FestiveLook._(
      Color(0xff8a6100),
      Color(0xffffd772),
      Color(0xfff8efd5),
      Color(0xff3a3019),
      decoration: 'anniversary',
      icon: 'anniversary',
    ),
    'birthday': _birthday,
    'occasion-other': FestiveLook._(
      Color(0xffc4553c),
      Color(0xffff9e87),
      Color(0xfffbe4dc),
      Color(0xff3e2621),
      decoration: 'occasion-other',
      garland: true,
      icon: 'occasion-other',
    ),
  };

  static const _birthday = FestiveLook._(
    Color(0xffc23e6c),
    Color(0xffff8db6),
    Color(0xfffadde8),
    Color(0xff3e1f2d),
    decoration: 'birthday',
    icon: 'birthday',
  );

  /// Milestones without a drawing of their own get bunting and keep their
  /// line icon.
  static const _bunting = FestiveLook._(
    Color(0xffc4553c),
    Color(0xffff9e87),
    Color(0xfffbe4dc),
    Color(0xff3e2621),
    decoration: 'occasion-other',
    garland: true,
  );

  /// The look for an icon key such as `christmas`. [age] is the birthday
  /// being reached, when it's known and ages are on.
  /// The look for exactly this icon, without falling back to the bunting.
  static FestiveLook? named(String iconKey) => _looks[iconKey];

  static FestiveLook of(String iconKey, {int? age}) {
    if (iconKey == 'birthday' && age != null && isBigBirthday(age)) {
      return FestiveLook._(
        _birthday._ink,
        _birthday._darkInk,
        _birthday._tint,
        _birthday._darkTint,
        decoration: 'big-birthday',
        icon: 'birthday',
        number: age,
      );
    }
    return _looks[iconKey] ?? _bunting;
  }
}

/// Birthdays that get gold number balloons: 1, 13, 16, 18, 21, then every ten
/// years from 30 to 100.
bool isBigBirthday(int age) =>
    const {1, 13, 16, 18, 21}.contains(age) ||
    (age >= 30 && age <= 100 && age % 10 == 0);

/// Plays its child's drawings for a few seconds when it first shows and each
/// time the app comes back, then rests. Stays still when the phone asks for
/// less movement.
class _Playing extends StatefulWidget {
  const _Playing({required this.builder, this.still = false});

  /// Never moves, such as the icons in a long list.
  final bool still;
  final Widget Function(Animation<double> play) builder;

  @override
  State<_Playing> createState() => _PlayingState();
}

class _PlayingState extends State<_Playing>
    with SingleTickerProviderStateMixin {
  late final _play = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );
  late final AppLifecycleListener _lifecycle;
  bool? _still;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _start);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = widget.still || MediaQuery.disableAnimationsOf(context);
    if (still == _still) return;
    _still = still;
    _start();
  }

  void _start() {
    if (_still ?? true) {
      _play.value = 0;
    } else {
      _play.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_play);
}

/// A painted icon on its rounded tile.
class FestiveIconTile extends StatelessWidget {
  const FestiveIconTile(
    this.name, {
    super.key,
    required this.tint,
    this.size = 52,
    this.still = false,
  });

  /// A key from [festiveIcons].
  final String name;
  final Color tint;
  final double size;

  /// Never moves, such as the icons in a long list.
  final bool still;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: RepaintBoundary(
        child: _Playing(
          still: still,
          builder: (play) => CustomPaint(
            painter: FestivePainter(
              festiveIcons[name]!.on(dark: palette.dark),
              play: play,
              unitsWide: 52,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A picture that stands by itself, such as a wrapped present or the basket on
/// an empty Shopping List.
class FestivePicture extends StatelessWidget {
  const FestivePicture(
    this.name, {
    super.key,
    required this.width,
    this.still = false,
  });

  /// A key from [festivePictures], or 'no-spoilers'.
  final String name;
  final double width;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final drawing = name == 'no-spoilers'
        ? noSpoilersDrawing
        : festivePictures[name]!;
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: width * drawing.size.height / drawing.size.width,
        child: RepaintBoundary(
          child: _Playing(
            still: still,
            builder: (play) => CustomPaint(
              painter: FestivePainter(
                drawing.on(dark: palette.dark),
                play: play,
                unitsWide: drawing.size.width,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The decoration behind the words on a card. Fills the card, which clips it.
class FestiveDecoration extends StatelessWidget {
  const FestiveDecoration(
    this.look, {
    super.key,
    this.lit = false,
    this.crowded = false,
    this.drop = 0,
    this.short = false,
  });

  final FestiveLook look;

  /// On a card filled with colour, for the day itself.
  final bool lit;

  /// The title runs into the corner, so the drawing fades back behind it.
  final bool crowded;

  /// How far down to start, to clear a long title. What runs along the top
  /// edge stays there.
  final double drop;

  /// Birthday balloons on short strings, for words that run underneath.
  final bool short;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Opacity(
        opacity: crowded ? .28 : 1,
        child: RepaintBoundary(
          child: _Playing(
            builder: (play) => CustomPaint(
              painter: FestivePainter(
                // The fill is light on the dark shades and deep on paper, so
                // the drawing swaps to suit it.
                festiveDecorations['${look.decoration}${short ? '-short' : ''}']!
                    .on(dark: palette.dark != lit),
                play: play,
                unitsWide: cardUnits,
                garland: look.garland,
                number: look.number,
                tucked: lit,
                drop: drop,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// The width the decorations are drawn for.
  static const cardUnits = 358.0;

  /// How far a decoration is scaled on a card this wide. A tablet's card
  /// shows more garland instead of huge lights.
  static double scaleFor(double width) => math.min(width / cardUnits, 1.2);
}

/// Paints a drawing's pieces, pinned to the top right.
class FestivePainter extends CustomPainter {
  FestivePainter(
    this.pieces, {
    required this.play,
    required this.unitsWide,
    this.number,
    this.garland = false,
    this.tucked = false,
    this.drop = 0,
  }) : super(repaint: play);

  final List<FestivePiece> pieces;
  final Animation<double> play;
  final double unitsWide;
  final int? number;

  /// Hangs along the whole top edge rather than sitting in the corner.
  final bool garland;

  /// Keeps clear of the words on a lit card, which run wider: a garland hangs
  /// higher, and anything else is smaller and further into the corner.
  final bool tucked;

  /// How far down, in the card's own pixels, to paint all but the pieces
  /// along the top edge.
  final double drop;

  static final _paths = <String, Path>{};
  static Path _path(String data) => _paths[data] ??= parseSvgPathData(data);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = unitsWide == FestiveDecoration.cardUnits
        ? FestiveDecoration.scaleFor(size.width)
        : size.width / unitsWide;
    canvas
      ..save()
      ..translate(size.width - unitsWide * scale, 0)
      ..scale(scale);
    if (tucked && garland) {
      canvas.translate(0, -5);
    } else if (tucked) {
      canvas
        ..translate(unitsWide * .26, 0)
        ..scale(.74);
    }
    for (final piece in pieces) {
      canvas.save();
      if (!piece.top) canvas.translate(0, drop / scale);
      _paintPiece(canvas, piece);
      canvas.restore();
    }
    canvas.translate(0, drop / scale);
    if (number case final number?) _paintNumber(canvas, '$number');
    canvas.restore();
  }

  /// -1 to 1, and 0 at both ends of the play so nothing jumps.
  double _wave(double cycles, int delay) {
    final t = play.value;
    if (t == 0 || t == 1) return 0;
    final ease = math.min(1.0, math.min(t, 1 - t) * 5);
    return ease * math.sin(2 * math.pi * (t * cycles - delay * .22));
  }

  void _paintPiece(Canvas canvas, FestivePiece piece) {
    final move = piece.move;
    final wave = switch (move) {
      null => 0.0,
      FestiveMove.flicker => _wave(5, piece.delay),
      FestiveMove.twinkle => _wave(3, piece.delay),
      _ => _wave(2, piece.delay),
    };
    var fade = 1.0;
    canvas.save();
    switch (move) {
      case null:
        break;
      case FestiveMove.twinkle:
        fade = 1 - .5 * wave.abs();
      case FestiveMove.bob:
        canvas.translate(0, wave * 2);
      case FestiveMove.rise:
        canvas.translate(0, wave * 3);
      case FestiveMove.drop:
        canvas.translate(0, wave * 5);
      case FestiveMove.fall:
        canvas.translate(wave * -2, wave * 2.5);
      case FestiveMove.sway:
        _around(canvas, piece.at!, () => canvas.rotate(wave * .05));
      case FestiveMove.flicker:
        _around(
          canvas,
          piece.at!,
          () => canvas.scale(1 - wave * .04, 1 + wave * .05),
        );
    }
    for (final shape in piece.shapes) {
      final path = _path(shape.path);
      if (shape.clip case final clip?) {
        canvas
          ..save()
          ..clipPath(_path(clip));
      }
      if (shape.fill case final fill?) {
        canvas.drawPath(path, Paint()..color = _faded(fill, fade));
      }
      if (shape.stroke case final stroke?) {
        canvas.drawPath(
          path,
          Paint()
            ..color = _faded(stroke, fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = shape.width
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      if (shape.clip != null) canvas.restore();
    }
    canvas.restore();
  }

  void _around(Canvas canvas, Offset at, VoidCallback turn) {
    canvas.translate(at.dx, at.dy);
    turn();
    canvas.translate(-at.dx, -at.dy);
  }

  Color _faded(int colour, double fade) {
    final color = Color(colour);
    return fade == 1 ? color : color.withValues(alpha: color.a * fade);
  }

  static const _numberCentre = Offset(283, 35);
  static const _numberWidth = 62.0;

  /// The age as gold foil balloons, sized to stay in the corner.
  void _paintNumber(Canvas canvas, String digits) {
    TextPainter text(Paint paint) => TextPainter(
      text: TextSpan(
        text: digits,
        style: TextStyle(
          fontFamily: appFont,
          fontSize: 46,
          fontWeight: FontWeight.w800,
          foreground: paint,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final edge = text(
      Paint()
        ..color = const Color(0xffc98512)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round,
    );
    final box = Offset.zero & edge.size;
    final foil = text(
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfffff0b8), Color(0xffffd05a), Color(0xffe29a22)],
          stops: [.15, .5, .9],
        ).createShader(box),
    );
    final fit = math.min(1.0, _numberWidth / edge.width);
    canvas
      ..save()
      ..translate(_numberCentre.dx, _numberCentre.dy + _wave(2, 0) * 2)
      ..scale(fit)
      ..translate(-edge.width / 2, -edge.height / 2);
    edge.paint(canvas, Offset.zero);
    foil.paint(canvas, Offset.zero);
    canvas.restore();
    edge.dispose();
    foil.dispose();
  }

  @override
  bool shouldRepaint(FestivePainter oldDelegate) =>
      oldDelegate.pieces != pieces ||
      oldDelegate.number != number ||
      oldDelegate.garland != garland ||
      oldDelegate.tucked != tucked ||
      oldDelegate.drop != drop;
}

/// Candy-cane stripes over the filled part of a progress bar.
class CandyStripes extends StatelessWidget {
  const CandyStripes({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: FractionallySizedBox(
      widthFactor: value.clamp(0, 1),
      heightFactor: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: const CustomPaint(painter: _StripePainter()),
      ),
    ),
  );
}

class _StripePainter extends CustomPainter {
  const _StripePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xffff6b5e),
    );
    final white = Paint()..color = const Color(0xfffff3ee);
    final slant = size.height * .45;
    for (var x = 7.0; x < size.width + slant; x += 15) {
      canvas.drawPath(
        Path()
          ..moveTo(x + slant, 0)
          ..lineTo(x + slant + 7, 0)
          ..lineTo(x + 7, size.height)
          ..lineTo(x, size.height)
          ..close(),
        white,
      );
    }
  }

  @override
  bool shouldRepaint(_StripePainter oldDelegate) => false;
}
