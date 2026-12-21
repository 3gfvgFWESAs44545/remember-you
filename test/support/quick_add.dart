import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/app/quick_add.dart';

/// Does what the bottom bar's + does on the screen showing, without the bar.
Future<void> quickAdd(WidgetTester tester, String what) async {
  final target = QuickAdd.current!;
  final action = switch (what) {
    'gift' => target.onGift,
    'task' => target.onTask,
    _ => target.onPrimary,
  };
  unawaited(action!());
  await tester.pumpAndSettle();
}
