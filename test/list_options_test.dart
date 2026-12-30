import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/list_sort.dart';
import 'package:remember_you/data/task_repeat.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/lists/list_copy.dart';
import 'package:remember_you/features/lists/list_order_page.dart';
import 'package:remember_you/features/lists/list_platform.dart';
import 'package:remember_you/features/lists/optional_list_page.dart';
import 'package:remember_you/features/recommendations/recommendations_page.dart';
import 'package:remember_you/features/shopping/shopping_page.dart';
import 'package:remember_you/features/shopping/usuals.dart';

Future<AppDatabase> _open(
  WidgetTester tester,
  Future<void> Function(AppDatabase database) fill, {
  bool household = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 1100);
  addTearDown(tester.view.reset);
  final database = AppDatabase.withExecutor(
    NativeDatabase.memory(),
    isHousehold: household,
  );
  addTearDown(database.close);
  await tester.runAsync(() async {
    await database.initialize();
    await fill(database);
  });
  return database;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The text of each of [labels] on screen, from the top down.
List<String> _fromTheTop(WidgetTester tester, List<String> labels) =>
    labels.where((label) => find.text(label).evaluate().isNotEmpty).toList()
      ..sort(
        (a, b) => tester
            .getTopLeft(find.text(a))
            .dy
            .compareTo(tester.getTopLeft(find.text(b)).dy),
      );

Future<void> _addTask(
  AppDatabase database,
  String title, [
  Map<String, String> fields = const {},
]) => database.saveRecord(RecordKind.tasks, {
  'title': title,
  'date': '',
  'assignedTo': '',
  'repeat': '',
  ...fields,
});

void main() {
  test('dragging keeps hidden things in place and puts new ones first', () {
    expect(inOwnOrder(['new', 'a', 'b', 'c'], ['c', 'a', 'b'], (it) => [it]), [
      'new',
      'c',
      'a',
      'b',
    ]);
    // A row of several goes where the first of them was put, even when one
    // has joined it since.
    expect(
      inOwnOrder(
        [
          ['x', 'gift2', 'gift1'],
          ['a'],
          ['b'],
        ],
        ['a', 'gift1', 'b', 'gift2'],
        (it) => it,
      ),
      [
        ['a'],
        ['x', 'gift2', 'gift1'],
        ['b'],
      ],
    );
    expect(
      mergeListOrder(
        saved: ['milk', 'collected', 'bread', 'deleted', 'eggs'],
        shown: ['eggs', 'new', 'milk', 'bread'],
        known: {'milk', 'collected', 'bread', 'eggs', 'new'},
      ),
      ['eggs', 'new', 'collected', 'milk', 'bread'],
    );
  });

  test('a repeating task comes back where it was dragged to', () async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await database.initialize();
    await _addTask(database, 'Post letter');
    await _addTask(database, 'Bins out', {
      'date': '2026-12-01',
      'repeat': 'daily',
    });
    await _addTask(database, 'Call Sam');
    final [post, bins, call] = await database.loadRecords(RecordKind.tasks);
    await database.writeListOrder(AppList.tasks, [
      '${call.id}',
      '${bins.id}',
      '${post.id}',
    ]);
    await completeTask(database, bins, repeatFromDone: false);
    final again = (await database.loadRecords(RecordKind.tasks)).last;
    expect(again.fields['complete'], 'no');
    expect(await database.readListOrder(AppList.tasks), [
      '${call.id}',
      '${again.id}',
      '${bins.id}',
      '${post.id}',
    ]);
  });

  test(
    'the choices made before every list could be sorted still count',
    () async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      expect(await database.readListSort(AppList.shopping), ListSort.aisle);
      expect(await database.readListSort(AppList.tasks), ListSort.due);
      await database.writeSetting('shoppingView', 'all');
      await database.writeSetting('tasksSort', 'newest');
      expect(await database.readListSort(AppList.shopping), ListSort.name);
      expect(await database.readListSort(AppList.tasks), ListSort.newest);
    },
  );

  test('a copy reads well as a message and on paper', () {
    const list = ListCopy(
      title: 'Shopping List',
      left: 'to get',
      sections: [
        (
          heading: 'Fruit & Veg',
          items: [
            CopyItem('Apples', amount: '6', notes: 'Red\nones'),
            CopyItem('Pears', done: true),
          ],
        ),
        (heading: 'Bakery', items: [CopyItem('Rolls', done: true)]),
        (
          heading: 'Gifts',
          items: [CopyItem('Scarf for <Sam>', gift: true, who: 'Avery')],
        ),
      ],
    );
    expect(
      list.including(defaultCopyChoices).toText(),
      'Shopping List, 1 to get\n\nFruit & Veg\n• Apples × 6\n   Red\n   ones',
    );
    final everything = list.including((
      details: false,
      done: true,
      who: true,
      gifts: true,
    ));
    expect(
      everything.toText(),
      'Shopping List, 2 to get\n\n'
      'Fruit & Veg\n• Apples\n✓ Pears\n\n'
      'Bakery\n✓ Rolls\n\n'
      'Gifts\n• Scarf for <Sam> (Avery)',
    );
    final page = everything.toHtml(date: 'Wednesday');
    expect(page, contains('Scarf for &lt;Sam&gt;'));
    expect(page, isNot(contains('<Sam>')));
    expect(page, contains('Fruit &amp; Veg'));
  });

  testWidgets('Shopping can be dragged into your own order', (tester) async {
    final database = await _open(tester, (database) async {
      await database.addItem('Bread', 'Bakery', '', '');
      await database.addItem('Apples', 'Fresh', '', '');
      await database.addItem('Milk', 'Dairy', '', '');
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    // One button, with the settings inside it.
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
    await _tap(tester, find.byTooltip('Shopping options'));
    expect(find.text('Shopping settings'), findsOneWidget);
    await _tap(tester, find.text('Sort by'));
    await _tap(tester, find.text('My own order'));
    expect(find.byType(ListOrderPage), findsOneWidget);
    // It starts as the list was, in aisle order.
    const items = ['Milk', 'Bread', 'Apples'];
    expect(_fromTheTop(tester, items), items);

    final handles = find.byIcon(Icons.drag_handle_rounded);
    final gesture = await tester.startGesture(tester.getCenter(handles.last));
    await tester.pump();
    // A finger moves a little at a time.
    for (var moved = 0; moved < 13; moved++) {
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Done'));
    expect(_fromTheTop(tester, items), ['Apples', 'Milk', 'Bread']);
    expect(await database.readListOrder(AppList.shopping), [
      'apples',
      'milk',
      'bread',
    ]);

    await _tap(tester, find.byTooltip('Shopping options'));
    await _tap(tester, find.text('Sort by'));
    await _tap(tester, find.text('A to Z'));
    expect(_fromTheTop(tester, items), ['Apples', 'Bread', 'Milk']);
  });

  testWidgets('your own order is still there after trying the others', (
    tester,
  ) async {
    final database = await _open(tester, (database) async {
      for (final title in ['Apples', 'Bins', 'Cards', 'Dentist']) {
        await _addTask(database, title, {'date': '2027-01-01'});
      }
      final ids = {
        for (final task in await database.loadRecords(RecordKind.tasks))
          task.fields['title']: '${task.id}',
      };
      await database.writeListSort(AppList.tasks, ListSort.own);
      await database.writeListOrder(AppList.tasks, [
        for (final title in ['Cards', 'Apples', 'Dentist', 'Bins']) ids[title]!,
      ]);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: OptionalListPage(
          database: database,
          list: AppList.tasks,
          onChanged: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    const titles = ['Apples', 'Bins', 'Cards', 'Dentist', 'New one'];
    const mine = ['Cards', 'Apples', 'Dentist', 'Bins'];
    Future<void> sortBy(String sort) async {
      await _tap(tester, find.byTooltip('Task options'));
      await _tap(tester, find.text('Sort by'));
      await _tap(tester, find.widgetWithText(ListTile, sort).last);
    }

    expect(_fromTheTop(tester, titles), mine);
    for (final sort in ['A to Z', 'Newest first', 'Due date']) {
      await sortBy(sort);
      expect(_fromTheTop(tester, titles), isNot(mine));
      await sortBy('My own order');
      expect(_fromTheTop(tester, titles), mine);
      await _tap(tester, find.text('Done'));
      expect(_fromTheTop(tester, titles), mine);
    }

    // Something added while it was sorted another way goes above the rest.
    await sortBy('A to Z');
    await tester.runAsync(() => _addTask(database, 'New one'));
    await sortBy('Due date');
    await sortBy('My own order');
    await _tap(tester, find.text('Done'));
    expect(_fromTheTop(tester, titles), ['New one', ...mine]);

    // And it's the same when the list is opened again.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: OptionalListPage(
          database: database,
          list: AppList.tasks,
          onChanged: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_fromTheTop(tester, titles), ['New one', ...mine]);
  });

  testWidgets('usuals go back on the list together', (tester) async {
    final database = await _open(tester, (database) async {
      for (final name in ['Bread', 'Milk', 'Candles', 'Eggs']) {
        await database.addItem(name, 'Other', '', '');
      }
      for (final item in await database.loadItems()) {
        if (item.name != 'Eggs') await database.setChecked(item.id, true);
      }
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Shopping options'));
    await _tap(tester, find.text('Add my usuals'));
    // None yet, so it asks which they are.
    expect(find.text('My usuals'), findsOneWidget);
    for (final name in ['Bread', 'Milk', 'Eggs']) {
      await _tap(tester, find.widgetWithText(CheckboxListTile, name));
    }
    await _tap(tester, find.text('Done'));
    expect(find.text('Already on your list'), findsOneWidget);
    expect(find.text('Candles'), findsNothing);
    await _tap(tester, find.widgetWithText(CheckboxListTile, 'Milk'));
    await _tap(tester, find.text('Add 1 to the list'));
    expect(
      {
        for (final item in await database.loadItems())
          if (!item.checked) item.name,
      },
      {'Bread', 'Eggs'},
    );
    expect(await loadUsuals(database), {'bread', 'milk', 'eggs'});

    await renameShoppingItem(database, 'Bread', 'Brown bread');
    await setUsual(database, 'Milk', false);
    expect(await loadUsuals(database), {'brown bread', 'eggs'});
  });

  testWidgets('sending tasks leaves out the ones that give a gift away', (
    tester,
  ) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final shared = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ListPlatform.channel,
      (call) async {
        shared.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ListPlatform.channel,
        null,
      ),
    );
    final database = await _open(tester, (database) async {
      await _addTask(database, 'Post the parcel');
      await _addTask(database, 'Buy a gift for Sam', {
        'autoGift': '4:christmas:2026-12-25',
        'occasion': 'Christmas',
      });
      await _addTask(database, 'Bins out', {'complete': 'yes'});
    });
    await tester.pumpWidget(
      MaterialApp(
        home: OptionalListPage(
          database: database,
          list: AppList.tasks,
          onChanged: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Task options'));
    await _tap(tester, find.text('Send a copy'));
    await _tap(tester, find.text('Copy'));
    expect(copied, ['Task List, 1 to do\n\n• Post the parcel']);

    await _tap(tester, find.byTooltip('Task options'));
    await _tap(tester, find.text('Send a copy'));
    await _tap(tester, find.text('Gift tasks'));
    await _tap(tester, find.text('Send'));
    expect((shared.single! as Map)['text'], contains('Buy a gift for Sam'));
  });

  testWidgets('household tasks can be sorted by who’s doing them', (
    tester,
  ) async {
    final database = await _open(tester, household: true, (database) async {
      await database.writeSetting(householdLoginKey, 'avery');
      await database.writeSetting(householdMembersKey, '["avery","jordan"]');
      await _addTask(database, 'Cook tea', {'assignedTo': 'jordan'});
      await _addTask(database, 'Book dentist');
      await _addTask(database, 'Bins out', {'assignedTo': 'avery'});
    });
    await tester.pumpWidget(
      MaterialApp(
        home: OptionalListPage(
          database: database,
          list: AppList.tasks,
          onChanged: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Task options'));
    await _tap(tester, find.text('Sort by'));
    await _tap(tester, find.text('Who’s doing it'));
    const rows = ['You', 'Bins out', 'Cook tea', 'Nobody yet', 'Book dentist'];
    expect(_fromTheTop(tester, rows), rows);
  });

  testWidgets('the wish list shows and sends only your own', (tester) async {
    final database = await _open(tester, household: true, (database) async {
      await database.writeSetting(householdLoginKey, 'avery');
      await database.writeSetting(householdMembersKey, '["avery","jordan"]');
      for (final (title, by) in [('Teapot', 'avery'), ('Kite', 'jordan')]) {
        await database.saveRecord(RecordKind.wishes, {
          'title': title,
          'visibility': 'Household',
          'addedBy': by,
        });
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        home: OptionalListPage(
          database: database,
          list: AppList.wishes,
          onChanged: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Wish List options'));
    await _tap(tester, find.text('Send a copy'));
    expect(find.text('Wish List\n\n• Teapot'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(find.text('Kite'), findsOneWidget);
    await _tap(tester, find.byTooltip('Wish List options'));
    await _tap(tester, find.text('Show'));
    await _tap(tester, find.text('My wishes only'));
    expect(find.text('Kite'), findsNothing);
    expect(find.text('Teapot'), findsOneWidget);
  });

  testWidgets('recommendations can be grouped by friend', (tester) async {
    final database = await _open(tester, (database) async {
      for (final (title, friend) in [
        ('Tunic', 'Sam'),
        ('Portal 2', ''),
        ('Emma', 'Jo'),
        ('Kes', 'sam'),
      ]) {
        await database.saveRecord(RecordKind.recommendations, {
          'title': title,
          'category': 'other',
          'recommendedBy': friend,
        });
      }
    });
    await tester.pumpWidget(
      MaterialApp(home: RecommendationsPage(database: database)),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Recommendation options'));
    await _tap(tester, find.text('Sort by'));
    await _tap(tester, find.text('Who recommended it'));
    const rows = [
      'From Jo',
      'Emma',
      'From sam',
      'Kes',
      'Tunic',
      'Nobody named',
      'Portal 2',
    ];
    expect(_fromTheTop(tester, rows), rows);
  });

  test('every list has its picture for the home screen', () {
    const android = 'android/app/src/main';
    final actions = File(
      '$android/kotlin/app/rememberyou/remember_you/ListActions.kt',
    ).readAsStringSync();
    for (final list in AppList.values) {
      final picture = RegExp(
        '"${list.name}" to R\\.drawable\\.(\\w+)',
      ).firstMatch(actions)?[1];
      expect(picture, isNotNull, reason: list.name);
      expect(
        File('$android/res/drawable-nodpi/$picture.png').existsSync(),
        isTrue,
        reason: list.name,
      );
    }
  });

  testWidgets('a home screen icon opens its list', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      ListPlatform.channel,
      (call) async => call.method == 'launchedWith' ? 'shopping' : null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(ListPlatform.channel, null),
    );
    final database = await _open(tester, (database) async {
      await database.addItem('Bread', 'Bakery', '', '');
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    expect(find.byType(ShoppingPage), findsOneWidget);

    Future<void> openIcon(String list) async {
      await messenger.handlePlatformMessage(
        ListPlatform.channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall('open', list)),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    await openIcon('tasks');
    expect(
      find.text('Tasks is turned off. Turn it on in Settings, under Lists.'),
      findsOneWidget,
    );
    await tester.runAsync(() => database.setListEnabled(AppList.tasks, true));
    await openIcon('tasks');
    expect(find.byType(ShoppingPage), findsNothing);
    expect(find.byType(OptionalListPage), findsOneWidget);
  });
}
