import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/task_repeat.dart';

/// The choices for a task that repeats: how often, whether it keeps to a
/// schedule, and which days it falls on.
class RepeatOptions extends StatelessWidget {
  const RepeatOptions({
    super.key,
    required this.repeat,
    required this.date,
    required this.onChanged,
  });

  final TaskRepeat repeat;

  /// When the task is first due. A weekly or monthly task falls on the same
  /// day until another is chosen.
  final DateTime date;
  final ValueChanged<TaskRepeat> onChanged;

  bool get _fromDone => repeat.fromDone ?? false;

  /// [repeat] with a different number of weeks, say, or way of counting.
  /// Counting from the day it's ticked off leaves no set days to fall on.
  TaskRepeat _with({int? every, bool? fromDone}) {
    final number = every ?? repeat.every;
    final done = fromDone ?? _fromDone;
    return switch (repeat) {
      EveryDays() => EveryDays(number, fromDone: done),
      Weekly(:final weekdays) => Weekly(
        done ? const {} : weekdays,
        weeks: number,
        fromDone: done,
      ),
      Monthly(:final on) => Monthly(
        months: number,
        on: done ? null : on,
        fromDone: done,
      ),
      Yearly() => Yearly(years: number, fromDone: done),
    };
  }

  String get _unit {
    final unit = switch (repeat) {
      EveryDays() => 'day',
      Weekly() => 'week',
      Monthly() => 'month',
      Yearly() => 'year',
    };
    return repeat.every == 1 ? unit : '${repeat.every} ${unit}s';
  }

  Widget _weekdays(Weekly weekly) {
    final chosen = weekly.weekdays.isEmpty ? {date.weekday} : weekly.weekdays;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var day = 1; day <= 7; day++)
          FilterChip(
            label: Text(Weekly.names[day - 1].substring(0, 3)),
            tooltip: Weekly.names[day - 1],
            selected: chosen.contains(day),
            showCheckmark: false,
            onSelected: (on) {
              final next = {...chosen};
              on ? next.add(day) : next.remove(day);
              if (next.isEmpty) return;
              onChanged(Weekly(next, weeks: weekly.weeks, fromDone: false));
            },
          ),
      ],
    );
  }

  Widget _monthDay(Monthly monthly) {
    final on = monthly.on ?? OnDate(date.day);
    void choose(MonthlyOn on) =>
        onChanged(Monthly(months: monthly.months, on: on, fromDone: false));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('On a date')),
            ButtonSegment(value: true, label: Text('Weekday or weekend')),
          ],
          selected: {on is OnWeekday},
          onSelectionChanged: (value) => choose(
            value.single
                ? OnWeekday(
                    (date.day - 1) ~/ 7 + 1,
                    date.weekday >= DateTime.saturday
                        ? OnWeekday.weekend
                        : date.weekday,
                  )
                : OnDate(date.day),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Text('On the '),
            const SizedBox(width: 6),
            ...switch (on) {
              OnDate(:final day) => [
                Expanded(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    key: const ValueKey('repeat-date'),
                    value: day,
                    menuMaxHeight: 360,
                    items: [
                      for (var day = 1; day <= OnDate.last; day++)
                        DropdownMenuItem(
                          value: day,
                          child: Text(OnDate(day).label),
                        ),
                    ],
                    onChanged: (day) => choose(OnDate(day!)),
                  ),
                ),
              ],
              OnWeekday(:final week, :final weekday) => [
                Expanded(
                  flex: 2,
                  child: DropdownButton<int>(
                    isExpanded: true,
                    key: const ValueKey('repeat-week'),
                    value: week,
                    items: [
                      for (final MapEntry(:key, :value)
                          in OnWeekday.weeks.entries)
                        DropdownMenuItem(value: key, child: Text(value)),
                    ],
                    onChanged: (week) => choose(OnWeekday(week!, weekday)),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: 3,
                  child: DropdownButton<int>(
                    isExpanded: true,
                    key: const ValueKey('repeat-weekday'),
                    value: weekday,
                    items: [
                      const DropdownMenuItem(
                        value: OnWeekday.weekend,
                        child: Text('weekend'),
                      ),
                      for (final (index, name) in Weekly.names.indexed)
                        DropdownMenuItem(value: index + 1, child: Text(name)),
                    ],
                    onChanged: (weekday) => choose(OnWeekday(week, weekday!)),
                  ),
                ),
              ],
            },
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dates = MaterialLocalizations.of(context);
    final second = repeat.next(date);
    final upcoming = [
      date,
      second,
      repeat.next(second),
    ].map(dates.formatShortMonthDay).join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Every $_unit')),
              IconButton(
                tooltip: 'Closer together',
                onPressed: repeat.every <= 1
                    ? null
                    : () => onChanged(_with(every: repeat.every - 1)),
                icon: const Icon(Icons.remove_rounded),
              ),
              IconButton(
                tooltip: 'Further apart',
                onPressed: repeat.every >= TaskRepeat.maxEvery
                    ? null
                    : () => onChanged(_with(every: repeat.every + 1)),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('On a schedule')),
              ButtonSegment(value: true, label: Text('After it’s done')),
            ],
            selected: {_fromDone},
            onSelectionChanged: (value) =>
                onChanged(_with(fromDone: value.single)),
          ),
          if (!_fromDone)
            ...switch (repeat) {
              final Weekly weekly => [
                const SizedBox(height: 12),
                _weekdays(weekly),
              ],
              final Monthly monthly => [
                const SizedBox(height: 12),
                _monthDay(monthly),
              ],
              _ => const <Widget>[],
            },
          const SizedBox(height: 10),
          Text(
            _fromDone
                ? 'The next one is counted from the day you tick it off.'
                : 'Due $upcoming and so on, even if you tick one off late.',
            style: TextStyle(color: muted),
          ),
        ],
      ),
    );
  }
}
