import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../app/ry_icons.dart';
import '../../data/shopping_database.dart';

enum AislePreset {
  fresh(
    'Fruit & Veg',
    Icons.eco_outlined,
    Color(0xffdef0e1),
    Color(0xff235440),
    'fresh',
  ),
  meat(
    'Meat & Fish',
    Icons.set_meal_outlined,
    Color(0xfff9e0e2),
    Color(0xff803941),
    'meat',
  ),
  dairy(
    'Dairy',
    Icons.egg_alt_outlined,
    Color(0xffffefcf),
    Color(0xff6e5224),
    'dairy',
  ),
  worldFood(
    'World Food',
    Icons.public_rounded,
    Color(0xffe4e8fa),
    Color(0xff454c83),
    'world-food',
  ),
  cupboard(
    'Food Cupboard',
    Icons.inventory_2_outlined,
    Color(0xfff6e6d6),
    Color(0xff70462b),
    'cupboard',
  ),
  bakery(
    'Bakery',
    Icons.bakery_dining_outlined,
    Color(0xffffead7),
    Color(0xff76482c),
    'bakery',
  ),
  snacks(
    'Treats & Snacks',
    Icons.cookie_outlined,
    Color(0xfff9e4d7),
    Color(0xff85492f),
    'snacks',
  ),
  drinks(
    'Drinks',
    Icons.local_drink_outlined,
    Color(0xffeee3f8),
    Color(0xff674582),
    'drinks',
  ),
  alcohol(
    'Beer, Wine & Spirits',
    Icons.wine_bar_outlined,
    Color(0xfff3e2eb),
    Color(0xff723c5a),
    'alcohol',
  ),
  household(
    'Household',
    Icons.cleaning_services_outlined,
    Color(0xffdbf0ec),
    Color(0xff2f5d55),
    'household',
  ),
  beauty(
    'Health & Beauty',
    Icons.spa_outlined,
    Color(0xfff8e2ec),
    Color(0xff794766),
    'beauty',
  ),
  baby(
    'Baby & Toddler',
    Icons.child_care_rounded,
    Color(0xffffefda),
    Color(0xff82562d),
    'baby',
  ),
  pets(
    'Pets',
    Icons.pets_outlined,
    Color(0xffe6edda),
    Color(0xff4f6337),
    'pets',
  ),
  frozen(
    'Frozen',
    Icons.ac_unit_rounded,
    Color(0xffdceefa),
    Color(0xff244f72),
    'frozen',
  );

  const AislePreset(this.label, this.icon, this._tint, this._ink, this.art);

  final String label;
  final IconData icon;
  final Color _tint;
  final Color _ink;
  Color get tint => washFor(_tint);
  Color get ink => inkFor(_ink);
  final String art;

  static AislePreset? forName(String name) =>
      switch (name.trim().toLowerCase()) {
        'fresh' || 'fresh & chilled' || 'produce' => fresh,
        'pantry' => cupboard,
        'toiletries' => beauty,
        'freezer' => frozen,
        'beverages' => drinks,
        final normalized =>
          values
              .where((aisle) => aisle.label.toLowerCase() == normalized)
              .firstOrNull,
      };
}

/// An aisle in the shopper's route. Order matters: it is the walking order.
typedef ShoppingAisle = ({String name, bool hidden});

enum ShoppingTicked { hide, keep }

/// The Shopping list's own settings, kept on this device.
typedef ShoppingPreferences = ({
  List<ShoppingAisle> aisles,
  bool byAisle,
  ShoppingTicked ticked,
  bool sounds,
  Set<int> tickedThisTrip,
});

const shoppingAislesKey = 'shoppingAisles';
const shoppingViewKey = 'shoppingView';
const shoppingTickedKey = 'shoppingTicked';
const shoppingSoundsKey = 'shoppingSounds';
const shoppingTripKey = 'shoppingTrip';

List<String> _stringList(String? stored) {
  if (stored == null) return const [];
  try {
    final decoded = jsonDecode(stored);
    return decoded is List ? decoded.whereType<String>().toList() : const [];
  } on FormatException {
    return const [];
  }
}

/// Saved aisles, falling back to the presets in the old "Aisle order", plus
/// any aisle an item uses that is not saved yet, so nothing goes missing.
Future<List<ShoppingAisle>> loadShoppingAisles(
  ShoppingDatabase database, {
  List<ShoppingItem>? items,
}) async {
  final aisles = <ShoppingAisle>[];
  final seen = <String>{};
  void add(String name, {bool hidden = false}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || !seen.add(trimmed.toLowerCase())) return;
    aisles.add((name: trimmed, hidden: hidden));
  }

  final saved = await database.readSetting(shoppingAislesKey);
  var hasSaved = false;
  if (saved != null) {
    try {
      final decoded = jsonDecode(saved);
      if (decoded is List) {
        hasSaved = true;
        for (final entry in decoded.whereType<Map>()) {
          if (entry['name'] case final String name) {
            add(name, hidden: entry['hidden'] == true);
          }
        }
      }
    } on FormatException {
      // Rebuild the defaults below.
    }
  }
  final used = items ?? await database.loadItems();
  if (!hasSaved) {
    final names = {
      for (final item in used) item.aisle.toLowerCase(): item.aisle,
    };
    for (final key in _stringList(await database.readSetting('aisleOrder'))) {
      if (names[key] case final name?) add(name);
    }
    for (final preset in AislePreset.values) {
      add(names[preset.label.toLowerCase()] ?? preset.label);
    }
  }
  for (final item in used) {
    add(item.aisle);
  }
  return aisles;
}

Future<void> saveShoppingAisles(
  ShoppingDatabase database,
  List<ShoppingAisle> aisles,
) => database.transaction(() async {
  await database.writeSetting(
    shoppingAislesKey,
    jsonEncode([
      for (final aisle in aisles) {'name': aisle.name, 'hidden': aisle.hidden},
    ]),
  );
  // Older builds read this key for the walking order.
  await database.writeSetting(
    'aisleOrder',
    jsonEncode([for (final aisle in aisles) aisle.name.toLowerCase()]),
  );
});

Future<ShoppingPreferences> loadShoppingPreferences(
  ShoppingDatabase database, {
  List<ShoppingItem>? items,
}) async => (
  aisles: await loadShoppingAisles(database, items: items),
  byAisle: await database.readSetting(shoppingViewKey) != 'all',
  ticked: await database.readSetting(shoppingTickedKey) == 'keep'
      ? ShoppingTicked.keep
      : ShoppingTicked.hide,
  sounds: await database.readSetting(shoppingSoundsKey) != 'no',
  tickedThisTrip: {
    for (final id in _stringList(await database.readSetting(shoppingTripKey)))
      ?int.tryParse(id),
  },
);

Future<void> saveTickedThisTrip(ShoppingDatabase database, Set<int> ids) =>
    database.writeSetting(
      shoppingTripKey,
      jsonEncode([for (final id in ids) '$id']),
    );

/// An aisle's icon tile. Aisles someone named themselves get a price tag.
class AisleTile extends StatelessWidget {
  const AisleTile(this.name, {super.key, this.size = 40});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final preset = AislePreset.forName(name);
    if (preset != null) return RyIconTile(preset.art, size: size);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AreaColour.lists.background,
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: Icon(
        Icons.local_offer_outlined,
        size: size * .55,
        color: AreaColour.lists.foreground,
      ),
    );
  }
}
