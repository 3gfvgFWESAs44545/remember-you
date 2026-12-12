import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../../data/shopping_database.dart';
import '../../data/keep_in_touch.dart';
import '../../data/optional_list_dates.dart';
import 'birthday_dates.dart';
import 'occasion_plan_page.dart';
import 'reminder_rules.dart';

List<timezone.TZDateTime> stagedReminderTimes(
  RecordKind kind,
  Map<String, String> fields,
  timezone.TZDateTime now,
  List<int> stages, {
  bool planComplete = false,
}) {
  final date = DateTime.tryParse(fields['date'] ?? '');
  if (date == null || fields['complete'] == 'yes' || stages.isEmpty) return [];
  List<timezone.TZDateTime> futureStages(DateTime due) => [
    for (final lead in stages)
      timezone.TZDateTime(now.location, due.year, due.month, due.day - lead, 9),
  ].where((at) => at.isAfter(now)).toList()..sort();

  if (kind != RecordKind.people) {
    return planComplete ? [] : futureStages(date);
  }
  final birthday = nextBirthday(date, now);
  final stagesThisYear = planComplete
      ? <timezone.TZDateTime>[]
      : futureStages(birthday);
  if (stagesThisYear.isNotEmpty) return stagesThisYear;
  return futureStages(
    nextBirthday(
      date,
      DateTime(birthday.year, birthday.month, birthday.day + 1),
    ),
  );
}

bool reminderPlanComplete(
  RecordKind kind,
  HouseholdRecord record,
  List<HouseholdRecord> gifts,
  DateTime today,
) {
  final birthday = kind == RecordKind.people
      ? birthdayPlanDate(record, today)
      : null;
  final tasks = switch (kind) {
    RecordKind.people when birthday != null => readBirthdayTasks(
      record,
      birthday.year,
    ),
    RecordKind.occasions => readOccasionTasks(record.fields['tasks']),
    _ => const <OccasionTask>[],
  };
  final planGifts = gifts.where(
    (gift) => switch (kind) {
      RecordKind.people when birthday != null =>
        plannedBirthdayGiftYear(gift, record.id) == birthday.year,
      RecordKind.occasions => isCurrentOccasionGift(gift, record),
      _ => false,
    },
  );
  final progress = occasionProgress(
    tasks,
    gifts: planGifts.length,
    bought: planGifts.where((gift) => !isGiftOutstanding(gift)).length,
  );
  return progress.total > 0 && progress.left == 0;
}

timezone.TZDateTime? reminderTime(
  RecordKind kind,
  Map<String, String> fields,
  timezone.TZDateTime now,
) {
  final date = DateTime.tryParse(fields['date'] ?? '');
  if (date == null || fields['complete'] == 'yes') return null;
  final zone = now.location;
  timezone.TZDateTime at(DateTime due, int lead) =>
      timezone.TZDateTime(zone, due.year, due.month, due.day - lead, 9);
  if (kind == RecordKind.people) {
    final birthday = nextBirthday(date, now);
    final nextAlert = at(birthday, 14);
    if (nextAlert.isAfter(now)) return nextAlert;
    return at(
      nextBirthday(
        date,
        DateTime(birthday.year, birthday.month, birthday.day + 1),
      ),
      14,
    );
  }
  final lead = int.tryParse((fields['lead'] ?? '').split(' ').first) ?? 0;
  final alert = at(date, lead);
  return alert.isAfter(now) ? alert : null;
}

class ReminderNotifications {
  ReminderNotifications(
    this.database, {
    ShoppingDatabase? settingsDatabase,
    this.workspaceId = "household",
  }) : settingsDatabase = settingsDatabase ?? database;

