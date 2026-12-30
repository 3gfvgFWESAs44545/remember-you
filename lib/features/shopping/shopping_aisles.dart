import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../app/painted_tile.dart';
import '../../data/app_database.dart';
import 'aisle_icons.dart';

/// The colours someone can give an aisle. Each is mixed softly into the aisle's
/// card and behind its icon.
enum AisleColour {
  red('Red', Color(0xffe5484d)),
  coral('Coral', Color(0xfff4764f)),
  orange('Orange', Color(0xfff08c2e)),
  yellow('Yellow', Color(0xffedbc2f)),
  lime('Lime', Color(0xff93bd3b)),
  green('Green', Color(0xff35a56b)),
  teal('Teal', Color(0xff1fa79c)),
  sky('Sky', Color(0xff45b4e6)),
  blue('Blue', Color(0xff3f7ae0)),
  purple('Purple', Color(0xff8a63d9)),
  plum('Plum', Color(0xffb0508f)),
  pink('Pink', Color(0xffec6ea6)),
  brown('Brown', Color(0xffa9744a)),
  grey('Grey', Color(0xff7d879c));

  const AisleColour(this.label, this.colour);

  final String label;
  final Color colour;

  static AisleColour? forKey(String? key) =>
      values.where((colour) => colour.name == key).firstOrNull;
}

enum AislePreset {
  fresh('Fruit & Veg', 'fresh', AisleColour.green),
  meat('Meat & Fish', 'meat', AisleColour.red),
  dairy('Dairy', 'dairy', AisleColour.yellow),
  worldFood('World Food', 'world-food', AisleColour.lime),
  cupboard('Food Cupboard', 'cupboard', AisleColour.brown),
  bakery('Bakery', 'bakery', AisleColour.orange),
  snacks('Treats & Snacks', 'snacks', AisleColour.coral),
  drinks('Drinks', 'drinks', AisleColour.purple),
  alcohol('Beer, Wine & Spirits', 'alcohol', AisleColour.plum),
  household('Household', 'household', AisleColour.sky),
  beauty('Health & Beauty', 'beauty', AisleColour.pink),
  baby('Baby & Toddler', 'baby', AisleColour.yellow),
  pets('Pets', 'pets', AisleColour.teal),
  frozen('Frozen', 'frozen', AisleColour.blue);

  const AislePreset(this.label, this.art, this.colour);

  final String label;
  final String art;
  final AisleColour colour;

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
/// [icon] and [colour] are the shopper's own picks, or null for the usual ones.
typedef ShoppingAisle = ({
  String name,
  bool hidden,
  String? icon,
  AisleColour? colour,
});

/// How an aisle is drawn: the shopper's own pick, else the usual one for an
/// aisle of that name, else the best guess from the name.
({String icon, AisleColour colour}) aisleLook(
  String name, {
  String? icon,
  AisleColour? colour,
}) {
  final preset = AislePreset.forName(name);
  final picked = icon != null && PaintedTile.has(icon) ? icon : null;
  final shown =
      picked ?? preset?.art ?? suggestAisleIcon(name) ?? 'aisle-other';
  return (
    icon: shown,
    colour:
        colour ??
        preset?.colour ??
        AislePreset.values
            .where((preset) => preset.art == shown)
            .firstOrNull
            ?.colour ??
        _tileColours[PaintedTile.colourOf(shown)] ??
        AisleColour.teal,
  );
}

/// The aisle colour nearest to each tile colour the icons are drawn for.
const _tileColours = {
  'pink': AisleColour.pink,
  'green': AisleColour.teal,
  'blue': AisleColour.blue,
  'amber': AisleColour.orange,
  'purple': AisleColour.purple,
  'coral': AisleColour.coral,
  'sky': AisleColour.sky,
  'lime': AisleColour.lime,
  'red': AisleColour.red,
  'grey': AisleColour.grey,
};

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
  AppDatabase database, {
  List<ShoppingItem>? items,
}) async {
  final aisles = <ShoppingAisle>[];
  final seen = <String>{};
  void add(
    String name, {
    bool hidden = false,
    String? icon,
    AisleColour? colour,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || !seen.add(trimmed.toLowerCase())) return;
    aisles.add((name: trimmed, hidden: hidden, icon: icon, colour: colour));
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
            add(
              name,
              hidden: entry['hidden'] == true,
              icon: switch (entry['icon']) {
                final String icon => icon,
                _ => null,
              },
              colour: switch (entry['colour']) {
                final String colour => AisleColour.forKey(colour),
                _ => null,
              },
            );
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
  AppDatabase database,
  List<ShoppingAisle> aisles,
) => database.transaction(() async {
  await database.writeSetting(
    shoppingAislesKey,
    jsonEncode([
      for (final aisle in aisles)
        {
          'name': aisle.name,
          'hidden': aisle.hidden,
          'icon': ?aisle.icon,
          'colour': ?aisle.colour?.name,
        },
    ]),
  );
  // Older builds read this key for the walking order.
  await database.writeSetting(
    'aisleOrder',
    jsonEncode([for (final aisle in aisles) aisle.name.toLowerCase()]),
  );
});

Future<ShoppingPreferences> loadShoppingPreferences(
  AppDatabase database, {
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

Future<void> saveTickedThisTrip(AppDatabase database, Set<int> ids) => database
    .writeSetting(shoppingTripKey, jsonEncode([for (final id in ids) '$id']));

/// An aisle's painted icon, on a tile of the aisle's colour.
class AisleTile extends StatelessWidget {
  const AisleTile(
    this.name, {
    super.key,
    this.icon,
    this.colour,
    this.size = 40,
  });

  AisleTile.of(ShoppingAisle aisle, {super.key, this.size = 40})
    : name = aisle.name,
      icon = aisle.icon,
      colour = aisle.colour;

  final String name;
  final String? icon;
  final AisleColour? colour;
  final double size;

  @override
  Widget build(BuildContext context) {
    final look = aisleLook(name, icon: icon, colour: colour);
    return PaintedTile(look.icon, size: size, colour: look.colour.colour);
  }
}
