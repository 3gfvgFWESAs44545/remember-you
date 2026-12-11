import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../../data/shopping_database.dart';
import '../../data/optional_list_dates.dart';
import 'birthday_dates.dart';
import 'occasion_plan_page.dart';
import 'reminder_messages.dart';
import 'reminder_rules.dart';

export 'reminder_messages.dart' show ReminderLink;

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
  final progress = reminderPlanProgress(kind, record, gifts, today);
  return progress.total > 0 && progress.left == 0;
}

OccasionProgress reminderPlanProgress(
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
  return occasionProgress(
    tasks,
    gifts: planGifts.length,
    bought: planGifts.where((gift) => !isGiftOutstanding(gift)).length,
  );
}

typedef _Scheduled = ({
  int id,
  timezone.TZDateTime at,
  ReminderMessage message,
  ReminderLink link,
  RecordKind kind,
});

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

  static final _taps = StreamController<ReminderLink>.broadcast();
  static bool _launchChecked = false;

  /// Reminders the person tapped while the app was open or in the background.
  static Stream<ReminderLink> get taps => _taps.stream;

  static void _onTap(NotificationResponse response) =>
      handleTapPayload(response.payload);

  @visibleForTesting
  static void handleTapPayload(String? payload) {
    final link = decodeReminderLink(payload);
    if (link != null) _taps.add(link);
  }

  /// The reminder that opened the app from closed, once per app launch.
  Future<ReminderLink?> launchLink() async {
    if (!supported || _launchChecked) return null;
    _launchChecked = true;
    try {
      await _ensureInitialized();
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp != true) return null;
      return decodeReminderLink(launch!.notificationResponse?.payload);
    } catch (_) {
      return null;
    }
  }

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
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _onTap,
    );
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
      body: '🔔 Ding! Your phone is ready for reminders.',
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
    final upcoming = <_Scheduled>[];
    int daysBetween(DateTime from, DateTime to) => DateTime.utc(
      to.year,
      to.month,
      to.day,
    ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
    final visibleIds = <int>{};
    final assignments =
        <
          ({
            ShoppingDatabase source,
            int id,
            String marker,
            String login,
            String title,
            ReminderLink link,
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
          final progress = reminderPlanProgress(kind, record, gifts, now);
          final complete = progress.total > 0 && progress.left == 0;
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
            final dueDate = kind == RecordKind.people
                ? nextBirthday(DateTime.parse(fields['date']!), at)
                : DateTime.parse(fields['date']!);
            upcoming.add((
              id: _stageId(workspace, record.id, at),
              at: at,
              kind: kind,
              message: reminderMessage(
                kind: kind,
                name: fields['title']!,
                daysToGo: daysBetween(at, dueDate),
                seed: record.id + at.day,
                progress: kind == RecordKind.renewals ? null : progress,
                provider: fields['provider'],
              ),
              link: (kind: kind, recordId: record.id, workspace: workspace),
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
              link: (
                kind: RecordKind.tasks,
                recordId: task.id,
                workspace: workspace,
              ),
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
            at: at,
            kind: RecordKind.tasks,
            message: reminderMessage(
              kind: RecordKind.tasks,
              name: fields['title']!,
              daysToGo: 0,
              seed: task.id,
            ),
            link: (
              kind: RecordKind.tasks,
              recordId: task.id,
              workspace: workspace,
            ),
          ));
        }
      }
      final visits = await source.loadRecords(RecordKind.catchUp);
      if (visits.isNotEmpty &&
          await source.readSetting('showCatchUp') == 'yes') {
        final people = {
          for (final person in await source.loadRecords(RecordKind.people))
            '${person.id}': person.fields['title']!,
        };
        for (final visit in visits) {
          final person = people[visit.fields['personId']];
          final due = catchUpDue(visit.fields);
          if (person == null || due == null) continue;
          final date = timezone.TZDateTime(
            zone,
            due.year,
            due.month,
            due.day,
            9,
          );
          final today = timezone.TZDateTime(
            zone,
            now.year,
            now.month,
            now.day,
            9,
          );
          final at = date.isAfter(now)
              ? date
              : today.isAfter(now)
              ? today
              : timezone.TZDateTime(zone, now.year, now.month, now.day + 1, 9);
          final id = _stageId(workspace, visit.id, date);
          visibleIds.add(id);
          upcoming.add((
            id: id,
            at: at,
            kind: RecordKind.catchUp,
            message: reminderMessage(
              kind: RecordKind.catchUp,
              name: catchUpSuggestion(person, visit.id),
              daysToGo: 0,
              seed: visit.id,
            ),
            link: (
              kind: RecordKind.catchUp,
              recordId: visit.id,
              workspace: workspace,
            ),
          ));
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
      final message = taskAssignedMessage(
        assignment.title,
        assignment.link.recordId,
      );
      await _plugin.show(
        id: assignment.id,
        title: message.title,
        body: message.body,
        notificationDetails: _details,
        payload: encodeReminderLink(assignment.link),
      );
      await assignment.source.writeSetting(assignment.marker, assignment.login);
    }
    for (final entry in scheduled) {
      if (entry.kind == RecordKind.catchUp && activeIds.contains(entry.id)) {
        continue;
      }
      await _plugin.zonedSchedule(
        id: entry.id,
        title: entry.message.title,
        body: entry.message.body,
        scheduledDate: entry.at,
        notificationDetails: _details,
        payload: encodeReminderLink(entry.link),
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
