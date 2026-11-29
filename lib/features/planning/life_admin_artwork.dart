import 'package:flutter/material.dart';

import '../../app/design.dart';

const lifeAdminPresets = <String, (String, IconData)>{
  'Car insurance': ('car-insurance', Icons.directions_car_outlined),
  'MOT': ('mot', Icons.build_outlined),
  'Vehicle tax': ('vehicle-tax', Icons.receipt_long_outlined),
  'Boiler service': ('boiler', Icons.water_drop_outlined),
  'Home insurance': ('home-insurance', Icons.home_outlined),
  'Broadband deal ends': ('broadband', Icons.wifi_rounded),
  'Mobile contract ends': ('mobile', Icons.smartphone_outlined),
  'Passport expiry': ('passport', Icons.flight_takeoff_rounded),
  'Pet insurance': ('pet-insurance', Icons.pets_outlined),
};

class LifeAdminArtwork extends StatelessWidget {
  const LifeAdminArtwork({super.key, required this.title, this.size = 48});

  final String title;
  final double size;

  @override
  Widget build(BuildContext context) {
    final preset = lifeAdminPresets.entries
        .where((entry) => entry.key.toLowerCase() == title.trim().toLowerCase())
        .firstOrNull
        ?.value;
    final fallback = ColoredBox(
      color: const Color(0xffefe2f5),
      child: Icon(
        preset?.$2 ?? Icons.event_repeat_rounded,
        color: plum,
        size: size * .48,
      ),
    );
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * .25),
        child: preset == null
            ? fallback
            : Image.asset(
                'assets/art/admin-${preset.$1}.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(.85, 0),
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}
