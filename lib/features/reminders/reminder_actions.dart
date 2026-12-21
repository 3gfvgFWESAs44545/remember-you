import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../data/milestones.dart';
import '../../data/app_database.dart';
import '../../data/keep_in_touch.dart';
import '../../data/occasion_plans.dart';
import '../../data/occasion_calendar.dart';
import '../../data/reminder_snooze.dart';
import '../../data/task_repeat.dart';
import '../../log_error.dart';
import 'reminder_messages.dart';
import 'reminder_notifications.dart';

/// The buttons on a reminder: one to say it's done, and ways to put it off.
enum ReminderAction {
  /// Ticks a task off, or logs a catch-up today.
  done('reminderDone'),

  /// Stops the reminders for this birthday or occasion's plan this time.
  sorted('reminderSorted'),

  /// Opens the app on a Life Admin item to record the renewal.
  renew('reminderRenew'),
  later('reminderLater'),
  tomorrow('reminderTomorrow'),
  dayBefore('reminderDayBefore'),
  nextWeek('reminderNextWeek');

  const ReminderAction(this.id);

  /// Sent back by the phone when the button is tapped.
  final String id;

  static ReminderAction? fromId(String? id) =>
      values.where((action) => action.id == id).firstOrNull;

  bool get snoozes => switch (this) {
    later || tomorrow || dayBefore || nextWeek => true,
    _ => false,
  };
}

/// How long you can put a reminder off, given [daysLeft] until the date it's
/// about: further off gives "Next week", close gives "In 3 hours". A snooze
/// never goes past the day itself.
List<ReminderAction> snoozeChoices(RecordKind kind, int daysLeft) {
  if (kind == RecordKind.catchUp || kind == RecordKind.tasks) {
    return const [ReminderAction.tomorrow, ReminderAction.nextWeek];
  }
  return switch (daysLeft) {
    >= 8 => const [ReminderAction.tomorrow, ReminderAction.nextWeek],
    >= 3 => const [ReminderAction.tomorrow, ReminderAction.dayBefore],
    2 => const [ReminderAction.later, ReminderAction.tomorrow],
    _ => const [ReminderAction.later],
  };
}

/// The buttons on a reminder, with their labels, in order.
/// A [gentle] milestone, such as remembering someone, says Done in place of
/// All sorted.
List<(ReminderAction, String)> reminderButtons(
  RecordKind kind,
  int daysLeft, {
  bool gentle = false,
}) {
  final (ReminderAction, String)? finish = switch (kind) {
    RecordKind.catchUp => (ReminderAction.done, 'Already done'),
    RecordKind.tasks => (ReminderAction.done, 'Done'),
    RecordKind.occasions when gentle => (ReminderAction.sorted, 'Done'),
    RecordKind.people ||
    RecordKind.occasions => (ReminderAction.sorted, 'All sorted'),
    RecordKind.renewals => (ReminderAction.renew, 'Record renewal'),
    _ => null,
  };
  return [
    ?finish,
    for (final snooze in snoozeChoices(kind, daysLeft))
      (snooze, snoozeLabel(snooze)),
  ];
}

String snoozeLabel(ReminderAction action) => switch (action) {
  ReminderAction.later => 'In 3 hours',
  ReminderAction.tomorrow => 'Tomorrow',
  ReminderAction.dayBefore => 'Day before',
  ReminderAction.nextWeek => 'Next week',
  _ => '',
};

/// When a snooze brings the reminder back. [due] is the day it's about.
DateTime snoozeTime(
  ReminderAction action,
  DateTime now, {
  DateTime? due,
  int hour = 9,
}) => switch (action) {
  ReminderAction.later => now.add(const Duration(hours: 3)),
  ReminderAction.nextWeek => DateTime(now.year, now.month, now.day + 7, hour),
  ReminderAction.dayBefore when due != null => DateTime(
    due.year,
    due.month,
    due.day - 1,
    hour,
  ),
  _ => DateTime(now.year, now.month, now.day + 1, hour),
};

String _snoozePhrase(ReminderAction action) => switch (action) {
  ReminderAction.later => 'in 3 hours',
  ReminderAction.dayBefore => 'the day before',
  ReminderAction.nextWeek => 'next week',
  _ => 'tomorrow',
};

String _snoozeTitle(ReminderAction action) => switch (action) {
  ReminderAction.later => '👌 Back in 3 hours',
  ReminderAction.dayBefore => '📌 Day before it is',
  ReminderAction.nextWeek => '👍 Next week it is',
  _ => '😴 Tomorrow it is',
};

