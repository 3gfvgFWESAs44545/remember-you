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
