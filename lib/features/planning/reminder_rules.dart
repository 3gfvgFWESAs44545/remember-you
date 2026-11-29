import '../../data/shopping_database.dart';

const defaultReminderStages = [30, 14, 7];

const renewalReminderTypes = {
  'car insurance': 'carInsurance',
  'mot': 'mot',
  'vehicle tax': 'vehicleTax',
  'boiler service': 'boilerService',
  'home insurance': 'homeInsurance',
  'broadband deal ends': 'broadband',
  'mobile contract ends': 'mobileContract',
  'passport expiry': 'passport',
  'pet insurance': 'petInsurance',
};

String reminderCategory(RecordKind kind, Map<String, String> fields) =>
    switch (kind) {
      RecordKind.people => 'birthdays',
      RecordKind.renewals =>
        renewalReminderTypes[fields['title']?.trim().toLowerCase()] ??
            'renewals',
      _ => 'occasions',
    };

List<int>? parseReminderStages(String? value) {
  if (value == null) return null;
  if (value == 'off') return const [];
  final stages = value.split(',').map(int.tryParse).toList();
  if (stages.any((stage) => stage == null || stage < 0 || stage > 365)) {
    return null;
  }
  return stages.cast<int>().toSet().toList()..sort((a, b) => b.compareTo(a));
}

Future<List<int>> reminderStages(
  ShoppingDatabase database,
  RecordKind kind,
  Map<String, String> fields,
) async {
  final override = parseReminderStages(fields['reminderStages']);
  if (override != null) return override;
  final specific = await database.readSetting(
    'reminderStages.${reminderCategory(kind, fields)}',
  );
  final general = kind == RecordKind.renewals
      ? await database.readSetting('reminderStages.renewals')
      : null;
  final configured =
      parseReminderStages(specific) ?? parseReminderStages(general);
  if (configured != null) return configured;
  if (fields['reminderStages'] == 'inherit') return defaultReminderStages;
  // Preserve the previous reminder for records with an existing lead time.
  final lead = fields['lead'];
  if (lead == 'On the day') return const [0];
  final days = int.tryParse((lead ?? '').split(' ').first);
  return days != null && days >= 0 && days <= 365
      ? [days]
      : defaultReminderStages;
}
