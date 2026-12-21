/// Milestones: yearly dates in someone's life, such as the day they
/// graduated or the day two friends met.
///
/// A milestone is kept as an occasion with `milestone: yes`. Its `since`
/// field holds the day it happened and never changes. `date` holds the next
/// anniversary and moves on by itself the day after, the way a birthday
/// does, so nobody has to tick a milestone off. `occasionOccurrence` holds
/// that anniversary's year, so gifts and checklists belong to one year and
/// every phone in a household agrees which year that is.
library;

import 'app_database.dart';
import 'birthday_dates.dart';
import 'occasion_calendar.dart';
import 'occasion_plans.dart';

/// The year saved in `since` when you don't know the year it happened.
/// Anniversaries are only counted for years after it.
const unknownMilestoneYear = 1900;

/// The reminder schedule milestones use until you choose another one.
const defaultMilestoneReminderStages = [30, 14, 7, 0];

bool isMilestone(Map<String, String> fields) => fields['milestone'] == 'yes';

/// Ways to start a milestone. Each suggests words to finish "Milo …", who
/// it's usually about, and whether reminders should be gentle.
enum MilestoneStarter {
  graduated('Graduated', 'graduated', emoji: '🎓'),
  newJob('Started a new job', 'started a new job', emoji: '💼'),
  married(
    'Got married',
    'got married',
    emoji: '💍',
    who: MilestoneWho.withSomeone,
  ),
  together(
    'Got together',
    'got together',
    emoji: '💞',
    who: MilestoneWho.withSomeone,
  ),
  friends(
    'Became friends',
    'became friends',
    emoji: '🤝',
    who: MilestoneWho.withYou,
  ),
  movedIn('Moved in', 'moved in', emoji: '🏡'),
  pet('Got a pet', 'got a pet', emoji: '🐾'),
  passedTest('Passed a driving test', 'passed the driving test', emoji: '🚗'),
  remembering('Remembering someone', '', hint: 'lost Grandad', gentle: true),
  other('Something else', '', hint: 'ran a marathon', emoji: '🗓️');

  const MilestoneStarter(
    this.label,
    this.phrase, {
    this.hint,
    this.emoji = '',
    this.who = MilestoneWho.person,
    this.gentle = false,
  });

  /// What the starter is called on its chip.
  final String label;

  /// Suggested words to finish the sentence, such as "graduated".
  final String phrase;

  /// An example shown in the empty sentence field.
  final String? hint;

  /// Leads a reminder, unless the milestone is gentle.
  final String emoji;

  /// Who this kind of milestone is usually about.
  final MilestoneWho who;

  /// Starts with gentle reminders, for a day that isn't a celebration.
  final bool gentle;

  static MilestoneStarter of(Map<String, String> fields) =>
      values.asNameMap()[fields['starter']] ?? other;
}

/// Who a milestone is about: the person on its page, them and someone else,
/// or you and them.
enum MilestoneWho {
  person('person'),
  withSomeone('with'),
  withYou('you');

  const MilestoneWho(this.value);

  /// What the `who` field stores.
  final String value;

  static MilestoneWho of(Map<String, String> fields) =>
      values.where((who) => who.value == fields['who']).firstOrNull ?? person;
}

/// "Milo", "Milo and Sam", or "You and Milo". Mid-sentence, "you" stays
/// lower case.
String milestoneSubject(Map<String, String> fields, {bool start = true}) {
  final name = (fields['person'] ?? '').trim();
  final other = (fields['withPerson'] ?? '').trim();
  return switch (MilestoneWho.of(fields)) {
    MilestoneWho.withSomeone when other.isNotEmpty => '$name and $other',
    MilestoneWho.withYou => '${start ? 'You' : 'you'} and $name',
    _ => name,
  };
}

/// The whole milestone as a sentence: "Milo graduated uni".
String milestoneSentence(Map<String, String> fields, {bool start = true}) => [
  milestoneSubject(fields, start: start),
  (fields['phrase'] ?? '').trim(),
].where((part) => part.isNotEmpty).join(' ');

/// The day it happened, with [unknownMilestoneYear] when the year isn't
/// known.
DateTime? milestoneSince(Map<String, String> fields) =>
    DateTime.tryParse(fields['since'] ?? '');

bool milestoneYearKnown(Map<String, String> fields) =>
    (milestoneSince(fields)?.year ?? unknownMilestoneYear) >
    unknownMilestoneYear;

/// The next anniversary on or after [today]. On the day itself, that's
/// today; it moves on to next year the day after.
DateTime? nextMilestoneDate(Map<String, String> fields, DateTime today) {
  final since = milestoneSince(fields);
  return since == null ? null : nextBirthday(since, today);
}

/// How many years it will be on [anniversary], or null when the year isn't
/// known or it hasn't been a year yet.
int? milestoneYears(Map<String, String> fields, DateTime anniversary) {
  final since = milestoneSince(fields);
  if (since == null || !milestoneYearKnown(fields)) return null;
  final years = anniversary.year - since.year;
  return years > 0 ? years : null;
}

