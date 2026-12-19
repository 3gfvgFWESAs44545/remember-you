import 'dart:convert';

import '../../data/app_database.dart';
import '../../data/occasion_plans.dart';

/// The words on a phone reminder.
typedef ReminderMessage = ({String title, String body});

/// Where a tapped reminder should take the person.
typedef ReminderLink = ({RecordKind kind, int recordId, String workspace});

const _linkKinds = {
  RecordKind.people,
  RecordKind.occasions,
  RecordKind.renewals,
  RecordKind.tasks,
  RecordKind.catchUp,
};

String encodeReminderLink(ReminderLink link) => jsonEncode({
  'kind': link.kind.name,
  'id': link.recordId,
  'workspace': link.workspace,
});

ReminderLink? decodeReminderLink(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  try {
    final data = jsonDecode(payload);
    if (data is! Map) return null;
    final kind = RecordKind.values
        .where((kind) => kind.name == data['kind'])
        .firstOrNull;
    final id = data['id'];
    final workspace = data['workspace'];
    if (kind == null ||
        !_linkKinds.contains(kind) ||
        id is! int ||
        workspace is! String) {
      return null;
    }
    return (kind: kind, recordId: id, workspace: workspace);
  } on FormatException {
    return null;
  }
}

/// "today", "tomorrow", "in 2 weeks", "in 9 days".
String _when(int days) => switch (days) {
  <= 0 => 'today',
  1 => 'tomorrow',
  7 => 'in a week',
  14 => 'in 2 weeks',
  21 => 'in 3 weeks',
  28 || 30 || 31 => 'in a month',
  _ => 'in $days days',
};

String _pick(int seed, List<String> options) =>
    options[seed.abs() % options.length];

String _plural(int count, String one, [String? many]) =>
    '$count ${count == 1 ? one : many ?? '${one}s'}';

/// What's still to do on a birthday or occasion plan, in one friendly line.
String? _planLine(OccasionProgress? progress) {
  if (progress == null || progress.total == 0) return null;
  final tasksLeft = progress.left - (progress.gifts - progress.bought);
  final parts = [
    if (progress.gifts > 0 && progress.bought < progress.gifts)
      '${progress.bought} of ${_plural(progress.gifts, 'gift')} bought',
    if (progress.gifts > 0 && progress.bought == progress.gifts)
      progress.gifts == 1
          ? 'Gift sorted'
          : 'All ${progress.gifts} gifts sorted',
    if (tasksLeft > 0) '${_plural(tasksLeft, 'thing')} left on the plan',
  ];
  if (parts.isEmpty) return null;
  return '${parts.join(', ')}.';
}

ReminderMessage reminderMessage({
  required RecordKind kind,
  required String name,
  required int daysToGo,
  required int seed,
  OccasionProgress? progress,
  String? provider,
}) {
  final when = _when(daysToGo);
  final plan = _planLine(progress);
  final noGift = progress != null && progress.gifts == 0;
  switch (kind) {
    case RecordKind.people:
      final title = switch (daysToGo) {
        <= 0 => '🎂 It’s $name’s birthday today!',
        1 => '🎈 $name’s birthday is tomorrow',
        _ => '🎁 $name’s birthday is $when',
      };
      final nudge = daysToGo <= 0
          ? _pick(seed, [
              'Send some love their way.',
              'Cue the cake and the candles.',
              'Time to make their day.',
            ])
          : noGift
          ? _pick(seed, [
              'No gift picked yet. Tap to jot down some ideas.',
              'Still gift-hunting? Tap to see your ideas.',
              'Nothing wrapped yet. There’s still time.',
            ])
          : _pick(seed, [
              'Tap to check the plan.',
              'Tap to see what’s left to do.',
              'Tap to see how it’s shaping up.',
            ]);
      return (title: title, body: [?plan, nudge].join(' '));
    case RecordKind.renewals:
      final title = daysToGo <= 0
          ? '📋 $name is due today'
          : '📋 $name is due $when';
      final withProvider = (provider ?? '').trim().isEmpty
          ? ''
          : ' with $provider';
      final body = daysToGo <= 0
          ? 'Your $name$withProvider is due today. Tap to see the details.'
          : _pick(seed, [
              'A good time to shop around before it rolls over$withProvider.',
              'Future you says thanks for sorting this early.',
              'Tap to check the date, provider and what you paid last time.',
            ]);
      return (title: title, body: body);
    case RecordKind.tasks:
      return (
        title: '✅ Due today: $name',
        body: _pick(seed, [
          'Tick it off and enjoy the feeling.',
          'You’ve got this. Tap to open the task.',
          'One small job, one big sigh of relief.',
        ]),
      );
    case RecordKind.catchUp:
      return (title: '👋 Time to catch up', body: name);
    default:
      final title = switch (daysToGo) {
        <= 0 => '🎉 $name is today!',
        1 => '✨ $name is tomorrow',
        _ => '🗓️ $name is $when',
      };
      final nudge = daysToGo <= 0
          ? 'Enjoy it!'
          : plan == null
          ? _pick(seed, [
              'Tap to start planning.',
              'Tap to add a checklist and gift ideas.',
            ])
          : progress!.left == 0
          ? 'Everything’s ready. Nice work!'
          : 'Tap to see what’s left.';
      return (title: title, body: [?plan, nudge].join(' '));
  }
}

ReminderMessage taskAssignedMessage(String task, int seed) => (
  title: '📌 New task for you',
  body: _pick(seed, [
    '“$task” just landed on your list.',
    'You’ve been handed “$task”. Tap to take a look.',
    '“$task” is yours now. No pressure!',
  ]),
);
