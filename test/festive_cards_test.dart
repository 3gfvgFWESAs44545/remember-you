import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/festive_art.dart';
import 'package:remember_you/app/festive_drawings.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/occasions/occasion_art.dart';
import 'package:remember_you/features/people/birthday_settings_page.dart';

final today = DateUtils.dateOnly(DateTime.now());

Map<String, String> occasion(String title, {int days = 5}) => {
  'title': title,
  'date': dateValue(DateUtils.addDaysToDate(today, days)),
  'recurrence': 'Yearly',
};

/// Someone who reaches [age] in [days] days.
Map<String, String> birthday(String name, int? age, {int days = 5}) {
  final due = DateUtils.addDaysToDate(today, days);
  final born = age == null ? 1900 : due.year - age;
  return {'title': name, 'date': dateValue(DateTime(born, due.month, due.day))};
}

final decoration = find.byType(FestiveDecoration);
final icon = find.byType(FestiveIconTile);

FestiveDecoration shown(WidgetTester tester) => tester.widget(decoration);
String iconShown(WidgetTester tester) =>
    tester.widget<FestiveIconTile>(icon).name;

Future<void> openHome(
  WidgetTester tester,
  List<(RecordKind, Map<String, String>)> records, {
  bool ages = true,
  bool still = false,
  double width = 390,
  double text = 1,
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1400);
  addTearDown(tester.view.reset);
  final database = AppDatabase.withExecutor(NativeDatabase.memory());
  addTearDown(database.close);
  await tester.runAsync(() async {
    await database.initialize();
    if (!ages) await database.writeSetting(birthdaysShowAgeKey, 'no');
    for (final (kind, fields) in records) {
      await database.saveRecord(kind, fields);
    }
  });
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 1400),
          disableAnimations: still,
          textScaler: TextScaler.linear(text),
        ),
        child: HomePage(database: database),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