/// "A year", "2 years".
String yearsLabel(int years) => years == 1 ? 'A year' : '$years years';

/// The title Home and lists show: "2 years since Milo graduated uni", or the
/// sentence alone when the years aren't known.
String milestoneHeadline(Map<String, String> fields, DateTime anniversary) {
  final years = milestoneYears(fields, anniversary);
  return years == null
      ? milestoneSentence(fields)
      : '${yearsLabel(years)} since ${milestoneSentence(fields, start: false)}';
}

/// The 1st, 5th, 10th, 15th and so on.
bool isBigMilestoneYear(int years) => years == 1 || years % 5 == 0;

bool milestoneGentle(Map<String, String> fields) => fields['tone'] == 'gentle';

/// Who to check in with on a gentle day: everyone named except you.
String milestoneCheckInName(Map<String, String> fields) {
  final name = (fields['person'] ?? '').trim();
  final other = (fields['withPerson'] ?? '').trim();
  return MilestoneWho.of(fields) == MilestoneWho.withSomeone && other.isNotEmpty
      ? '$name and $other'
      : name;
}

/// Everything a reminder needs to word a milestone.
typedef MilestoneWords = ({
  /// "Milo graduated uni", for the middle of a sentence.
  String sentence,
  int? years,
  bool gentle,
  String emoji,

  /// The weekday of the anniversary, such as "Saturday".
  String weekday,

  /// Who to check in with, for gentle reminders.
  String checkIn,
});

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

MilestoneWords milestoneWords(
  Map<String, String> fields,
  DateTime anniversary,
) {
  final years = milestoneYears(fields, anniversary);
  final gentle = milestoneGentle(fields);
  final emoji = gentle
      ? ''
      : years != null && years > 1 && isBigMilestoneYear(years)
      ? '🎉'
      : MilestoneStarter.of(fields).emoji;
  return (
    sentence: milestoneSentence(fields, start: false),
    years: years,
    gentle: gentle,
    emoji: emoji,
    weekday: _weekdays[anniversary.weekday - 1],
    checkIn: milestoneCheckInName(fields),
  );
}

/// The fields to save so a milestone's [date] and year match [today], or
/// null when they already do. When a year has passed, this year's checklist
/// is kept for History and next year's starts unticked. Names are refreshed
/// from [names], the people's names by local id, so a renamed person reads
/// right.
Map<String, String>? movedOnMilestone(
  Map<String, String> fields,
  DateTime today, {
  Map<int, String> names = const {},
}) {
  final next = nextMilestoneDate(fields, today);
  if (next == null) return null;
  final updated = {...fields};
  for (final key in ['person', 'withPerson']) {
    final id = int.tryParse(fields['${key}Id'] ?? '');
    final name = id == null ? null : names[id];
    if (name != null && name.isNotEmpty) updated[key] = name;
  }
  updated['title'] = milestoneSentence(updated);
  final current = DateTime.tryParse(fields['date'] ?? '');
  updated['date'] = dateValue(next);
  updated['occasionOccurrence'] = '${next.year}';
  if (current != null && current.isBefore(next)) {
    final tasks = readOccasionTasks(fields['tasks']);
    if (tasks.isNotEmpty) {
      updated['planHistory'] = writePlanHistory(
        readPlanHistory(fields['planHistory']),
        (order: current.year, date: dateValue(current), tasks: tasks),
      );
      updated['tasks'] = writeOccasionTasks(
        tasks.map((task) => (title: task.title, done: false)),
      );
    }
  }
  final changed =
      updated.length != fields.length ||
      updated.entries.any((entry) => fields[entry.key] != entry.value);
  return changed ? updated : null;
}

/// Moves every milestone whose day has passed on to its next anniversary.
/// Returns how many changed. Runs whenever Home, Occasions or the reminders
/// load, so a milestone never needs ticking off.
Future<int> moveMilestonesOn(AppDatabase database, {DateTime? now}) async {
  final clock = now ?? DateTime.now();
  final today = DateTime(clock.year, clock.month, clock.day);
  final occasions = await database.loadRecords(RecordKind.occasions);
  if (!occasions.any((record) => isMilestone(record.fields))) return 0;
  final names = {
    for (final person in await database.loadRecords(RecordKind.people))
      person.id: (person.fields['title'] ?? '').trim(),
  };
  var moved = 0;
  for (final record in occasions) {
    if (!isMilestone(record.fields)) continue;
    final updated = movedOnMilestone(record.fields, today, names: names);
    if (updated == null) continue;
    try {
      await database.saveRecord(
        RecordKind.occasions,
        updated,
        id: record.id,
        expected: record.fields,
      );
      moved++;
    } on StaleRecordException {
      // Someone changed it meanwhile; it moves on next time.
    }
  }
  return moved;
}

/// Whether [fields], a milestone, is about the person with local id [id].
bool milestoneIsAbout(Map<String, String> fields, int id) =>
    fields['personId'] == '$id' ||
    (MilestoneWho.of(fields) == MilestoneWho.withSomeone &&
        fields['withPersonId'] == '$id');
