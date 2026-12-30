import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';

const americanDatesKey = 'americanDates';

/// Whether dates read the American way ("Dec 24") rather than the British
/// way ("24 Dec"). The app rebuilds when it changes.
final americanDates = ValueNotifier<bool>(false);

/// The locale the app's dates and date pickers follow.
Locale get dateLocale =>
    americanDates.value ? const Locale('en', 'US') : const Locale('en', 'GB');

/// British dates unless chosen in settings, or the phone is set to the US
/// and nothing has been chosen yet.
Future<bool> loadAmericanDates(AppDatabase database) async =>
    switch (await database.readSetting(americanDatesKey)) {
      'yes' => true,
      'no' => false,
      _ => PlatformDispatcher.instance.locale.countryCode == 'US',
    };

Future<void> saveAmericanDates(AppDatabase database, bool on) async {
  await database.writeSetting(americanDatesKey, on ? 'yes' : 'no');
  americanDates.value = on;
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Tue 16 Dec", or "Tue, Dec 16" with American dates.
String shortDayDate(DateTime date) {
  final day = _weekdays[date.weekday - 1];
  final month = _months[date.month - 1];
  return americanDates.value
      ? '$day, $month ${date.day}'
      : '$day ${date.day} $month';
}

/// [shortDayDate] for something that's kept, such as a printed list, with the
/// year once the date is far enough from [today] to be mistaken.
String datedFrom(DateTime date, DateTime today) {
  final near = date.difference(today).inDays.abs() < 300;
  return near
      ? shortDayDate(date)
      : '${shortDayDate(date)}${americanDates.value ? ',' : ''} ${date.year}';
}
