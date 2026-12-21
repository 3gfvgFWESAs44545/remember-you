import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/workspace_setup.dart';
import 'package:remember_you/features/onboarding/setup_page.dart';

void main() {
  testWidgets('short screens can finish setup and reset each step to the top', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var finished = false;
    await tester.pumpWidget(
      MaterialApp(
        home: SetupPage(
          onFinish: (_, _, _) async => finished = true,
          onJoinHousehold: (_) async {},
        ),
      ),
    );
    for (final label in [
      'Get started',
      'No, set up on my own',
      'Next',
      'Next',
      'Next',
      'Next',
      'Go to my home',
    ]) {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(button.hitTestable(), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      if (label == 'Go to my home') break;
      expect(
        tester
            .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
            .controller!
            .offset,
        0,
      );
    }
    expect(finished, isTrue);
  });
  testWidgets('personal setup suggests occasions by country and can skip', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    WorkspaceSetup? finished;
    await tester.pumpWidget(
      MaterialApp(
        home: SetupPage(
          onFinish: (setup, _, _) async => finished = setup,
          onJoinHousehold: (_) async {},
        ),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Get started'));
    await tap(find.text('No, set up on my own'));
    expect(find.text('Which occasions should\nwe remind you about?'), findsOne);
    expect(find.text('Mother’s Day'), findsOne);
    await tap(find.text('US'));
    expect(find.text('Thanksgiving'), findsOne);
    expect(find.text('Mother’s Day (US)'), findsOne);
    await tap(find.text('Next'));

    await tester.enterText(find.byType(TextField), 'Mum');
    await tap(find.text('Next'));

    expect(find.text('Car insurance'), findsOne);
    expect(find.text('MOT'), findsNothing);
    await tap(find.byKey(const ValueKey('skip-step')));

    expect(find.text('Shopping list'), findsOne);
    await tap(find.text('Next'));
    expect(find.byKey(const ValueKey('household-nudge')), findsOne);
    await tap(find.text('Go to my home'));

    expect(finished!.people.single.name, 'Mum');
    expect(finished!.presets, SetupRegion.us.recommended.toSet());
    expect(finished!.lifeAdmin, isEmpty);
  });

  test('US Mother’s Day is the second Sunday of May', () {
    expect(OccasionPreset.usMothersDay.inYear(2026), DateTime(2026, 5, 10));
    expect(OccasionPreset.usMothersDay.inYear(2027), DateTime(2027, 5, 9));
    expect(OccasionPreset.usMothersDay.inYear(2033), DateTime(2033, 5, 8));
  });

  test('household setup seeds a shareable plan only once', () async {
    final household = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: true,
    );
    addTearDown(household.close);
    await household.initialize();
    final setup = (
      people: <SetupPerson>[(name: 'Avery', birthday: DateTime(1993, 4, 19))],
      presets: {OccasionPreset.christmas},
      anniversary: DateTime(2027, 8, 9),
      tools: (shopping: true, lifeAdmin: false),
      lifeAdmin: {'Passport expiry': DateTime(2030, 3, 1)},
    );

    await finishWorkspaceSetup(household, setup);
    await finishWorkspaceSetup(household, setup);

    expect(await household.readSetting('mode'), 'household');
    expect(await household.readExtraTools(), setup.tools);
    final shared = await household.loadSharedHousehold();
    expect(
      shared.map((entry) => entry.fields?['title']),
      unorderedEquals(['Avery', 'Christmas', 'Our Anniversary']),
    );
    // Life Admin stays private until someone shares it.
    final passport = (await household.loadRecords(
      RecordKind.renewals,
    )).single.fields;
    expect(passport['title'], 'Passport expiry');
    expect(passport['date'], '2030-03-01');
    expect(passport['recurrence'], 'One-off');
    expect(
      shared.singleWhere((entry) => entry.kind == 'people').fields?['date'],
      '1993-04-19',
    );
  });

  test(
    'household setup preserves planning records already on the device',
    () async {
      final household = AppDatabase.withExecutor(
        NativeDatabase.memory(),
        isHousehold: true,
      );
      addTearDown(household.close);
      await household.initialize();
      await household.saveRecord(RecordKind.people, {'title': 'Alex'});
      await household.writeExtraTools((shopping: false, lifeAdmin: true));

      await finishWorkspaceSetup(household, (
        people: [(name: 'Avery', birthday: null)],
        presets: {OccasionPreset.christmas},
        anniversary: null,
        tools: allExtraTools,
        lifeAdmin: const {},
      ));

      expect(
        (await household.loadRecords(RecordKind.people)).single.fields['title'],
        'Alex',
      );
      expect(await household.loadRecords(RecordKind.occasions), isEmpty);
      expect(await household.readExtraTools(), (
        shopping: false,
        lifeAdmin: true,
      ));
    },
  );
}
