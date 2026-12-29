import 'package:material_ui/material_ui.dart';

import '../../app/date_style.dart';
import '../../data/occasion_calendar.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// The year saved for a birthday whose year isn't known. Ages are only shown
/// for years after it.
const unknownBirthYear = 1900;

/// What a person's `date` stores for the birthday typed into
/// [BirthdayFields], or null without both a day and a month.
String? birthdayValue(int? day, int? month, String yearText) {
  if (day == null || month == null) return null;
  final year = int.tryParse(yearText.trim()) ?? unknownBirthYear;
  final lastDay = DateTime(year, month + 1, 0).day;
  return dateValue(DateTime(year, month, day > lastDay ? lastDay : day));
}

/// Day, month and year for a birthday. The year can be left blank.
class BirthdayFields extends StatelessWidget {
  const BirthdayFields({
    super.key,
    required this.day,
    required this.month,
    required this.year,
    required this.onDay,
    required this.onMonth,
    this.yearLabel = 'Year',
  });

  final int? day;
  final int? month;
  final TextEditingController year;
  final ValueChanged<int?> onDay;
  final ValueChanged<int?> onMonth;
  final String yearLabel;

  Widget get _dayField => SizedBox(
    width: 92,
    child: DropdownButtonFormField<int>(
      // A new key shows a birthday filled in from somewhere else.
      key: ValueKey('birthday-day-$day'),
      initialValue: day,
      decoration: const InputDecoration(labelText: 'Day'),
      items: [
        for (var day = 1; day <= 31; day++)
          DropdownMenuItem(value: day, child: Text('$day')),
      ],
      onChanged: onDay,
    ),
  );

  Widget get _monthField => Expanded(
    child: DropdownButtonFormField<int>(
      key: ValueKey('birthday-month-$month'),
      initialValue: month,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Month'),
      items: [
        for (final (index, month) in _months.indexed)
          DropdownMenuItem(value: index + 1, child: Text(month)),
      ],
      onChanged: onMonth,
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    children: [
      // Day first, or month first with American dates.
      ...?(americanDates.value ? null : [_dayField, const SizedBox(width: 10)]),
      _monthField,
      ...?(americanDates.value ? [const SizedBox(width: 10), _dayField] : null),
      const SizedBox(width: 10),
      SizedBox(
        width: 96,
        child: TextField(
          controller: year,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: InputDecoration(labelText: yearLabel, counterText: ''),
        ),
      ),
    ],
  );
}