  final ShoppingDatabase database;
  final ShoppingDatabase settingsDatabase;
  final String workspaceId;
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;
  static final _scheduleUpdates = Expando<Future<void>>();

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _channel = "remember_you_reminders";
  static const _testNotificationId = 2147483647;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channel,
      'Remember You reminders',
      channelDescription: 'Notifications for upcoming occasions and renewals',
      visibility: NotificationVisibility.private,
    ),
  );

  Future<void> _initialize() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('remember_you_notification'),
    );
    await _plugin.initialize(settings: settings);
    timezone_data.initializeTimeZones();
  }

  Future<void> _ensureInitialized() async {
    try {
      await (_initialization ??= _initialize());
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<bool> enabled() async =>
      supported &&
      await settingsDatabase.readSetting('notifications') == 'enabled';

  Future<T> _updateSchedule<T>(Future<T> Function() action) {
    final previous = _scheduleUpdates[settingsDatabase] ?? Future<void>.value();
    final result = previous.then((_) => action());
    _scheduleUpdates[settingsDatabase] = result.then<void>(
      (_) {},
      onError: (Object _) {},
    );
    return result;
  }

  Future<bool> setEnabled(bool value) => _updateSchedule(() async {
    if (!supported) return false;
    await _ensureInitialized();
    if (value) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (await android?.requestNotificationsPermission() != true) return false;
      await settingsDatabase.writeSetting('notifications', 'enabled');
      await _refresh();
    } else {
      await settingsDatabase.writeSetting('notifications', 'disabled');
      await _plugin.cancelAll();
    }
    return true;
  });

  Future<void> refresh() => _updateSchedule(_refresh);

  Future<bool> showTestNotification() => _updateSchedule(() async {
    if (!supported) return false;
    await _ensureInitialized();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (await android?.requestNotificationsPermission() != true) return false;
    await _plugin.show(
      id: _testNotificationId,
      title: 'Remember You test notification',
      body: 'Your phone received a test reminder.',
      notificationDetails: _details,
    );
    return true;
  });

  Future<void> _refresh() async {
    if (!await enabled()) return;
    await _ensureInitialized();
    final zone = timezone.getLocation(
      (await FlutterTimezone.getLocalTimezone()).identifier,
    );
    final now = timezone.TZDateTime.now(zone);
    final upcoming =
        <({int id, String title, timezone.TZDateTime at, RecordKind kind})>[];
    final visibleIds = <int>{};
    final assignments =
        <
          ({
            ShoppingDatabase source,
            int id,
            String marker,
            String login,
            String title,
          })
        >[];
    for (final source in {settingsDatabase, database}) {
      final workspace = source.sharedShopping ? workspaceId : 'personal';
      final gifts = await source.loadRecords(RecordKind.gifts);
      for (final kind in [
        RecordKind.people,
        RecordKind.occasions,
        RecordKind.renewals,
      ]) {
        for (final record in await source.loadRecords(kind)) {
          final fields = record.fields;
          final stages = await reminderStages(settingsDatabase, kind, fields);
          final complete = reminderPlanComplete(kind, record, gifts, now);
          final due = kind == RecordKind.people
              ? birthdayPlanDate(record, now)
              : DateTime.tryParse(fields['date'] ?? '');
          if (due != null && !complete && fields['complete'] != 'yes') {
            for (final days in stages) {
              final at = timezone.TZDateTime(
                zone,
                due.year,
                due.month,
                due.day - days,
                9,
              );
              visibleIds.add(_stageId(workspace, record.id, at));
            }
          }
          for (final at in stagedReminderTimes(
            kind,
            fields,
            now,
            stages,
            planComplete: complete,
          )) {
            upcoming.add((
              id: _stageId(workspace, record.id, at),
              title: fields['title']!,
              at: at,
              kind: kind,
            ));
          }
        }
      }
      final tasks = await source.loadRecords(RecordKind.tasks);
      final taskSettings = <String, String>{
        if (source.sharedShopping && tasks.isNotEmpty)
          for (final setting in await source.loadRecords(RecordKind.settings))
            ...setting.fields,
      };
      final login = taskSettings[householdLoginKey]?.toLowerCase();
      for (final task in tasks) {
        final fields = task.fields;
        final marker = 'taskAssignmentNotice.${task.id}';
        if (!taskReminderApplies(
          fields,
          household: source.sharedShopping,
          login: login,
        )) {
          if (fields['complete'] != 'yes' &&
              login != null &&
              login.isNotEmpty &&
              (taskSettings[marker] ?? '').isNotEmpty) {
            await source.writeSetting(marker, '');
          }
          continue;
        }
        if (source.sharedShopping && login != null) {
          final noticeId = _stageId(
            '$workspace/assigned',
            task.id,
            timezone.TZDateTime(zone, 2000),
          );
          visibleIds.add(noticeId);
          if (taskSettings[marker] != login) {
            assignments.add((
              source: source,
              id: noticeId,
              marker: marker,
              login: login,
              title: fields['title']!,
            ));
          }
        }
        final due = DateTime.tryParse(fields['date'] ?? '');
        if (due == null) continue;
        final at = timezone.TZDateTime(zone, due.year, due.month, due.day, 9);
        final id = _stageId(workspace, task.id, at);
        visibleIds.add(id);
        if (at.isAfter(now)) {
          upcoming.add((
            id: id,
            title: fields['title']!,
            at: at,
            kind: RecordKind.tasks,
          ));
        }
      }
      final keep = await source.loadKeepInTouch();
      final prefs = await loadKeepInTouchPreferences(source);
      if (keep.isNotEmpty && prefs.notify != KeepInTouchNotify.off) {
        final people = {
          for (final person in await source.loadRecords(RecordKind.people))
            person.id: person.fields['title']!,
        };
        timezone.TZDateTime at(DateTime day) =>
            timezone.TZDateTime(zone, day.year, day.month, day.day, prefs.hour);
        final today = DateTime(now.year, now.month, now.day);
        if (prefs.notify == KeepInTouchNotify.weekly) {
          // One round-up on the chosen day, naming everyone due by then.
          var day = today;
          while (day.weekday != prefs.weekday || !at(day).isAfter(now)) {
            day = DateTime(day.year, day.month, day.day + 1);
          }
          final due = [
            for (final entry in keep.entries)
              if (people[entry.key] case final name?)
                if (entry.value.due case final date? when !date.isAfter(day))
                  name,
          ];
          if (due.isNotEmpty) {
            final id = _stageId(workspace, -1, day);
            visibleIds.add(id);
            upcoming.add((
              id: id,
              title: due.length == 1
                  ? 'It’s time to catch up with ${due.single}.'
                  : 'Time to catch up with ${due.length} people: '
                        '${due.take(due.length - 1).join(', ')} and ${due.last}.',
              at: at(day),
              kind: RecordKind.catchUp,
            ));
          }
        } else {
          for (final entry in keep.entries) {
            final name = people[entry.key];
            final due = entry.value.due;
            if (name == null || due == null) continue;
            // On the day it's due, then once a week until you log a
            // catch-up or change how often.
            var day = due;
            while (!at(day).isAfter(now)) {
              day = DateTime(day.year, day.month, day.day + 7);
            }
            final start = at(day);
            final id = _stageId(workspace, entry.value.record.id, day);
            visibleIds.add(id);
            final last = entry.value.lastEntry;
            upcoming.add((
              id: id,
              title: last == null
                  ? 'Time to catch up with $name.'
                  : '${catchUpSuggestion(name, entry.value.record.id)} '
                        'Last time: ${last.how.label.toLowerCase()} '
                        '${agoLabel(last.date, today)}.',
              at: start,
              kind: RecordKind.catchUp,
            ));
          }
        }
      }
    }
    upcoming.sort((left, right) {
      final byDate = left.at.compareTo(right.at);
      return byDate == 0 ? left.id.compareTo(right.id) : byDate;
    });
    final scheduled = upcoming.take(48).toList();
    final ids = scheduled.map((entry) => entry.id).toSet();
    final obsolete = <int>{};
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (!ids.contains(pending.id)) obsolete.add(pending.id);
    }
    final activeNotifications = await _plugin.getActiveNotifications();
    final activeIds = activeNotifications.map((notice) => notice.id).toSet();
    for (final active in activeNotifications) {
      final id = active.id;
      if (id != null &&
          id != _testNotificationId &&
          (active.channelId == _channel ||
              (active.channelId == null && id >= 100000000)) &&
          !visibleIds.contains(id)) {
        obsolete.add(id);
      }
    }
    for (final id in obsolete) {
      await _plugin.cancel(id: id);
    }
    for (final assignment in assignments) {
      await _plugin.show(
        id: assignment.id,
        title: 'Task assigned to you',
        body: assignment.title,
        notificationDetails: _details,
      );
      await assignment.source.writeSetting(assignment.marker, assignment.login);
    }
    for (final entry in scheduled) {
      if (entry.kind == RecordKind.catchUp && activeIds.contains(entry.id)) {
        continue;
      }
      await _plugin.zonedSchedule(
        id: entry.id,
        title: switch (entry.kind) {
          RecordKind.people => 'Birthday reminder',
          RecordKind.renewals => 'Life Admin reminder',
          RecordKind.tasks => 'Task due',
          RecordKind.catchUp => 'Time to catch up',
          _ => 'Occasion reminder',
        },
        body: entry.title,
        scheduledDate: entry.at,
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  int _stageId(String workspace, int recordId, DateTime at) {
    // A stage keeps its identity as other plans are added or completed.
    final key = '$workspace/$recordId/${at.year}-${at.month}-${at.day}';
    var hash = 2166136261;
    for (final part in key.codeUnits) {
      hash = ((hash ^ part) * 16777619) & 0xffffffff;
    }
    return 100000000 + hash % 1900000000;
  }
}
