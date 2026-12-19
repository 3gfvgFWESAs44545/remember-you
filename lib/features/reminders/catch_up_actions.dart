import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../data/app_database.dart';
import '../../data/keep_in_touch.dart';
import '../../log_error.dart';
import 'reminder_messages.dart';
import 'reminder_notifications.dart';

/// The buttons on a reminder to catch up with someone.
enum CatchUpAction {
  done('catchUpDone', 'Already done'),
  tomorrow('catchUpTomorrow', 'Tomorrow'),
  nextWeek('catchUpNextWeek', 'Next week');

  const CatchUpAction(this.id, this.label);

  /// Sent back by the phone when the button is tapped.
  final String id;
  final String label;

  static CatchUpAction? fromId(String? id) =>
      values.where((action) => action.id == id).firstOrNull;
}

/// Does what a catch-up button asks: logs a catch-up today, or puts the
/// reminder off until tomorrow or next week. Returns a short note saying what
/// happened, or null when you no longer keep in touch with [personId].
Future<ReminderMessage?> applyCatchUpAction(
  AppDatabase database,
  int personId,
  CatchUpAction action,
  DateTime now,
) async {
  final keep = (await database.loadKeepInTouch())[personId];
  if (keep == null) return null;
  final person = (await database.loadRecords(
    RecordKind.people,
  )).where((record) => record.id == personId).firstOrNull;
  final name = firstName(
    person?.fields['title'] ?? keep.record.fields['title'] ?? '',
  );
  final today = DateTime(now.year, now.month, now.day);
  switch (action) {
    case CatchUpAction.done:
      // Log it as the first way that counts, so the gap starts again.
      final how = CatchUpWay.values.firstWhere(keep.counts.contains);
      await database.logCatchUp(personId, today, how, '');
      return (
        title: '🎉 Nice one! Catch-up logged',
        body:
            'Your catch-up with $name is saved. '
            'Next nudge in ${catchUpGapLabel(keep.gapDays)}.',
      );
    case CatchUpAction.tomorrow:
      await database.snoozeCatchUp(
        personId,
        DateTime(today.year, today.month, today.day + 1),
      );
      return (
        title: '😴 Tomorrow it is',
        body: 'I’ll nudge you about $name again tomorrow.',
      );
    case CatchUpAction.nextWeek:
      await database.snoozeCatchUp(
        personId,
        DateTime(today.year, today.month, today.day + 7),
      );
      return (
        title: '👍 Next week it is',
        body: 'I’ll check back about $name next week.',
      );
  }
}

/// Runs when a catch-up button is tapped, without opening the app. The phone
/// starts a background copy of the app for it, so this opens the databases
/// itself, makes the change, then updates the reminders as the app would.
@pragma('vm:entry-point')
Future<void> handleCatchUpButton(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  final action = CatchUpAction.fromId(response.actionId);
  final link = decodeReminderLink(response.payload);
  if (action == null ||
      link == null ||
      link.kind != RecordKind.catchUp ||
      link.recordId <= 0) {
    return;
  }
  final opened = <AppDatabase>[];
  Future<AppDatabase> open(AppDatabase database) async {
    opened.add(database);
    await database.initialize();
    return database;
  }

  try {
    final personal = await open(AppDatabase());
    final active = await personal.readSetting('activeHousehold') ?? '';
    final current = active.isEmpty
        ? personal
        : await open(AppDatabase.household(active));
    final target = switch (link.workspace) {
      'personal' => personal,
      final workspace when workspace == active => current,
      final workspace => await open(AppDatabase.household(workspace)),
    };
    final result = await _retry(
      () => applyCatchUpAction(target, link.recordId, action, DateTime.now()),
    );
    final notifications = ReminderNotifications(
      current,
      settingsDatabase: personal,
      workspaceId: active.isEmpty ? 'personal' : active,
    );
    await notifications.refresh();
    if (result != null) {
      await notifications.showCatchUpNote(link.recordId, result);
    }
  } catch (error, stack) {
    logError(error, stack, 'catch-up button');
  } finally {
    for (final database in opened.reversed) {
      await database.close();
    }
  }
}

/// The app may be writing at the same moment, so try a couple more times.
Future<T> _retry<T>(Future<T> Function() action) async {
  for (var attempt = 1; ; attempt++) {
    try {
      return await action();
    } catch (_) {
      if (attempt == 3) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
    }
  }
}
