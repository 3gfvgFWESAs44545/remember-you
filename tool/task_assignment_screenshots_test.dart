// Renders tasks being given to household members, for the release notes. Not part of the test suite: run with
//   flutter test --update-goldens tool/task_assignment_screenshots_test.dart
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/extra_tools.dart';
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

  testWidgets('give tasks to people', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    Future<void> shoot(String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../build/task-assignment/$name.png'),
    );
    final database = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: true,
    );
    addTearDown(database.close);
    String day(int days) =>
        dateValue(DateUtils.addDaysToDate(DateTime.now(), days));
    late int dinner;
    late int car;
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeSetting(householdLoginKey, 'Robin');
      await database.writeSetting(householdMembersKey, '["Robin","Sam"]');
      for (final (title, days, who) in [
        ('Pick up dinner supplies', 1, 'Sam'),
        ('Put up the outdoor lights', 3, ''),
        ('Book the boiler service', 6, 'Robin'),
      ]) {
        await database.saveRecord(RecordKind.tasks, {
          'title': title,
          'date': day(days),
          'assignedTo': who,
        });
      }
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Family dinner',
        'date': day(18),
        'recurrence': 'Yearly',
        'tasks': writeOccasionTasks([
          planTask('Send the invites', done: true, assignedTo: 'Robin'),
          planTask('Order the cake', assignedTo: 'Sam'),
          planTask('Plan the menu', assignedTo: 'Robin'),
          planTask('Borrow extra chairs'),
        ]),
      });
      dinner = (await database.loadRecords(RecordKind.occasions)).single.id;
      await database.saveRecord(RecordKind.renewals, {
        'title': 'Car insurance',
        'date': day(20),
        'recurrence': 'Yearly',
        'visibility': 'Household',
        'tasks': writeOccasionTasks([
          planTask('Check this year’s renewal price', assignedTo: 'Robin'),
          planTask('Get 3 quotes', assignedTo: 'Sam'),
          planTask('Renew or switch'),
        ]),
      });
      car = (await database.loadRecords(RecordKind.renewals)).single.id;
    });
    PlanningPage page(RecordKind kind) => PlanningPage(
      key: ValueKey(kind),
      database: database,
      kind: kind,
      title: 'Plans',
      icon: Icons.event_outlined,
      tint: Colors.white,
      openOccasionId: kind == RecordKind.occasions ? dinner : null,
      openRenewalId: kind == RecordKind.renewals ? car : null,
    );
    await tester.pumpWidget(_app(page(RecordKind.occasions)));
    await tester.pumpAndSettle();
    await shoot('plan');
    await tester.tap(find.byKey(const ValueKey('plan-task-assignee-3')));
    await tester.pumpAndSettle();
    await shoot('choose');
    await tester.tapAt(const Offset(200, 80));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_app(page(RecordKind.renewals)));
    await tester.pumpAndSettle();
    await shoot('life-admin');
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
    await shoot('tasks');
  });
}
