import 'dart:convert';

import '../../data/app_database.dart';
import '../../data/keep_in_touch.dart';
import '../../data/milestones.dart';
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
/// [stillToBuy] says who or what the missing gifts are.
String? _planLine(OccasionProgress? progress, [String? stillToBuy]) {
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
  return [
    '${parts.join(', ')}.',
    if (stillToBuy != null) '$stillToBuy.',
  ].join(' ');
}

ReminderMessage reminderMessage({
  required RecordKind kind,
  required String name,
  required int daysToGo,
  required int seed,
  OccasionProgress? progress,

  /// Who or what is still to buy for an occasion, from [occasionStillToBuy].
  String? stillToBuy,
  String? provider,

  /// How to word a milestone, in place of the occasion's title.
  MilestoneWords? milestone,
}) {
  if (milestone != null) {
    return _milestoneMessage(milestone, daysToGo, seed, progress);
  }
  final when = _when(daysToGo);
  final plan = _planLine(progress, stillToBuy);
  final noGift = progress != null && progress.gifts == 0;
  // Gifts or plan items still to sort with three days or less to go.
  final urgent =
      daysToGo > 0 &&
      daysToGo <= 3 &&
      progress != null &&
      progress.total > 0 &&
      progress.left > 0;
  final hurry = _pick(seed, [
    'Not long now. Time to get it sorted!',
    'Crunch time! Tap to see what’s left.',
    'Let’s get this wrapped up today.',
  ]);
  switch (kind) {
    case RecordKind.people:
      final title = switch (daysToGo) {
        <= 0 => '🎂 It’s $name’s birthday today!',
        1 when urgent => '🚨 $name’s birthday is tomorrow!',
        1 => '🎈 $name’s birthday is tomorrow',
        _ when urgent => '⏳ Only $daysToGo days until $name’s birthday',
        _ => '🎁 $name’s birthday is $when',
      };
      final nudge = daysToGo <= 0
          ? _pick(seed, [
              'Send some love their way.',
              'Cue the cake and the candles.',
              'Time to make their day.',
            ])
          : urgent
          ? hurry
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
      final title = switch (daysToGo) {
        <= 0 => '📋 $name is due today',
        1 => '🚨 $name is due tomorrow',
        <= 3 => '⏳ $name is due in $daysToGo days',
        _ => '📋 $name is due $when',
      };
      final withProvider = (provider ?? '').trim().isEmpty
          ? ''
          : ' with $provider';
      final body = daysToGo <= 0
          ? 'Your $name$withProvider is due today. Tap to see the details.'
          : daysToGo <= 3
          ? 'Not long before it rolls over$withProvider. '
                'Tap Record renewal once it’s sorted.'
          : _pick(seed, [
              'A good time to shop around before it rolls over$withProvider.',
              'Future you says thanks for sorting this early.',
              'Tap to check the date, provider and what you paid last time.',
            ]);
      return (title: title, body: body);
    case RecordKind.tasks:
      if (daysToGo < 0) {
        final late = -daysToGo;
        return (
          title: late >= 14 ? '⏰ Still to do: $name' : '⏰ Overdue: $name',
          body: _pick(seed, [
            'Done already? Tap Done and it’s off your list.',
            'No stress. Could today be the day?',
            late >= 14
                ? 'It’s been ${late ~/ 7} weeks. Tick it off or put it off.'
                : 'A little overdue. Knock it out and enjoy the feeling.',
          ]),
        );
      }
      return (
        title: daysToGo == 0 ? '✅ Due today: $name' : '✅ Coming up: $name',
        body: _pick(seed, [
          'Tick it off and enjoy the feeling.',
          'You’ve got this. Tap Done when it’s finished.',
          'One small job, one big sigh of relief.',
        ]),
      );
    case RecordKind.catchUp:
      return (title: '👋 Time to catch up', body: name);
    default:
      final title = switch (daysToGo) {
        <= 0 => '🎉 $name is today!',
        1 when urgent => '🚨 $name is tomorrow!',
        1 => '✨ $name is tomorrow',
        _ when urgent => '⏳ Only $daysToGo days until $name',
        _ => '🗓️ $name is $when',
      };
      final nudge = daysToGo <= 0
          ? 'Enjoy it!'
          : urgent
          ? hurry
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

/// Checklist tasks on [plan], such as "Emma’s birthday", that someone in the
/// household just gave you.
ReminderMessage planTasksAssignedMessage(
  List<String> tasks,
  String plan,
  int seed,
) => (
  title: tasks.length == 1
      ? '📌 New task for you'
      : '📌 ${tasks.length} new tasks for you',
  body: switch (tasks) {
    [final task] => _pick(seed, [
      '“$task” for $plan is yours now.',
      'You’ve been handed “$task” for $plan. Tap to take a look.',
    ]),
    [final first, final second] => '“$first” and “$second” for $plan.',
    [final first, final second, ...final rest] =>
      '“$first”, “$second” and ${rest.length} more for $plan.',
    _ => plan,
  },
);

/// Which reminder about a catch-up this is: the first on the day it's due,
/// one you asked for with "Tomorrow" or "Next week", or a weekly follow-up
/// when the last one went unanswered.
enum CatchUpNudge { due, snoozed, again }

/// "Sam" from "Sam Patel".
String firstName(String name) {
  final first = name.trim().split(RegExp(r'\s+')).first;
  return first.isEmpty ? name : first;
}

/// "You last saw Sam 3 months ago."
String? _lastCatchUpLine(String name, CatchUpEntry? last, DateTime today) {
  if (last == null) return null;
  final ago = agoLabel(last.date, today);
  return switch (last.how) {
    CatchUpWay.saw => 'You last saw $name $ago.',
    CatchUpWay.called => 'You last called $name $ago.',
    CatchUpWay.messaged => 'You last messaged $name $ago.',
    CatchUpWay.video => 'Your last video call with $name was $ago.',
  };
}

/// A friendly, personal nudge to catch up with [person].
ReminderMessage catchUpMessage({
  required String person,
  required CatchUpNudge nudge,
  required int seed,
  required DateTime today,
  CatchUpEntry? last,
}) {
  final name = firstName(person);
  final lastLine = _lastCatchUpLine(name, last, today);
  switch (nudge) {
    case CatchUpNudge.due:
      return (
        title: _pick(seed, [
          '👋 Time for a catch-up with $name?',
          '☕ Fancy a cuppa with $name?',
          '💌 $name’s due a hello',
          '🌼 How’s $name doing?',
          '📞 Been a while since you and $name caught up',
        ]),
        body: [
          ?lastLine,
          _pick(seed ~/ 5, [
            'Coffee, a walk or a quick call, whatever suits.',
            'No rush, just a friendly nudge.',
            'Even a quick “thinking of you” message counts.',
            'See if $name fancies a walk or a bite to eat.',
          ]),
        ].join(' '),
      );
    case CatchUpNudge.snoozed:
      return (
        title: _pick(seed, [
          '⏰ As promised, here’s your nudge about $name',
          '🙌 Back again: $name',
          '😊 Remember $name? You asked me to nudge you',
        ]),
        body: _pick(seed ~/ 3, [
          'Got a minute for a quick hello today?',
          'A good day for a catch-up, maybe?',
          'A message, a call or a cuppa, whatever feels right.',
        ]),
      );
    case CatchUpNudge.again:
      return (
        title: _pick(seed, [
          '😌 Still keen to catch up with $name?',
          '👀 $name’s still on your catch-up list',
          '🫶 Another gentle nudge about $name',
        ]),
        body: [
          ?lastLine,
          _pick(seed ~/ 3, [
            'No pressure. Tap Already done if you’ve caught up.',
            'Whenever you’re ready. It doesn’t need to be a big thing.',
            'A quick message is a lovely start.',
          ]),
        ].join(' '),
      );
  }
}

/// "a week", "3 months", for when the next nudge comes.
String catchUpGapLabel(int days) => switch (days) {
  7 => 'a week',
  14 => '2 weeks',
  30 || 31 => 'a month',
  90 => '3 months',
  _ when days % 30 == 0 => '${days ~/ 30} months',
  _ when days % 7 == 0 => '${days ~/ 7} weeks',
  1 => 'a day',
  _ => '$days days',
};

/// "2 years on Saturday since Milo graduated uni". A gentle milestone, such
/// as remembering someone, has no emoji, cheer or hurry, and never mentions
/// gifts.
ReminderMessage _milestoneMessage(
  MilestoneWords words,
  int daysToGo,
  int seed,
  OccasionProgress? progress,
) {
  final what = words.sentence;
  final years = words.years;
  final urgent =
      !words.gentle &&
      daysToGo > 0 &&
      daysToGo <= 3 &&
      progress != null &&
      progress.total > 0 &&
      progress.left > 0;
  // "on Saturday" within the week; "in 2 weeks" further off.
  final when = switch (daysToGo) {
    <= 0 => 'today',
    1 => 'tomorrow',
    <= 6 => 'on ${words.weekday}',
    _ => _when(daysToGo),
  };
  final String headline;
  if (years != null) {
    final span = yearsLabel(years);
    headline = switch (daysToGo) {
      _ when urgent && daysToGo > 1 =>
        'Only $daysToGo days until ${span.toLowerCase()} since $what',
      <= 6 => '$span $when since $what',
      _ => '$span since $what, $when',
    };
  } else {
    headline = switch (daysToGo) {
      <= 0 => 'On this day, $what',
      1 => 'Tomorrow is the day $what',
      <= 6 => '${words.weekday} is the day $what',
      _ => 'Coming up $when: the day $what',
    };
  }
  final emoji = urgent ? (daysToGo <= 1 ? '🚨' : '⏳') : words.emoji;
  final title = [if (emoji.isNotEmpty) emoji, headline].join(' ');
  if (words.gentle) {
    final tasksLeft = progress == null
        ? 0
        : progress.left - (progress.gifts - progress.bought);
    final body = daysToGo <= 0
        ? _pick(seed, [
            'You might want to check in with ${words.checkIn} today.',
            'A kind message could mean a lot to ${words.checkIn} today.',
          ])
        : [
            if (tasksLeft > 0) '${_plural(tasksLeft, 'thing')} on the plan.',
            'You might want to check in with ${words.checkIn}.',
          ].join(' ');
    return (title: title, body: body);
  }
  final plan = _planLine(progress);
  final big = years != null && years > 1 && isBigMilestoneYear(years);
  final noGift = progress != null && progress.gifts == 0;
  final nudge = daysToGo <= 0
      ? _pick(seed, [
          'Send some love their way.',
          'A good day for a message to mark it.',
          'Time to raise a glass.',
        ])
      : urgent
      ? _pick(seed, [
          'Not long now. Time to get it sorted!',
          'Crunch time! Tap to see what’s left.',
          'Let’s get this wrapped up today.',
        ])
      : plan == null
      ? big && noGift
            ? 'A big one! No gift picked yet. Tap to jot down ideas.'
            : _pick(seed, [
                'Maybe send a message to mark it?',
                'Tap to add a plan or gift ideas.',
              ])
      : progress!.left == 0
      ? 'Everything’s ready. Nice work!'
      : 'Tap to see what’s left.';
  return (title: title, body: [?plan, nudge].join(' '));
}
