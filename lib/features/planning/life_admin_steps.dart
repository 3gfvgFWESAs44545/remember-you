import 'dart:convert';

import '../../data/shopping_database.dart';
import 'occasion_plan_page.dart';

/// Steps that come back every time a Life Admin item renews.
const defaultLifeAdminSteps = <String, List<String>>{
  'car insurance': [
    'Check this year’s renewal price',
    'Get 3 quotes',
    'Renew or switch',
    'Save the new documents',
  ],
  'mot': [
    'Book the MOT',
    'Check lights, tyres and wipers',
    'Save the certificate',
  ],
  'vehicle tax': ['Find the V11 reminder', 'Pay the tax'],
  'boiler service': ['Book the engineer', 'Save the service record'],
  'home insurance': [
    'Check this year’s renewal price',
    'Get 3 quotes',
    'Renew or switch',
    'Save the new documents',
  ],
  'broadband deal ends': ['Compare new deals', 'Haggle or switch'],
  'mobile contract ends': ['Compare SIM-only deals', 'Haggle or switch'],
  'passport expiry': [
    'Get a new photo',
    'Apply for the new passport',
    'Check travel dates',
  ],
  'pet insurance': [
    'Check this year’s price',
    'Compare cover',
    'Renew or switch',
  ],
};

const lifeAdminOnHomeKey = 'lifeAdminOnHome';
const lifeAdminShowCostsKey = 'lifeAdminShowCosts';

String _stepsKey(String title) =>
    'lifeAdminSteps.${title.trim().toLowerCase()}';

/// The steps a type of item starts with: your own list, or the built-in one.
Future<List<String>> loadLifeAdminSteps(
  ShoppingDatabase database,
  String title,
) async {
  final saved = await database.readSetting(_stepsKey(title));
  if (saved != null) {
    try {
      final decoded = jsonDecode(saved);
      if (decoded is List) return decoded.whereType<String>().toList();
    } on FormatException {
      // Fall back to the built-in steps.
    }
  }
  return defaultLifeAdminSteps[title.trim().toLowerCase()] ?? const [];
}

Future<void> saveLifeAdminSteps(
  ShoppingDatabase database,
  String title,
  List<String> steps,
) => database.writeSetting(_stepsKey(title), jsonEncode(steps));

/// An item's own steps. Items saved before steps existed start from the
/// type's steps.
Future<List<OccasionTask>> lifeAdminStepsFor(
  ShoppingDatabase database,
  Map<String, String> fields,
) async {
  if (fields.containsKey('tasks')) return readOccasionTasks(fields['tasks']);
  return [
    for (final title in await loadLifeAdminSteps(
      database,
      fields['title'] ?? '',
    ))
      (title: title, done: false),
  ];
}

/// The first step not done yet, for "What to do now".
String? nextLifeAdminStep(List<OccasionTask> steps) =>
    steps.where((step) => !step.done).firstOrNull?.title;

/// Reads a cost such as "£425" or "35.50" as a number of pounds.
double? parseCost(String? cost) {
  final match = RegExp(r'[0-9][0-9,]*(\.[0-9]+)?').firstMatch(cost ?? '');
  return match == null
      ? null
      : double.tryParse(match.group(0)!.replaceAll(',', ''));
}

/// How many days before the renewal date a step needs doing, when nobody
/// has chosen: shopping around starts about six weeks out, booking about
/// a month, paperwork once it has renewed.
int defaultStepLeadDays(String step, {String item = ''}) {
  final s = step.toLowerCase();
  final kind = item.trim().toLowerCase();
  if (kind == 'passport expiry') {
    if (s.contains('photo')) return 91;
    if (s.contains('apply')) return 84;
    if (s.contains('travel')) return 182;
  }
  if (s.startsWith('save') || s.contains('documents')) return 0;
  if (s.contains('quote') ||
      s.contains('compare') ||
      s.contains('price') ||
      s.contains('haggle') ||
      s.contains('deal') ||
      s.contains('cover')) {
    return 42;
  }
  if (s.contains('renew or switch') || s.contains('switch')) return 21;
  if (s.contains('book')) return 28;
  if (s.contains('check') || s.contains('find')) return 14;
  if (s.contains('pay')) return 7;
  return 30;
}

/// The lead times chosen for an item's steps, by step title.
Map<String, int> readStepLeads(String? json) {
  try {
    final decoded = jsonDecode(json ?? '{}');
    if (decoded is Map) {
      return {
        for (final entry in decoded.entries)
          if (entry.value is int) entry.key.toString(): entry.value as int,
      };
    }
  } on FormatException {
    // No choices saved.
  }
  return {};
}

/// How many days before the renewal [step] needs doing on this item.
int stepLeadDays(Map<String, String> fields, String step) =>
    readStepLeads(fields['stepLeads'])[step] ??
    defaultStepLeadDays(step, item: fields['title'] ?? '');

/// Lead times someone can pick for a step.
const stepLeadChoices = [0, 7, 14, 28, 42, 56, 91];

String stepLeadLabel(int days) => switch (days) {
  0 => 'On the day',
  7 => '1 week before',
  14 => '2 weeks before',
  28 => '4 weeks before',
  42 => '6 weeks before',
  56 => '2 months before',
  91 => '3 months before',
  _ when days % 7 == 0 => '${days ~/ 7} weeks before',
  _ => '$days days before',
};

/// What needs doing on an item today. [now] is the first step not done
/// whose time has come, or null when there is nothing to do yet; then
/// [upcoming] is the next step and [startsOn] the day it becomes due.
typedef StepPlan = ({String? now, String? upcoming, DateTime? startsOn});

StepPlan lifeAdminStepPlan(
  List<OccasionTask> steps,
  Map<String, String> fields, {
  DateTime? today,
}) {
  final day = today ?? DateTime.now();
  final todayOnly = DateTime(day.year, day.month, day.day);
  final due = DateTime.tryParse(fields['date'] ?? '');
  final open = steps.where((step) => !step.done).toList();
  if (open.isEmpty) return (now: null, upcoming: null, startsOn: null);
  if (due == null)
    return (now: open.first.title, upcoming: null, startsOn: null);
  DateTime startOf(OccasionTask step) =>
      DateTime(due.year, due.month, due.day - stepLeadDays(fields, step.title));
  for (final step in open) {
    if (!startOf(step).isAfter(todayOnly)) {
      return (now: step.title, upcoming: null, startsOn: null);
    }
  }
  final next = open.reduce((a, b) => startOf(b).isBefore(startOf(a)) ? b : a);
  return (now: null, upcoming: next.title, startsOn: startOf(next));
}