void main() {
  // The real letter widths, so titles are as long as they are on a phone.
  setUpAll(() async {
    final font = FontLoader(appFont);
    for (final weight in [400, 500, 600, 700, 800]) {
      final file = File('assets/fonts/PlusJakartaSans-$weight.ttf');
      font.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
    await font.load();
  });

  test('every built-in occasion has a drawing of its own', () {
    final decorations = <String>{};
    for (final preset in OccasionPreset.values) {
      // Both Mother's Days share one.
      if (preset == OccasionPreset.usMothersDay) continue;
      final key = OccasionArt.forTitle(preset.title).iconKey;
      final look = FestiveLook.of(key);
      expect(look.icon, key, reason: preset.title);
      expect(decorations.add(look.decoration), isTrue, reason: preset.title);
      expect(festiveIcons, contains(look.icon));
      expect(festiveDecorations, contains(look.decoration));
    }
    expect(decorations, isNot(contains('occasion-other')));
  });

  test('gold numbers are for the big birthdays', () {
    expect(
      [
        for (var age = 0; age <= 120; age++)
          if (isBigBirthday(age)) age,
      ],
      [1, 13, 16, 18, 21, 30, 40, 50, 60, 70, 80, 90, 100],
    );
    expect(FestiveLook.of('birthday', age: 60).number, 60);
    expect(FestiveLook.of('birthday', age: 57).number, isNull);
    expect(FestiveLook.of('birthday').number, isNull);
    expect(FestiveLook.of('anniversary', age: 60).number, isNull);
  });

  testWidgets('the Next up card is dressed for Christmas', (tester) async {
    await openHome(tester, [(RecordKind.occasions, occasion('Christmas'))]);
    expect(find.text('NEXT UP · IN 5 DAYS'), findsOneWidget);
    expect(iconShown(tester), 'christmas');
    expect(shown(tester).look.decoration, 'christmas');
    expect(shown(tester).lit, isFalse);
  });

  testWidgets('an occasion you add yourself gets bunting', (tester) async {
    await openHome(tester, [(RecordKind.occasions, occasion('Street party'))]);
    expect(iconShown(tester), 'occasion-other');
    expect(shown(tester).look.decoration, 'occasion-other');
  });

  testWidgets('the decoration stays up on the day', (tester) async {
    await openHome(tester, [
      (RecordKind.occasions, occasion('Halloween', days: 0)),
    ]);
    expect(find.text('It’s happening right now!'), findsOneWidget);
    expect(shown(tester).look.decoration, 'halloween');
    expect(shown(tester).lit, isTrue);
  });

  testWidgets('a big birthday gets its number', (tester) async {
    await openHome(tester, [(RecordKind.people, birthday('Emma', 60))]);
    expect(find.text('Emma turns 60'), findsOneWidget);
    expect(shown(tester).look.number, 60);
  });

  testWidgets('other birthdays get plain balloons', (tester) async {
    await openHome(tester, [(RecordKind.people, birthday('Emma', 57))]);
    expect(shown(tester).look.decoration, 'birthday');
  });

  testWidgets('an age that is hidden or unknown is never given away', (
    tester,
  ) async {
    await openHome(tester, [
      (RecordKind.people, birthday('Emma', 60)),
    ], ages: false);
    expect(find.text("Emma's birthday"), findsOneWidget);
    expect(shown(tester).look.number, isNull);
    await tester.pumpWidget(const SizedBox());
    await openHome(tester, [(RecordKind.people, birthday('Emma', null))]);
    expect(find.text("Emma's birthday"), findsOneWidget);
    expect(shown(tester).look.number, isNull);
  });

  testWidgets('Life Admin and remembering someone stay plain', (tester) async {
    await openHome(tester, [(RecordKind.renewals, occasion('MOT'))]);
    expect(find.text('MOT'), findsOneWidget);
    expect(decoration, findsNothing);
    expect(icon, findsNothing);
    await tester.pumpWidget(const SizedBox());
    final due = DateUtils.addDaysToDate(today, 5);
    await openHome(tester, [
      (
        RecordKind.occasions,
        {
          'milestone': 'yes',
          'person': 'Milo',
          'who': 'person',
          'phrase': 'lost Grandad',
          'starter': 'remembering',
          'tone': 'gentle',
          'since': dateValue(DateTime(2020, due.month, due.day)),
          'date': dateValue(due),
          'recurrence': 'Yearly',
        },
      ),
    ]);
    expect(find.text('NEXT UP · IN 5 DAYS'), findsOneWidget);
    expect(decoration, findsNothing);
    expect(icon, findsNothing);
  });

  testWidgets('turning festive cards off brings the plain card back', (
    tester,
  ) async {
    addTearDown(() => festiveCards.value = true);
    await openHome(tester, [
      (
        RecordKind.occasions,
        {
          ...occasion('Christmas'),
          'tasks': '[{"title":"Send cards","done":true}]',
        },
      ),
    ]);
    expect(decoration, findsOneWidget);
    expect(find.byType(CandyStripes), findsOneWidget);
    // Home changes straight away, without being opened again.
    festiveCards.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Christmas'), findsOneWidget);
    expect(decoration, findsNothing);
    expect(icon, findsNothing);
    expect(find.byType(CandyStripes), findsNothing);
    expect(find.byType(OccasionArtwork), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('NEXT UP · IN 5 DAYS')).style!.color,
      AreaColour.occasions.foreground,
    );
  });

  testWidgets('a long title fades the drawing behind it', (tester) async {
    await openHome(tester, [(RecordKind.people, birthday('Emma', 34))]);
    expect(shown(tester).crowded, isFalse);
    await tester.pumpWidget(const SizedBox());
    await openHome(tester, [
      (RecordKind.people, birthday('Alexandra Featherstone', 34)),
    ]);
    expect(shown(tester).crowded, isTrue);
  });

  testWidgets('it plays for a moment, then rests', (tester) async {
    await openHome(tester, [
      (RecordKind.occasions, occasion('Christmas')),
    ], settle: false);
    for (var i = 0; i < 20 && decoration.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('it keeps still when the phone asks for less movement', (
    tester,
  ) async {
    await openHome(tester, [
      (RecordKind.occasions, occasion('Christmas')),
    ], still: true);
    final painter =
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: decoration,
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as FestivePainter;
    expect(painter.play.value, 0);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('it fits large text, small phones and tablets', (tester) async {
    for (final (width, text) in [(320.0, 2.0), (390.0, 1.6), (900.0, 1.0)]) {
      await openHome(
        tester,
        [(RecordKind.people, birthday('Emma Reed', 60))],
        width: width,
        text: text,
      );
      expect(tester.takeException(), isNull);
      expect(shown(tester).look.number, 60);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
