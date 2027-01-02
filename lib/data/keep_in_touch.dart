import 'dart:convert';

import 'occasion_calendar.dart';
import 'optional_list_dates.dart';
import 'app_database.dart';

/// How you caught up with someone.
enum CatchUpWay {
  saw('Saw them', 'Seeing them'),
  called('Called', 'Calls'),
  messaged('Messaged', 'Messages'),
  video('Video call', 'Video');

  const CatchUpWay(this.label, this.countsLabel);

  /// "Saw them", for logging and history.
  final String label;

  /// "Seeing them", for what counts as keeping in touch.
  final String countsLabel;
}

typedef CatchUpEntry = ({DateTime date, CatchUpWay how, String note});

/// How often you can choose to keep in touch, in days.
const keepInTouchGaps = [7, 14, 30, 90];

String keepInTouchGapLabel(int days) {
  final (:count, :unit) = splitGap(days);
  return count == 1 ? 'Every ${unit.name}' : 'Every $count ${unit.name}s';
}

/// What a gap is counted in. A month counts as 30 days.
enum GapUnit {
  day(1, 30),
  week(7, 26),
  month(30, 12);

  const GapUnit(this.days, this.most);

  final int days;

  /// The most that can be chosen, which keeps a gap within a year.
  final int most;
}

/// A gap in days in the biggest unit that fits it exactly.
({int count, GapUnit unit}) splitGap(int days) {
  for (final unit in [GapUnit.month, GapUnit.week]) {
    if (days > 0 && days % unit.days == 0) {
      return (count: days ~/ unit.days, unit: unit);
    }
  }
  return (count: days, unit: GapUnit.day);
}

const defaultCatchUpWays = {CatchUpWay.saw, CatchUpWay.called};

/// Keep-in-touch settings, kept on this phone only.
const keepInTouchNotifyKey = 'keepInTouchNotify';
const keepInTouchDayKey = 'keepInTouchDay';
const keepInTouchHourKey = 'keepInTouchHour';
const keepInTouchDefaultOnKey = 'keepInTouchDefaultOn';

/// How often to keep in touch with someone new, in days.
const catchUpDefaultDaysKey = 'catchUpDefaultDays';

/// One notification per person (the default), a weekly round-up, or none.
enum KeepInTouchNotify { weekly, each, off }

typedef KeepInTouchPreferences = ({
  KeepInTouchNotify notify,
  int weekday,
  int hour,
  bool defaultOn,
  int defaultGap,
});

Future<KeepInTouchPreferences> loadKeepInTouchPreferences(
  AppDatabase database,
) async => (
  notify:
      KeepInTouchNotify.values.asNameMap()[await database.readSetting(
        keepInTouchNotifyKey,
      )] ??
      KeepInTouchNotify.each,
  weekday:
      (int.tryParse(await database.readSetting(keepInTouchDayKey) ?? '') ??
              DateTime.sunday)
          .clamp(1, 7),
  hour:
      (int.tryParse(await database.readSetting(keepInTouchHourKey) ?? '') ?? 10)
          .clamp(0, 23),
  defaultOn: await database.readSetting(keepInTouchDefaultOnKey) == 'yes',
  defaultGap:
      int.tryParse(await database.readSetting(catchUpDefaultDaysKey) ?? '') ??
      30,
);

/// Someone you want to keep in touch with: how often, what counts, and the
/// catch-ups you've logged. Stored as the person's Catch Up record, which
/// stays on this phone even in a shared household.
class KeepInTouch {
  KeepInTouch(this.record);

  final HouseholdRecord record;

  Map<String, String> get _fields => record.fields;

  int? get personId => int.tryParse(_fields['personId'] ?? '');

  int get gapDays =>
      (int.tryParse(_fields['remindAfterDays'] ?? '') ?? 30).clamp(1, 365);

  Set<CatchUpWay> get counts {
    final saved = _fields['catchUpCounts'];
    if (saved == null) return defaultCatchUpWays;
    final ways = {
      for (final name in saved.split(',')) ?CatchUpWay.values.asNameMap()[name],
    };
    return ways.isEmpty ? defaultCatchUpWays : ways;
  }

  /// Every catch-up, newest first. Visits saved before the log existed count
  /// as "Saw them".
  List<CatchUpEntry> get log {
    final entries = <CatchUpEntry>[];
    try {
      final saved = jsonDecode(_fields['catchUpLog'] ?? '[]');
      if (saved is List) {
        for (final item in saved.whereType<Map<String, dynamic>>()) {
          final date = DateTime.tryParse('${item['date']}');
          if (date == null) continue;
          entries.add((
            date: date,
            how:
                CatchUpWay.values.asNameMap()['${item['how']}'] ??
                CatchUpWay.saw,
            note: '${item['note'] ?? ''}',
          ));
        }
      }
    } on FormatException {
      // Fall back to the plain visit dates below.
    }
    final logged = {for (final entry in entries) dateValue(entry.date)};
    for (final visit in visitDates(_fields)) {
      if (logged.contains(visit)) continue;
      entries.add((date: DateTime.parse(visit), how: CatchUpWay.saw, note: ''));
    }
    entries.sort((a, b) => b.date.compareTo(a.date));
    return entries;
  }

  /// The last catch-up that counts, or when you started keeping in touch.
  DateTime? get last {
    final ways = counts;
    for (final entry in log) {
      if (ways.contains(entry.how)) return entry.date;
    }
    return DateTime.tryParse(_fields['startedAt'] ?? '');
  }

