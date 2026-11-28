import 'package:flutter/material.dart';

import '../../app/design.dart';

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
  custom(Icons.event_outlined, plum);

  const OccasionArt(this.icon, this.color, [this.imageName]);

  final IconData icon;
  final Color color;
  final String? imageName;
  String? get assetPath {
    final name = imageName;
    if (name == null) return null;
    return this == christmas ? christmasArt : 'assets/art/$name.jpg';
  }

  static OccasionArt forRecord(Map<String, String> fields) =>
      values.where((art) => art.name == fields['occasionArt']).firstOrNull ??
      forTitle(fields['title'] ?? '');

  static OccasionArt forTitle(String title) {
    final name = title.trim().toLowerCase().replaceAll('’', "'");
    return switch (name) {
      'christmas' => christmas,
      'easter' || 'easter sunday' => easter,
      "mother's day" => mothersDay,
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
  const OccasionArtwork({super.key, required this.art});

  final OccasionArt art;

  @override
  Widget build(BuildContext context) {
    final image = art.assetPath;
    if (image != null) {
      return Image.asset(
        image,
        fit: BoxFit.cover,
        alignment: art == OccasionArt.birthday
            ? const Alignment(.65, -.63)
            : const Alignment(.65, .35),
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => _illustration(),
      );
    }
    return _illustration();
  }

  Widget _illustration() => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.maxHeight.clamp(24.0, 128.0).toDouble();
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color.lerp(art.color, Colors.white, .52)!,
              Color.lerp(art.color, const Color(0xffffe7d9), .84)!,
            ],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: const Alignment(.69, .10),
              child: Icon(art.icon, size: size * .69, color: art.color),
            ),
            Align(
              alignment: const Alignment(.94, -.66),
              child: Icon(
                Icons.auto_awesome,
                size: size * .19,
                color: art.color,
              ),
            ),
          ],
        ),
      );
    },
  );
}
