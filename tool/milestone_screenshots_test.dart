// Renders the milestone screens to PNGs for the release notes. Not part of
// the test suite: run with
//   flutter test --update-goldens tool/milestone_screenshots_test.dart
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/milestones.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/occasions/occasion_settings_page.dart';
import 'package:remember_you/features/occasions/planning_page.dart';
import 'package:remember_you/features/people/milestone_editor.dart';
import 'package:remember_you/features/people/people_page.dart';
import 'package:remember_you/features/reminders/reminder_actions.dart';
import 'package:remember_you/features/reminders/reminder_messages.dart';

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

/// Looks like an Android notification, worded by the app's own rules.
class _NotificationMock extends StatelessWidget {
  const _NotificationMock({required this.items});
  final List<(ReminderMessage, List<String>)> items;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff1f2a30),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(6, 6, 6, 14),
            child: Text(
              'Milestone reminders (mock-up of the phone’s notifications)',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ),
          for (final (message, buttons) in items)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              decoration: BoxDecoration(
                color: const Color(0xfff4f1ec),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.favorite, size: 14, color: Color(0xffc4553c)),
                      SizedBox(width: 6),
                      Text(
                        'Remember You · 9:00',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(message.body, style: const TextStyle(fontSize: 14)),
                  Row(
                    children: [
                      for (final label in buttons)
                        TextButton(onPressed: () {}, child: Text(label)),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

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

  late AppDatabase database;

  Future<void> setUpData(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addDummyData();
    });
  }

  Future<HouseholdRecord> milestoneTitled(
    WidgetTester tester,
    String start,
  ) async => (await tester.runAsync(
    () => database.loadRecords(RecordKind.occasions),
  ))!.firstWhere((record) => record.fields['title']!.startsWith(start));

  Future<int> personNamed(WidgetTester tester, String name) async =>
      (await tester.runAsync(
        () => database.loadRecords(RecordKind.people),
      ))!.firstWhere((record) => record.fields['title'] == name).id;

  Future<void> shoot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../build/milestone-screens/$name.png'),
    );
  }

  testWidgets('home', (tester) async {
    await setUpData(tester);
    await tester.pumpWidget(_app(HomePage(database: database)));
    await tester.pumpAndSettle();
    await shoot(tester, '1-home');
  });

  testWidgets('person page', (tester) async {
    await setUpData(tester);
    final james = await personNamed(tester, 'James Reed');
    await tester.pumpWidget(
      _app(PersonPage(database: database, personId: james)),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -150));
    await shoot(tester, '2-person-page');
  });

  testWidgets('editor', (tester) async {
    await setUpData(tester);
    final avery = await personNamed(tester, 'Avery Chen');
    final record = (await tester.runAsync(
      () => database.loadRecords(RecordKind.people),
    ))!.firstWhere((record) => record.id == avery);
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () =>
                    editMilestone(context, database, person: record),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Started a new job'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('milestone-phrase')),
      'started at the hospital',
    );
    await tester.tap(find.byKey(const ValueKey('milestone-day')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('milestone-month')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('March').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('milestone-year')),
      '2022',
    );
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await shoot(tester, '3-new-milestone');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await shoot(tester, '4-new-milestone-bottom');
  });

  testWidgets('plan page', (tester) async {
    await setUpData(tester);
    final married = await milestoneTitled(tester, 'James Reed and');
    await tester.pumpWidget(
      _app(
        PlanningPage(
          database: database,
          kind: RecordKind.occasions,
          title: 'Occasions',
          icon: Icons.event_outlined,
          tint: Colors.white,
          openOccasionId: married.id,
        ),
      ),
    );
    await shoot(tester, '5-milestone-plan');
  });

  testWidgets('occasions list', (tester) async {
    await setUpData(tester);
    await tester.pumpWidget(
      _app(
        PlanningPage(
          database: database,
          kind: RecordKind.occasions,
          title: 'Occasions',
          icon: Icons.event_outlined,
          tint: Colors.white,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shoot(tester, '6-occasions');
  });

  testWidgets('notifications', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final today = DateTime.now();
    DateTime inDays(int days) =>
        DateTime(today.year, today.month, today.day + days);
    Map<String, String> fields(
      String phrase,
      String starter,
      DateTime next,
      int yearsAgo, {
      String who = 'person',
      String? other,
      bool gentle = false,
    }) => {
      'milestone': 'yes',
      'person': 'Milo',
      'who': who,
      'withPerson': ?other,
      'phrase': phrase,
      'starter': starter,
      'since': dateValue(
        DateTime(
          yearsAgo == 0 ? 1900 : next.year - yearsAgo,
          next.month,
          next.day,
        ),
      ),
      if (gentle) 'tone': 'gentle',
    };
    (ReminderMessage, List<String>) item(
      Map<String, String> fields,
      DateTime due,
      int days, {
      OccasionProgressLike? progress,
    }) {
      final message = reminderMessage(
        kind: RecordKind.occasions,
        name: milestoneSentence(fields),
        daysToGo: days,
        seed: 1,
        progress: progress,
        milestone: milestoneWords(fields, due),
      );
      return (
        message,
        [
          for (final (_, label) in reminderButtons(
            RecordKind.occasions,
            days,
            gentle: milestoneGentle(fields),
          ))
            label,
        ],
      );
    }

    final grad = inDays(4);
    final wedding = inDays(3);
    final met = inDays(14);
    final loss = inDays(0);
    await tester.pumpWidget(
      _app(
        _NotificationMock(
          items: [
            item(fields('graduated uni', 'graduated', grad, 1), grad, 4),
            item(
              fields(
                'got married',
                'married',
                wedding,
                5,
                who: 'with',
                other: 'Sam',
              ),
              wedding,
              3,
              progress: (total: 3, left: 2, gifts: 1, bought: 0),
            ),
            item(fields('met', 'friends', met, 0, who: 'you'), met, 14),
            item(
              fields('lost Grandad', 'remembering', loss, 2, gentle: true),
              loss,
              0,
            ),
          ],
        ),
      ),
    );
    await shoot(tester, '7-reminders');
  });

  testWidgets('settings', (tester) async {
    await setUpData(tester);
    await tester.pumpWidget(
      _app(OccasionSettingsPage(reminderPreferences: database)),
    );
    await shoot(tester, '8-occasion-settings');
  });
}

typedef OccasionProgressLike = ({int total, int left, int gifts, int bought});
