import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/app/painted_tile.dart';
import 'package:remember_you/features/shopping/aisle_editor_page.dart';
import 'package:remember_you/features/shopping/aisle_icons.dart';
import 'package:remember_you/features/shopping/shopping_aisles.dart';
import 'package:remember_you/features/shopping/shopping_page.dart';
import 'package:remember_you/features/shopping/shopping_settings_page.dart';

import 'support/item_sheet.dart';

void main() {
  testWidgets('shopping settings reorder, rename and add aisles', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeSetting(
        'shoppingAisles',
        '[{"name":"Bakery","hidden":false},{"name":"Drinks","hidden":false},{"name":"Fresh","hidden":false}]',
      );
      await database.addItem('Bread', 'Bakery', '', '');
      await database.addItem('Water', 'Drinks', '', '');
      await database.addItem('Apples', 'Fresh', '', '');
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aisle order'), findsNothing);
    await tester.tap(find.byTooltip('Shopping options'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Shopping settings'));
    await tester.tap(find.text('Shopping settings'));
    await tester.pumpAndSettle();
    expect(find.text('Shopping settings'), findsOneWidget);

    final handles = find.byType(ReorderableDragStartListener);
    expect(handles, findsNWidgets(3));
    final start = tester.getCenter(handles.first);
    final end = tester.getCenter(handles.last) + const Offset(0, 24);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(0, 12));
    await tester.pumpAndSettle();
    await gesture.moveTo(end);
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      await database.readSetting('aisleOrder'),
      '["drinks","bakery","fresh"]',
    );

    await tester.tap(find.text('Fresh'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit Fresh'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Fruit & Veg');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      (await database.loadItems()).singleWhere((i) => i.name == 'Apples').aisle,
      'Fruit & Veg',
    );

    await tester.tap(find.text('New aisle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Garden');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Garden'), findsOneWidget);
    expect(
      await database.readSetting('aisleOrder'),
      '["drinks","bakery","fruit & veg","garden"]',
    );
  });

  testWidgets('an aisle keeps the icon and colour someone picks', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeSetting('shoppingAisles', '[{"name":"Frozen"}]');
    });
    Future<ShoppingAisle> saved(String name) async => (await loadShoppingAisles(
      database,
    )).singleWhere((aisle) => aisle.name == name);
    String icon(Finder within) => tester
        .widget<PaintedTile>(
          find.descendant(of: within, matching: find.byType(PaintedTile)).first,
        )
        .name;

    await tester.pumpWidget(
      MaterialApp(home: ShoppingSettingsPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('New aisle'));
    await tester.pumpAndSettle();
    // The icon follows the name until one is picked.
    await tester.enterText(find.byType(TextFormField), 'Dog food');
    await tester.pumpAndSettle();
    expect(icon(find.byType(AisleEditorPage)), 'pet-insurance');

    final search = find.byKey(const ValueKey('aisle-icon-search'));
    await tester.enterText(search, 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('No icons match'), findsOneWidget);
    await tester.enterText(search, 'puppies');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('aisle-icon-pet-insurance')), findsOne);
    await tester.enterText(search, 'teddies');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('aisle-icon-teddy')));
    await tester.tap(find.byKey(const ValueKey('aisle-colour-purple')));
    await tester.pumpAndSettle();
    expect(icon(find.byType(AisleEditorPage)), 'teddy');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await saved('Dog food'), (
      name: 'Dog food',
      hidden: false,
      icon: 'teddy',
      colour: AisleColour.purple,
    ));

    // Hiding and renaming both leave the look alone.
    Future<void> choose(String aisle, [String? action]) async {
      await tester.tap(find.text(aisle));
      await tester.pumpAndSettle();
      await tester.tap(
        action == null ? find.byTooltip('Edit $aisle') : find.text(action),
      );
      await tester.pumpAndSettle();
    }

    await choose('Dog food', 'Hide when adding items');
    await choose('Dog food');
    await tester.enterText(find.byType(TextFormField), 'Treats for Rex');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await saved('Treats for Rex'), (
      name: 'Treats for Rex',
      hidden: true,
      icon: 'teddy',
      colour: AisleColour.purple,
    ));

    // The usual aisles can change too, and a name can't be used twice.
    await choose('Frozen');
    await tester.enterText(find.byType(TextFormField), 'treats for rex');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('You already have that aisle'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Big freezer');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await saved('Big freezer'), (
      name: 'Big freezer',
      hidden: false,
      icon: 'frozen',
      colour: AisleColour.blue,
    ));
  });

  testWidgets('an aisle card shows its own colour', (tester) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeSetting(
        'shoppingAisles',
        '[{"name":"Frozen"},{"name":"Garden","icon":"bbq","colour":"plum"}]',
      );
      await database.addItem('Peas', 'Frozen', '', '');
      await database.addItem('Charcoal', 'Garden', '', '');
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    final tiles = tester.widgetList<PaintedTile>(find.byType(PaintedTile));
    expect(
      [for (final tile in tiles) (tile.name, tile.colour)],
      [('frozen', AisleColour.blue.colour), ('bbq', AisleColour.plum.colour)],
    );
  });

  test('every aisle icon is drawn, and names find a fitting one', () {
    for (final icon in aisleIcons) {
      expect(PaintedTile.has(icon.key), isTrue, reason: icon.key);
    }
    expect(
      aisleIcons.map((icon) => icon.key).toSet().length,
      aisleIcons.length,
    );
    for (final MapEntry(key: name, value: icon) in const {
      'Cat litter': 'cat',
      'Batteries & bulbs': 'batteries',
      'Ice Cream': 'ice-cream',
      'Garden': 'plants',
      'DIY': 'tools',
      'Birthday cakes': 'cakes',
      'Middle aisle': 'offers',
      'Cheese': 'cheese',
      'Qwerty': 'aisle-other',
      '': 'aisle-other',
    }.entries) {
      expect(aisleLook(name).icon, icon, reason: name);
    }
    expect(aisleLook('Frozen').colour, AisleColour.blue);
    // An icon or colour from a newer version falls back to the usual one.
    expect(aisleLook('Frozen', icon: 'not-drawn-yet').icon, 'frozen');
    expect(AisleColour.forKey('tartan'), isNull);
  });

  testWidgets('keep till I finish leaves ticked items on the list', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeSetting('shoppingTicked', 'keep');
      await database.writeSetting('shoppingSounds', 'no');
      await database.addItem('Bread', 'Bakery', '', '');
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('Bread'), findsOneWidget);
    expect(find.text('Finish the trip'), findsOneWidget);
    expect(find.textContaining('Collected'), findsNothing);
    await tester.tap(find.text('Finish the trip'));
    await tester.pumpAndSettle();
    expect(find.text('Collected (1)'), findsOneWidget);
  });

  testWidgets('editing a catalogue entry keeps it collected and reusable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addItem('Bread', 'Bakery', '2', 'Sliced');
      await database.setChecked((await database.loadItems()).single.id, true);
      await database.addItem('Bread', 'Fresh', '', '');
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    final collected = find.text('Collected (1)');
    expect(find.text('Find a past item'), findsNothing);
    await tester.tap(collected);
    await tester.pumpAndSettle();
    final catalogueSearch = find.widgetWithText(TextField, 'Find a past item');
    await tester.enterText(catalogueSearch, 'bre');
    await tester.pumpAndSettle();
    await tester.tap(collected);
    await tester.pumpAndSettle();
    expect(find.text('Find a past item'), findsNothing);
    await tester.tap(collected);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(catalogueSearch).controller!.text, 'bre');
    final bread = find.descendant(
      of: find.byType(ExpansionTile),
      matching: find.widgetWithText(ListTile, 'Bread'),
    );
    await tester.ensureVisible(bread);
    await tester.pumpAndSettle();
    await tester.tap(bread);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit Bread'));
    await tester.pumpAndSettle();
    expect(find.text('Edit shopping item'), findsOneWidget);
    Future<void> pickAisle(String name) async {
      await tester.tap(find.widgetWithText(TextFormField, 'Aisle'));
      await tester.pumpAndSettle();
      final option = find.descendant(
        of: find.byType(BottomSheet).last,
        matching: find.text(name),
      );
      await tester.scrollUntilVisible(
        option,
        120,
        scrollable: find.descendant(
          of: find.byType(BottomSheet).last,
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
    }

    await pickAisle('Fresh');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('That item is already saved in this aisle.'),
      findsOneWidget,
    );

    await pickAisle('Frozen');
    await tester.enterText(find.widgetWithText(TextFormField, 'Quantity'), '3');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final frozen = (await database.loadItems()).singleWhere(
      (item) => item.aisle == 'Frozen',
    );
    expect(frozen.checked, isTrue);
    expect(frozen.quantity, '3');
    expect(frozen.notes, 'Sliced');
    final restore = find.byTooltip('Re-add Bread');
    await tester.ensureVisible(restore);
    await tester.pumpAndSettle();
    await tester.tap(restore);
    await tester.pumpAndSettle();
    expect(collected, findsNothing);
    expect(find.text('Bread × 3'), findsOneWidget);
    expect(
      (await database.loadItems())
          .singleWhere((item) => item.id == frozen.id)
          .checked,
      isFalse,
    );
  });

  testWidgets('the round add button opens the only new item form', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    final button = find.byType(FloatingActionButton);
    expect(
      tester.widget<FloatingActionButton>(button).shape,
      isA<CircleBorder>(),
    );
    expect(
      find.descendant(of: button, matching: find.byIcon(Icons.add)),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Add item'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('Aisle'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Item'),
      'Lemonade',
    );
    await tester.pump();
    await tester.tap(find.text('Add new item'));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    try {
      await tester.pump();
      final item = tester
          .getSemantics(find.widgetWithText(TextFormField, 'Item'))
          .getSemanticsData();
      expect(item.label, 'Item');
      expect(item.flagsCollection.isTextField, isTrue);
      // The aisle is picked from a list, so it reads as a button.
      final aisle = tester
          .getSemantics(find.widgetWithText(TextFormField, 'Aisle'))
          .getSemanticsData();
      expect(aisle.label, 'Aisle');
      expect(aisle.value, 'Choose an aisle');
      expect(aisle.flagsCollection.isButton, isTrue);
    } finally {
      semantics.dispose();
    }
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Pick an aisle for this item'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextFormField, 'Aisle'));
    await tester.pumpAndSettle();
    final drinks = find.text('Drinks');
    await tester.ensureVisible(drinks);
    await tester.pumpAndSettle();
    await tester.tap(drinks);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Drinks'), findsOneWidget);
    expect(find.text('Lemonade'), findsOneWidget);
    expect((await database.loadItems()).single.aisle, 'Drinks');
  });

  testWidgets('saved items with the same name can be re-added by aisle', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addItem('Bread', 'Bakery', '1', '');
      await database.addItem('Bread', 'Frozen', '2', 'Gluten free');
      for (final item in await database.loadItems()) {
        await database.setChecked(item.id, true);
      }
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add item'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Item'), 'Bread');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Bakery'), findsOneWidget);
    final frozenSuggestion = find.widgetWithText(ListTile, 'Frozen');
    expect(frozenSuggestion, findsOneWidget);
    await tester.tap(frozenSuggestion);
    await tester.pumpAndSettle();
    final items = await database.loadItems();
    expect(items.length, 2);
    expect(items.singleWhere((item) => item.aisle == 'Bakery').checked, isTrue);
    final frozen = items.singleWhere((item) => item.aisle == 'Frozen');
    expect(frozen.checked, isFalse);
    expect(frozen.notes, 'Gluten free');
  });

  testWidgets('collecting an item offers Undo for about ten seconds', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addItem('Chips', 'Treats & Snacks', '', '');
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(tickBox('Chips'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Chips collected'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Undo'), findsNothing);
    expect((await database.loadItems()).single.checked, isTrue);
  });

  testWidgets('confirmed catalogue deletion removes the past item', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addItem('Sourdough', 'Bakery', '2', 'Sliced');
      await database.setChecked((await database.loadItems()).single.id, true);
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Collected (1)'));
    await tester.pumpAndSettle();
    await openAndPick(tester, 'Sourdough', 'Delete');
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    expect((await database.loadItems()).single.name, 'Sourdough');
    await openAndPick(tester, 'Sourdough', 'Delete');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(await database.loadItems(), isEmpty);
    expect(find.text('Collected (1)'), findsNothing);
  });

  testWidgets('the add panel restores a past item with its details', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addItem('Sourdough', 'Bakery', '2', 'Sliced');
      await database.setChecked((await database.loadItems()).single.id, true);
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add item'));
    await tester.pumpAndSettle();
    final panel = find.byType(BottomSheet);
    await tester.enterText(
      find.descendant(of: panel, matching: find.byType(TextFormField)).first,
      'sour',
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: panel, matching: find.text('Sourdough')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sourdough × 2'), findsOneWidget);
    expect(find.text('Bakery'), findsOneWidget);
    expect(find.text('Sliced'), findsOneWidget);
  });
}
