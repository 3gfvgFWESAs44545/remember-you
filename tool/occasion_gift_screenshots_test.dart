// Renders the Christmas plan with people still to buy for, for the release
// notes. Not part of the test suite: run with
//   flutter test --update-goldens tool/occasion_gift_screenshots_test.dart
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/lists/optional_list_page.dart';
import 'package:remember_you/features/occasions/planning_page.dart';
import 'package:remember_you/data/occasion_plans.dart';

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
    );
  }
  await loader.load();
}

ThemeData _theme() {
  final theme = rememberYouTheme();
  const fallback = ['Noto Color Emoji'];
  return theme.copyWith(
    textTheme: theme.textTheme.apply(fontFamilyFallback: fallback),
    primaryTextTheme: theme.primaryTextTheme.apply(
      fontFamilyFallback: fallback,
    ),
  );
}

Widget _app(Widget home) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: _theme(),
  home: DefaultTextStyle.merge(
    style: const TextStyle(fontFamilyFallback: ['Noto Color Emoji']),
    child: home,
  ),
);

void main() {
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT']!;
    await _font('Plus Jakarta Sans', [
      for (final weight in [400, 500, 600, 700, 800])
        'assets/fonts/PlusJakartaSans-$weight.ttf',
    ]);
    await _font('Instrument Serif', [
      'assets/fonts/InstrumentSerif-Regular.ttf',
    ]);
    await _font('MaterialIcons', [
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
    await _font('Noto Color Emoji', [
      '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf',
    ]);
  });

  testWidgets('christmas gifts', (tester) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    late int id;
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'date': '2026-12-25',
        'recurrence': 'Yearly',
        'tasks': writeOccasionTasks(const [
          (title: 'Get the Christmas tree down from storage', done: false),
          (title: 'Put up the tree and decorations', done: false),
          (title: 'Plan the Christmas menu', done: false),
        ]),
      });
      final occasion = (await database.loadRecords(
        RecordKind.occasions,
      )).single;
      id = occasion.id;
      for (final name in ['Mum', 'Dad', 'Jess', 'Sam']) {
        await database.saveRecord(RecordKind.people, {
          'title': name,
          'giftOccasions': 'birthday,christmas',
        });
      }
      final people = await database.loadRecords(RecordKind.people);
      int pid(String n) => people.firstWhere((p) => p.fields['title'] == n).id;
      for (final (title, person, status) in [
        ('Cosy slippers', 'Mum', 'Bought'),
        ('Whisky glasses', 'Dad', 'Idea'),
      ]) {
        await database.saveRecord(RecordKind.gifts, {
          'title': title,
          'person': person,
          'personId': '${pid(person)}',
          'occasion': 'Christmas',
          'occasionId': '$id',
          'occasionDate': '2026-12-25',
          'status': status,
        });
      }
      await database.saveRecord(RecordKind.gifts, {
        'title': 'Test',
        'occasion': 'Christmas',
        'occasionId': '$id',
        'status': 'Bought',
      });
      for (final name in ['Mum', 'Dad', 'Jess', 'Sam']) {
        await database.saveRecord(RecordKind.tasks, {
          'title': 'Arrange and buy a Christmas gift for $name',
          'personId': '${pid(name)}',
          'person': name,
          'occasion': 'Christmas',
          'autoGift': '${pid(name)}:christmas:2026-12-25',
          'date': '2026-12-20',
          if (name == 'Mum') 'complete': 'yes',
        });
      }
    });
    await tester.pumpWidget(
      _app(
        PlanningPage(
          database: database,
          kind: RecordKind.occasions,
          title: 'Occasions',
          icon: Icons.event_outlined,
          tint: Colors.white,
          openOccasionId: id,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../build/occasion-gifts/christmas.png'),
    );
  });

  testWidgets('home next up', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addDummyData();
    });
    await tester.pumpWidget(_app(HomePage(database: database)));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../build/occasion-gifts/home.png'),
    );
  });

  testWidgets('tasks', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'date': '2026-12-25',
        'recurrence': 'Yearly',
      });
      await database.saveRecord(RecordKind.tasks, {
        'title': 'Thank Luke for recommending Book 1',
        'date': '2026-12-19',
      });
      for (final (id, name) in [
        (1, 'Martin'),
        (2, 'Linda'),
        (3, 'Paul'),
        (4, 'Jason'),
        (5, 'Max'),
      ]) {
        await database.saveRecord(RecordKind.tasks, {
          'title': 'Arrange and buy a Christmas gift for $name',
          'personId': '$id',
          'person': name,
          'occasion': 'Christmas',
          'autoGift': '$id:christmas:2026-12-25',
          'date': '2026-12-20',
          if (name == 'Max') 'complete': 'yes',
        });
      }
      await database.saveRecord(RecordKind.tasks, {
        'title': 'Book the car in for its MOT',
        'date': '2027-01-08',
        'repeat': 'yearly',
      });
    });
    await tester.pumpWidget(
      _app(
        OptionalListPage(
          database: database,
          list: AppList.tasks,
          onChanged: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../build/occasion-gifts/tasks.png'),
    );
  });
}
