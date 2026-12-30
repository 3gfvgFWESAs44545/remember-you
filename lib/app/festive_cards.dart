import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'festive_art.dart';

/// The top of a plan, dressed up for its occasion: the painted icon, the
/// decoration from the Next up card, and a small celebration once everything
/// is ticked off. [FeatureBanner] is the plain version.
class FestivePlanBanner extends StatelessWidget {
  const FestivePlanBanner({
    super.key,
    required this.look,
    required this.title,
    required this.date,
    required this.lineIcon,
    required this.done,
    required this.total,
    required this.status,
  });

  final FestiveLook look;
  final String title;

  /// The full date, such as "Saturday, 25 December 2027", or nothing.
  final String date;

  /// Shown for milestones without a painted icon.
  final Widget lineIcon;
  final int done;
  final int total;

  /// How much is left, such as "3 things left to do".
  final String status;

  bool get _finished => total > 0 && done == total;

  static const _tile = 52.0;
  static const _gap = 16.0;

  /// How much of the corner a decoration needs, in the units it's drawn in.
  double get _corner => switch (look) {
    FestiveLook(decoration: 'mothers-day') => 64,
    FestiveLook(number: final number?) when number >= 100 => 122,
    _ => 100,
  };

  static double _width(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  static double _height(
    BuildContext context,
    String text,
    TextStyle style,
    double width,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: math.max(0, width));
    final height = painter.height;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, card) {
      final width = card.maxWidth;
      final wide = width >= 480;
      final scale = FestiveDecoration.scaleFor(width);
      final padding = wide ? 22.0 : 16.0;
      final top = look.garland ? padding + 9 * scale : padding;
      final titleStyle = pageHeading.copyWith(
        fontFamily: appFont,
        color: ink,
        fontSize: wide ? 30 : 26,
      );
      final dateStyle = TextStyle(
        fontFamily: appFont,
        color: ink.withValues(alpha: .9),
        fontSize: 15,
        height: 1.35,
      );
      final statusStyle = TextStyle(
        fontFamily: appFont,
        color: _finished ? look.ink : muted,
        fontWeight: _finished ? FontWeight.w700 : FontWeight.w600,
      );
      // The weekday goes on its own line, which leaves the corner free.
      final day = wide ? date : date.replaceFirst(', ', '\n');
      final words = _finished ? 'Everything’s ready. Nice work!' : status;

      final before = padding + _tile + _gap;
      final room = width - before - padding;
      final corner = width - _corner * scale - before;
      final titleReaches = _width(context, title, titleStyle) > corner;
      // Moves the drawing under a title that needs its corner. What hangs
      // from the top edge can't move, so it fades back instead.
      final moves = titleReaches && !look.garland && !look.hangs;
      final crowded =
          (titleReaches && !moves) ||
          (!look.garland && _width(context, day, dateStyle) > corner) ||
          (look.garland && MediaQuery.textScalerOf(context).scale(1) > 1.3);
      final drop = moves
          ? _height(context, title, titleStyle, room) + padding
          : 0.0;

      return Card(
        margin: EdgeInsets.zero,
        color: porcelain,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: FestiveDecoration(look, crowded: crowded, drop: drop),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(padding, top, padding, padding),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (look.icon case final icon?)
                    FestiveIconTile(icon, tint: look.tint)
                  else
                    lineIcon,
                  const SizedBox(width: _gap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: titleStyle),
                        if (date.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Expanded(child: Text(day, style: dateStyle)),
                              // The lights leave room for this underneath.
                              if (_finished && look.garland)
                                const FestivePicture('finished', width: 100),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        if (total > 0) ...[
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              // Stops short of a drawing in the corner.
                              maxWidth:
                                  _finished && (look.garland || look.hangs)
                                  ? double.infinity
                                  : wide
                                  ? 230
                                  : 150,
                            ),
                            child: _bar(),
                          ),
                          const SizedBox(height: 9),
                        ],
                        Row(
                          children: [
                            Expanded(child: Text(words, style: statusStyle)),
                            if (_finished && !look.garland)
                              const FestivePicture('tick', width: 30),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _bar() => Stack(
    children: [
      LinearProgressIndicator(
        value: done / total,
        minHeight: 7,
        borderRadius: BorderRadius.circular(8),
        color: look.ink,
        backgroundColor: track,
        semanticsLabel: 'Plan progress, $done of $total done',
      ),
      if (look.stripedBar)
        Positioned.fill(child: CandyStripes(value: done / total)),
    ],
  );
}

/// The birthday card on someone's page in the week before, with their balloons
/// or gold number in the corner.
class FestiveBirthdayCard extends StatelessWidget {
  const FestiveBirthdayCard({
    super.key,
    required this.look,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.underneath = false,
  });

  final FestiveLook look;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// Runs the subtitle under the balloons, which get short strings.
  final bool underneath;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: porcelain,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, card) {
          // Keeps the words off the balloons.
          final clear = 84 * FestiveDecoration.scaleFor(card.maxWidth);
          return Stack(
            children: [
              Positioned.fill(
                child: FestiveDecoration(look, short: underneath),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 94),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 8, 14),
                  child: Row(
                    children: [
                      FestiveIconTile(look.icon!, tint: look.tint, size: 48),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(
                                right: underneath ? clear : 0,
                              ),
                              child: Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 17,
                                  height: 1.25,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: TextStyle(
                                color: look.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!underneath) SizedBox(width: clear),
                      Icon(Icons.chevron_right_rounded, color: muted),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// What an empty screen says, with a picture above it. [plain] shows instead
/// when Festive cards is off.
class FestiveEmptyCard extends StatelessWidget {
  const FestiveEmptyCard({
    super.key,
    required this.picture,
    required this.title,
    required this.subtitle,
    required this.plain,
    this.onTap,
  });

  /// A key from [festivePictures].
  final String picture;
  final String title;
  final String subtitle;
  final Widget plain;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: festiveCards,
    builder: (context, festive, _) => !festive
        ? plain
        : Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
                child: Column(
                  children: [
                    LayoutBuilder(
                      builder: (context, card) => FestivePicture(
                        picture,
                        width: math.min(card.maxWidth, 320),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 15),
                    ),
                  ],
                ),
              ),
            ),
          ),
  );
}