/// Does what a reminder button asks for the record in [link], and returns a
/// short note saying what happened, or null when there's nothing to do.
Future<ReminderMessage?> applyReminderAction(
  AppDatabase database,
  ReminderLink link,
  ReminderAction action,
  DateTime now,
) async {
  if (link.kind == RecordKind.catchUp) {
    return applyCatchUpAction(database, link.recordId, action, now);
  }
  final record = (await database.loadRecords(
    link.kind,
  )).where((record) => record.id == link.recordId).firstOrNull;
  if (record == null || record.fields['complete'] == 'yes') return null;
  final fields = record.fields;
  final name = fields['title'] ?? '';
  final today = DateTime(now.year, now.month, now.day);
  final milestone = link.kind == RecordKind.occasions && isMilestone(fields);
  final due = link.kind == RecordKind.people
      ? birthdayPlanDate(record, today)
      : milestone
      ? nextMilestoneDate(fields, today)
      : DateTime.tryParse(fields['date'] ?? '');
  if (action == ReminderAction.done && link.kind == RecordKind.tasks) {
    await completeTask(
      database,
      record,
      repeatFromDone: await database.readSetting(tasksRepeatFromKey) == 'done',
      now: now,
    );
    return (title: '✅ Ticked off', body: '“$name” is done. Nice work!');
  }
  if (action == ReminderAction.sorted && due != null) {
    await database.saveRecord(
      link.kind,
      {...fields, remindersSortedForField: dateValue(due)}
        ..remove(remindAgainField),
      id: record.id,
      expected: fields,
    );
    if (milestone && milestoneGentle(fields)) {
      return (
        title: 'Done',
        body: 'No more reminders about “$name” this year.',
      );
    }
    final what = link.kind == RecordKind.people ? '$name’s birthday' : name;
    return (
      title: '🎉 All sorted',
      body: 'No more reminders about $what this time.',
    );
  }
  if (!action.snoozes) return null;
  // Kept with the date it's about, so it's forgotten if the date changes.
  final about = due ?? today;
  final at = snoozeTime(action, now, due: due);
  await database.saveRecord(
    link.kind,
    {...fields, remindAgainField: remindAgainValue(at, about)},
    id: record.id,
    expected: fields,
  );
  return (
    title: _snoozeTitle(action),
    body: 'I’ll remind you about “$name” ${_snoozePhrase(action)}.',
  );
}

/// Does what a catch-up button asks: logs a catch-up today, or puts the
/// reminder off until tomorrow or next week. Returns null when you no longer
/// keep in touch with [personId].
Future<ReminderMessage?> applyCatchUpAction(
  AppDatabase database,
  int personId,
  ReminderAction action,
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
    case ReminderAction.done:
      // Log it as the first way that counts, so the gap starts again.
      final how = CatchUpWay.values.firstWhere(keep.counts.contains);
      await database.logCatchUp(personId, today, how, '');
      return (
        title: '🎉 Nice one! Catch-up logged',
        body:
            'Your catch-up with $name is saved. '
            'Next nudge in ${catchUpGapLabel(keep.gapDays)}.',
      );
    case ReminderAction.tomorrow || ReminderAction.nextWeek:
      final days = action == ReminderAction.tomorrow ? 1 : 7;
      await database.snoozeCatchUp(
        personId,
        DateTime(today.year, today.month, today.day + days),
      );
      return (
        title: _snoozeTitle(action),
        body: action == ReminderAction.tomorrow
            ? 'I’ll nudge you about $name again tomorrow.'
            : 'I’ll check back about $name next week.',
      );
    default:
      return null;
  }
}

/// Runs when a reminder button is tapped, without opening the app. The phone
/// starts a background copy of the app for it, so this opens the databases
/// itself, makes the change, then updates the reminders as the app would.
@pragma('vm:entry-point')
Future<void> handleReminderButton(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  final action = ReminderAction.fromId(response.actionId);
  final link = decodeReminderLink(response.payload);
  if (action == null || link == null || link.recordId <= 0) return;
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
      () => applyReminderAction(target, link, action, DateTime.now()),
    );
    final notifications = ReminderNotifications(
      current,
      settingsDatabase: personal,
      workspaceId: active.isEmpty ? 'personal' : active,
    );
    await notifications.refresh();
    if (result != null) {
      await notifications.showActionNote(link, result);
    }
  } catch (error, stack) {
    logError(error, stack, 'reminder button');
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
