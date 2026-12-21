DateTime nextBirthday(DateTime birthday, DateTime now) {
  DateTime inYear(int year) {
    final lastDay = DateTime(year, birthday.month + 1, 0).day;
    return DateTime(
      year,
      birthday.month,
      birthday.day > lastDay ? lastDay : birthday.day,
    );
  }

  final today = DateTime(now.year, now.month, now.day);
  final thisYear = inYear(today.year);
  return thisYear.isBefore(today) ? inYear(today.year + 1) : thisYear;
}
