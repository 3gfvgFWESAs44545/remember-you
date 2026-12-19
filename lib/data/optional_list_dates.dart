import 'dart:convert';

List<String> visitDates(Map<String, String> fields) {
  try {
    final dates = jsonDecode(fields['visitDates'] ?? '[]');
    return dates is List
        ? (dates
              .whereType<String>()
              .where((date) => DateTime.tryParse(date) != null)
              .toList()
            ..sort())
        : [];
  } on FormatException {
    return [];
  }
}

String catchUpSuggestion(String person, int recordId) => switch (recordId % 3) {
  0 => 'Ask $person if they’d like to catch up over coffee.',
  1 => 'See if $person is free for a walk together.',
  _ => 'Invite $person to lunch or a quick call.',
};

bool taskReminderApplies(
  Map<String, String> fields, {
  required bool household,
  String? login,
}) {
  if (fields['complete'] == 'yes') return false;
  if (!household) return true;
  return login != null &&
      login.isNotEmpty &&
      fields['assignedTo']?.toLowerCase() == login.toLowerCase();
}