  CatchUpEntry? get lastEntry {
    final ways = counts;
    return log.where((entry) => ways.contains(entry.how)).firstOrNull;
  }

  DateTime? get due {
    final from = last;
    if (from == null) return null;
    return DateTime(from.year, from.month, from.day + gapDays);
  }

  /// The day you asked a reminder to come back, with "Remind tomorrow" or
  /// "Remind next week".
  DateTime? get snoozedUntil =>
      DateTime.tryParse(_fields['snoozedUntil'] ?? '');

  /// When the next nudge is due: the due date, or later if you put it off.
  DateTime? get nextNudge {
    final from = due;
    final snoozed = snoozedUntil;
    if (from == null || snoozed == null || !snoozed.isAfter(from)) return from;
    return snoozed;
  }

  /// Days until due: negative once overdue.
  int? daysLeft(DateTime today) {
    final next = due;
    if (next == null) return null;
    return DateTime.utc(
      next.year,
      next.month,
      next.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  }

  /// How much of the gap has passed, from 0 to 1.
  double progress(DateTime today) {
    final left = daysLeft(today);
    if (left == null) return 0;
    return ((gapDays - left) / gapDays).clamp(0.0, 1.0);
  }
}

/// "7 weeks ago", "yesterday", "today".
String agoLabel(DateTime date, DateTime today) {
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(date.year, date.month, date.day)).inDays;
  return switch (days) {
    <= 0 => 'today',
    1 => 'yesterday',
    < 14 => '$days days ago',
    < 63 => '${days ~/ 7} weeks ago',
    < 365 => '${days ~/ 30} months ago',
    _ => 'over a year ago',
  };
}

/// "Saw them 7 weeks ago", from the last catch-up that counts.
String lastCatchUpLabel(KeepInTouch keep, DateTime today) {
  final entry = keep.lastEntry;
  if (entry == null) return 'No catch-ups logged yet';
  return '${entry.how.label} ${agoLabel(entry.date, today)}';
}

extension KeepInTouchRecords on AppDatabase {
  /// Everyone you keep in touch with, by person.
  Future<Map<int, KeepInTouch>> loadKeepInTouch() async {
    final result = <int, KeepInTouch>{};
    for (final record in await loadRecords(RecordKind.catchUp)) {
      final keep = KeepInTouch(record);
      final id = keep.personId;
      if (id != null && !result.containsKey(id)) result[id] = keep;
    }
    return result;
  }

  /// Turns keeping in touch on, or changes how often, for [person].
  Future<void> saveKeepInTouch(
    HouseholdRecord person, {
    required int gapDays,
    required Set<CatchUpWay> counts,
    DateTime? lastCatchUp,
    CatchUpWay lastHow = CatchUpWay.saw,
  }) => transaction(() async {
    final existing = (await loadKeepInTouch())[person.id];
    final fields = {
      ...?existing?.record.fields,
      'title': person.fields['title'] ?? '',
      'personId': '${person.id}',
      'remindAfterDays': '$gapDays',
      'catchUpCounts': counts.map((way) => way.name).join(','),
      'startedAt':
          existing?.record.fields['startedAt'] ?? dateValue(DateTime.now()),
    };
    if (existing == null) {
      await saveRecord(RecordKind.catchUp, fields);
      if (lastCatchUp != null) {
        final created = (await loadKeepInTouch())[person.id];
        if (created != null) {
          await _addLog(created, lastCatchUp, lastHow, '');
        }
      }
      return;
    }
    await saveRecord(
      RecordKind.catchUp,
      fields,
      id: existing.record.id,
      expected: existing.record.fields,
    );
  });

  Future<void> stopKeepingInTouch(int personId) async {
    final existing = (await loadKeepInTouch())[personId];
    if (existing == null) return;
    await deleteRecord(
      RecordKind.catchUp,
      existing.record.id,
      expected: existing.record.fields,
    );
  }

  Future<void> logCatchUp(
    int personId,
    DateTime date,
    CatchUpWay how,
    String note,
  ) async {
    final keep = (await loadKeepInTouch())[personId];
    if (keep == null) throw const StaleRecordException();
    await _addLog(keep, date, how, note);
  }

  /// Puts off the reminder about [personId] until [until].
  Future<void> snoozeCatchUp(int personId, DateTime until) async {
    final keep = (await loadKeepInTouch())[personId];
    if (keep == null) throw const StaleRecordException();
    await saveRecord(
      RecordKind.catchUp,
      {...keep.record.fields, 'snoozedUntil': dateValue(until)},
      id: keep.record.id,
      expected: keep.record.fields,
    );
  }

  Future<void> _addLog(
    KeepInTouch keep,
    DateTime date,
    CatchUpWay how,
    String note,
  ) async {
    final entries = [(date: date, how: how, note: note.trim()), ...keep.log]
      ..sort((a, b) => b.date.compareTo(a.date));
    final fields = {
      ...keep.record.fields,
      'catchUpLog': jsonEncode([
        for (final entry in entries)
          {
            'date': dateValue(entry.date),
            'how': entry.how.name,
            if (entry.note.isNotEmpty) 'note': entry.note,
          },
      ]),
      // Older versions read the visit dates.
      'visitDates': jsonEncode([
        for (final entry in entries.reversed) dateValue(entry.date),
      ]),
    }..remove('snoozedUntil'); // A catch-up starts the gap again.
    await saveRecord(
      RecordKind.catchUp,
      fields,
      id: keep.record.id,
      expected: keep.record.fields,
    );
  }
}
