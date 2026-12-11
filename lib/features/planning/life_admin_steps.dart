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
