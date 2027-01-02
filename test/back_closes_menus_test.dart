import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/features/home/home_page.dart';

/// Swipes back from the edge of the screen, as a phone on Android 14 or later
/// reports it.
Future<void> swipeBack(WidgetTester tester) async {
  Future<void> send(String method, [Object? arguments]) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(method, arguments),
        ),
        (_) {},
      );
  Map<String, Object?> at(double progress) => {
    'touchOffset': <double>[5 + progress * 100, 300],
    'progress': progress,
    'swipeEdge': 0,
  };
  await send('startBackGesture', at(0));
  await tester.pump();
  await send('updateBackGestureProgress', at(.4));
  await tester.pump();
  await send('commitBackGesture');
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, back) in [
    (
      'pressing back',
      (WidgetTester tester) async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      },
    ),
    ('swiping back', swipeBack),
  ]) {
    testWidgets('$name closes an open menu before it leaves the page', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        await database.writeOptionalLists(AppList.optional.toSet());
      });
      await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      final page = find.text('Bottom bar');
      expect(page, findsOneWidget);
      await tester.tap(find.byTooltip('Jot something down'));
      await tester.pumpAndSettle();
      expect(find.text('What are you adding?'), findsOneWidget);

      await back(tester);
      expect(find.text('What are you adding?'), findsNothing);
      expect(page, findsOneWidget);

      await back(tester);
      expect(page, findsNothing);
      expect(find.text('Settings'), findsOneWidget);
    }, variant: const TargetPlatformVariant({TargetPlatform.android}));
  }
}
