import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/date_style.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/features/home/home_page.dart';

const happening = 'It’s happening right now!';
final today = DateUtils.dateOnly(DateTime.now());

Map<String, String> occasion(String title, {int days = 0}) => {
  'title': title,
  'date': dateValue(DateUtils.addDaysToDate(today, days)),
  'recurrence': 'Yearly',
};

Map<String, String> birthday(String name) => {
  'title': name,
  'date': dateValue(DateTime(1988, today.month, today.day)),
};

Map<String, String> remembering() => {
  'milestone': 'yes',
  'person': 'Milo',
  'who': 'person',
  'phrase': 'lost Grandad',
  'starter': 'remembering',
  'tone': 'gentle',
  'since': dateValue(DateTime(2020, today.month, today.day)),
  'date': dateValue(today),
  'recurrence': 'Yearly',
};

Finder card(int index) =>
    find.byKey(ValueKey(index == 0 ? 'home-next-up' : 'home-next-up-$index'));

Finder inCard(int index, String text) =>
    find.descendant(of: card(index), matching: find.text(text));

Color? fillOf(WidgetTester tester, int index) =>
    (tester.widget<Container>(card(index)).decoration as BoxDecoration).color;

Future<void> openHome(
  WidgetTester tester,
  List<(RecordKind, Map<String, String>)> records,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 1400);
  addTearDown(tester.view.reset);
  final database = AppDatabase.withExecutor(NativeDatabase.memory());
  addTearDown(database.close);
  await tester.runAsync(() async {
    await database.initialize();
    for (final (kind, fields) in records) {
      await database.saveRecord(kind, fields);
    }
  });
  await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an occasion lights up on the day', (tester) async {
    await openHome(tester, [
      (RecordKind.occasions, occasion('Street party')),
      (RecordKind.occasions, occasion('Family lunch', days: 9)),
    ]);
    expect(inCard(0, happening), findsOneWidget);
    expect(inCard(0, 'Street party'), findsOneWidget);
    expect(fillOf(tester, 0), AreaColour.occasions.fill);
    expect(card(1), findsNothing);
    expect(find.textContaining('NEXT UP'), findsNothing);
    // The next one waits under Coming up.
    expect(find.text('Family lunch'), findsOneWidget);
  });

  testWidgets('everything on one day gets a lit card of its own', (
    tester,
  ) async {
    await openHome(tester, [
      (RecordKind.occasions, occasion('Street party')),
      (RecordKind.occasions, occasion('Leaving do')),
      (RecordKind.people, birthday('Emma Reed')),
      (RecordKind.occasions, occasion('Family lunch', days: 9)),
    ]);
    expect(find.text(happening), findsNWidgets(3));
    expect(card(2), findsOneWidget);
    expect(card(3), findsNothing);
    // Each is shown once, so none is repeated under Coming up.
    for (final title in ['Street party', 'Leaving do']) {
      expect(find.text(title), findsOneWidget);
    }
    final emma = find.textContaining('Emma Reed turns');
    expect(emma, findsOneWidget);
    expect(
      [for (var index = 0; index < 3; index++) fillOf(tester, index)],
      unorderedEquals([
        AreaColour.occasions.fill,
        AreaColour.occasions.fill,
        AreaColour.birthdays.fill,
      ]),
    );
    // Every card opens its own plan.
    await tester.tap(emma);
    await tester.pumpAndSettle();
    expect(find.text('Birthday plan'), findsOneWidget);
  });

  testWidgets('today comes before Life Admin that is overdue', (tester) async {
    await openHome(tester, [
      (RecordKind.renewals, occasion('MOT', days: -2)),
      (RecordKind.occasions, occasion('Street party')),
    ]);
    expect(inCard(0, 'Street party'), findsOneWidget);
    expect(inCard(0, happening), findsOneWidget);
    expect(
      find.textContaining('MOT is overdue', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('the top card says the date as well as the countdown', (
    tester,
  ) async {
    final due = DateUtils.addDaysToDate(today, 9);
    await openHome(tester, [
      (RecordKind.occasions, occasion('Family lunch', days: 9)),
    ]);
    expect(inCard(0, 'NEXT UP · IN 9 DAYS'), findsOneWidget);
    expect(inCard(0, shortDayDate(due)), findsOneWidget);
  });

  testWidgets('an overdue top card says the date the American way', (
    tester,
  ) async {
    addTearDown(() => americanDates.value = false);
    americanDates.value = true;
    await openHome(tester, [(RecordKind.renewals, occasion('MOT', days: -2))]);
    expect(inCard(0, 'NEXT UP · 2 DAYS OVERDUE'), findsOneWidget);
    expect(
      inCard(0, shortDayDate(DateUtils.addDaysToDate(today, -2))),
      findsOneWidget,
    );
  });

  testWidgets('the top card leaves the date out on the day', (tester) async {
    await openHome(tester, [
      (RecordKind.occasions, occasion('Street party')),
      (RecordKind.renewals, occasion('MOT')),
    ]);
    expect(card(0), findsOneWidget);
    for (var index = 0; index < 2; index++) {
      expect(inCard(index, shortDayDate(today)), findsNothing);
    }
  });

  testWidgets('Life Admin due today stays quiet', (tester) async {
    await openHome(tester, [(RecordKind.renewals, occasion('MOT'))]);
    expect(inCard(0, 'DUE TODAY'), findsOneWidget);
    expect(find.text(happening), findsNothing);
    expect(fillOf(tester, 0), porcelain);
  });

  testWidgets('remembering someone stays quiet beside a birthday', (
    tester,
  ) async {
    await openHome(tester, [
      (RecordKind.occasions, remembering()),
      (RecordKind.people, birthday('Emma Reed')),
    ]);
    expect(find.text(happening), findsOneWidget);
    expect(find.text('TODAY'), findsOneWidget);
    expect([
      fillOf(tester, 0),
      fillOf(tester, 1),
    ], unorderedEquals([porcelain, AreaColour.birthdays.fill]));
  });
}
