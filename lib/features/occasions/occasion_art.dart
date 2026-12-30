import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/festive_art.dart';
import '../../app/palette.dart';
import '../../app/ry_icons.dart';
import '../../data/milestones.dart';

enum OccasionArt {
  christmas(Icons.park_rounded, Color(0xff4c263c), 'christmas'),
  easter(Icons.egg_outlined, Color(0xff39634c), 'easter'),
  birthday(Icons.cake_outlined, Color(0xff8b355b), 'birthday'),
  anniversary(Icons.favorite_border_rounded, Color(0xff923f66), 'anniversary'),
  mothersDay(Icons.local_florist_outlined, Color(0xff8d416a), 'mothers-day'),
  fathersDay(Icons.card_giftcard_rounded, Color(0xff395a71), 'fathers-day'),
  newYear(Icons.auto_awesome_rounded, Color(0xff514479), 'new-year'),
  valentines(Icons.favorite_rounded, Color(0xffa1375c), 'valentines'),
  stPatricks(Icons.grass_rounded, Color(0xff396745), 'st-patricks'),
  halloween(Icons.nightlight_round, Color(0xff793d42), 'halloween'),
  bonfireNight(
    Icons.local_fire_department_rounded,
    Color(0xff853f39),
    'bonfire-night',
  ),
  thanksgiving(Icons.eco_rounded, Color(0xff793c28), 'thanksgiving'),
  boxingDay(Icons.redeem_rounded, Color(0xff465d6d), 'boxing-day'),
  custom(Icons.event_outlined, null),

  // Milestones, one for each [MilestoneStarter].
  graduated(Icons.school_outlined, Color(0xff3f5a8a), 'graduation'),
  newJob(Icons.work_outline_rounded, Color(0xff4b5e3c), 'new-job'),
  married(Icons.favorite_border_rounded, Color(0xff923f66), 'anniversary'),
  together(Icons.favorite_rounded, Color(0xffa1375c), 'valentines'),
  friends(Icons.people_outline_rounded, Color(0xff5a4a7a), 'friends'),
  movedIn(Icons.home_outlined, Color(0xff6b4f2a), 'moved-in'),
  pet(Icons.pets_rounded, Color(0xff5c4a32), 'pets'),
  passedTest(Icons.directions_car_outlined, Color(0xff465d6d), 'car-insurance'),
  remembering(Icons.local_florist_outlined, Color(0xff55606b), 'remembering'),
  milestone(Icons.flag_outlined, Color(0xff7a4b2a), 'milestone');

  const OccasionArt(this.icon, this._color, [this.imageName]);

  final IconData icon;
  final Color? _color;
  Color get color => switch (_color) {
    final colour? => inkFor(colour),
    null => accent,
  };
  final String? imageName;

  /// The icon for this occasion in the notebook icon set.
  String get iconKey => imageName ?? 'occasion-other';

  /// Whether this is a milestone's art rather than an occasion's.
  bool get isMilestoneArt => index > custom.index;

  static OccasionArt forMilestone(MilestoneStarter starter) =>
      switch (starter) {
        MilestoneStarter.graduated => graduated,
        MilestoneStarter.newJob => newJob,
        MilestoneStarter.married => married,
        MilestoneStarter.together => together,
        MilestoneStarter.friends => friends,
        MilestoneStarter.movedIn => movedIn,
        MilestoneStarter.pet => pet,
        MilestoneStarter.passedTest => passedTest,
        MilestoneStarter.remembering => remembering,
        MilestoneStarter.other => milestone,
      };

  static OccasionArt forRecord(Map<String, String> fields) =>
      isMilestone(fields)
      ? forMilestone(MilestoneStarter.of(fields))
      : values
                .where(
                  (art) =>
                      !art.isMilestoneArt && art.name == fields['occasionArt'],
                )
                .firstOrNull ??
            forTitle(fields['title'] ?? '');

  static OccasionArt forTitle(String title) {
    final name = title.trim().toLowerCase().replaceAll('’', "'");
    return switch (name) {
      'christmas' => christmas,
      'easter' || 'easter sunday' => easter,
      "mother's day" || "mother's day (us)" => mothersDay,
      "father's day" => fathersDay,
      "new year's day" => newYear,
      "valentine's day" => valentines,
      "st patrick's day" || "st. patrick's day" => stPatricks,
      'halloween' => halloween,
      'bonfire night' => bonfireNight,
      'thanksgiving' || 'us thanksgiving' => thanksgiving,
      'boxing day' => boxingDay,
      _ when name.endsWith('birthday') => birthday,
      _ when name.endsWith('anniversary') => anniversary,
      _ => custom,
    };
  }
}

class OccasionArtwork extends StatelessWidget {
  const OccasionArtwork({
    super.key,
    required this.art,
    this.size = 40,
    this.plain = false,
  });

  final OccasionArt art;
  final double size;

  /// Always the line icon, even when Festive cards is on.
  final bool plain;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: festiveCards,
    builder: (context, festive, _) {
      final look = FestiveLook.of(art.iconKey);
      // Remembering someone and the other milestones have no painted icon.
      return look.icon == null || plain || !festive
          ? RyIconTile(art.iconKey, size: size)
          : FestiveIconTile(
              look.icon!,
              tint: look.tint,
              size: size,
              still: true,
            );
    },
  );
}
