import 'package:material_ui/material_ui.dart';

import '../../app/ry_icons.dart';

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
    return RyIconTile(preset?.$1 ?? 'admin-other', size: size);
  }
}
