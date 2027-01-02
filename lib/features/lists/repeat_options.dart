import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/item_sheet.dart';
import '../../data/task_repeat.dart';

const _units = ['day', 'week', 'month', 'year'];

String _unitOf(TaskRepeat repeat) => switch (repeat) {
  EveryDays() => 'day',
  Weekly() => 'week',
  Monthly() => 'month',
  Yearly() => 'year',
};

/// When a task first due on [first] is due after that, such as "Due Sat 2
/// Jan, then Sat 6 Feb and Sat 6 Mar".
String repeatDates(BuildContext context, TaskRepeat repeat, DateTime first) {
  final dates = MaterialLocalizations.of(context);
  final due = 'Due ${dates.formatMediumDate(first)}, then';
  if (repeat.fromDone ?? false) {
    final unit = _unitOf(repeat);
    return '$due ${repeat.every == 1 ? 'a $unit' : '${repeat.every} ${unit}s'} '
        'after you tick it off';
  }
  final second = repeat.next(first);
  return '$due ${dates.formatMediumDate(second)} and '
      '${dates.formatMediumDate(repeat.next(second))}';
}

/// Which days of the week a weekly task falls on.
class RepeatWeekdays extends StatelessWidget {
  const RepeatWeekdays({
    super.key,
    required this.repeat,
    required this.date,
    required this.onChanged,
  });

  final Weekly repeat;

  /// When it's first due, which is its day until others are chosen.
  final DateTime date;
  final ValueChanged<TaskRepeat> onChanged;

  @override
  Widget build(BuildContext context) {
    final chosen = repeat.weekdays.isEmpty ? {date.weekday} : repeat.weekdays;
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
              onChanged(Weekly(next, weeks: repeat.weeks, fromDone: false));
            },
          ),
      ],
    );
  }
}

/// Opens the panel for a repeat that daily, weekly, monthly and yearly don't
/// cover. Returns null when it's cancelled or nothing changed.
///
/// [date] is when the task is due now. One that no longer fits moves to the
/// first that does, counted from [from].
Future<TaskRepeat?> showCustomRepeat(
  BuildContext context, {
  required TaskRepeat repeat,
  required DateTime date,
  required DateTime from,
}) => showEditSheet<TaskRepeat>(
  context,
  builder: (_) => _CustomRepeat(repeat: repeat, date: date, from: from),
);

class _CustomRepeat extends StatefulWidget {
  const _CustomRepeat({
    required this.repeat,
    required this.date,
    required this.from,
  });

  final TaskRepeat repeat;
  final DateTime date;
  final DateTime from;

  @override
  State<_CustomRepeat> createState() => _CustomRepeatState();
}

class _CustomRepeatState extends State<_CustomRepeat> {
  late TaskRepeat _repeat = widget.repeat;

  bool get _changed => _repeat.value != widget.repeat.value;
  bool get _fromDone => _repeat.fromDone ?? false;

  /// When the task would first be due.
  DateTime get _first =>
      _changed ? _repeat.firstFrom(widget.from) : widget.date;

  /// Changes one part and keeps the rest. Counting from the day it's ticked
  /// off leaves no set days to fall on.
  void _change({String? unit, int? every, bool? fromDone}) {
    final repeat = _repeat;
    final number = every ?? repeat.every;
    final done = fromDone ?? _fromDone;
    setState(
      () => _repeat = switch (unit ?? _unitOf(repeat)) {
        'day' => EveryDays(number, fromDone: done),
        'week' => Weekly(
          repeat is Weekly && !done ? repeat.weekdays : const {},
          weeks: number,
          fromDone: done,
        ),
        'month' => Monthly(
          months: number,
          on: repeat is Monthly && !done ? repeat.on : null,
          fromDone: done,
        ),
        _ => Yearly(years: number, fromDone: done),
      },
    );
  }

  Widget _question(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    ),
  );

  Widget _monthDay(Monthly monthly) {
    final date = _first;
    final on = monthly.on ?? OnDate(date.day);
    void choose(MonthlyOn on) => setState(
      () => _repeat = Monthly(months: monthly.months, on: on, fromDone: false),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('A date')),
            ButtonSegment(value: true, label: Text('A weekday or weekend')),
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
            const Text('The'),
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
    final repeat = _repeat;
    final every = repeat.every;
    return EditSheet(
      title: 'Custom repeat',
      save: 'Done',
      onSave: () => Navigator.pop(context, _changed ? repeat : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _question('Every'),
          Row(
            children: [
              IconButton.outlined(
                tooltip: 'Closer together',
                onPressed: every <= 1 ? null : () => _change(every: every - 1),
                icon: const Icon(Icons.remove_rounded),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '$every',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton.outlined(
                tooltip: 'Further apart',
                onPressed: every >= TaskRepeat.maxEvery
                    ? null
                    : () => _change(every: every + 1),
                icon: const Icon(Icons.add_rounded),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  key: const ValueKey('repeat-unit'),
                  value: _unitOf(repeat),
                  items: [
                    for (final unit in _units)
                      DropdownMenuItem(
                        value: unit,
                        child: Text(every == 1 ? unit : '${unit}s'),
                      ),
                  ],
                  onChanged: (unit) => _change(unit: unit),
                ),
              ),
            ],
          ),
          if (!_fromDone)
            ...switch (repeat) {
              final Weekly weekly => [
                _question('On'),
                RepeatWeekdays(
                  repeat: weekly,
                  date: _first,
                  onChanged: (repeat) => setState(() => _repeat = repeat),
                ),
              ],
              final Monthly monthly => [_question('On'), _monthDay(monthly)],
              _ => const <Widget>[],
            },
          _question('Count the next one from'),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('The due date')),
              ButtonSegment(value: true, label: Text('The day I tick it')),
            ],
            selected: {_fromDone},
            onSelectionChanged: (value) => _change(fromDone: value.single),
          ),
          const SizedBox(height: 10),
          Text(
            _fromDone
                ? 'Ticking it off late moves the next one later too.'
                : 'Ticking it off late doesn’t move the next one.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 20),
          RepeatSummary(repeat: repeat, first: _first),
        ],
      ),
    );
  }
}

/// A repeat in words, with its next few dates.
class RepeatSummary extends StatelessWidget {
  const RepeatSummary({
    super.key,
    required this.repeat,
    required this.first,
    this.onTap,
  });

  final TaskRepeat repeat;
  final DateTime first;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tile = ListTile(
      title: Text(repeat.labelFrom(first)),
      subtitle: Text(repeatDates(context, repeat, first)),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
    return onTap == null ? SettingsGroup(children: [tile]) : tile;
  }
}
