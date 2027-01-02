import 'package:material_ui/material_ui.dart';

import '../../app/painted_tile.dart';
import '../../app/date_style.dart';
import '../../app/design.dart';
import '../../app/item_sheet.dart';
import '../../app/palette.dart';
import '../../app/repeat_options.dart';
import '../../app/sheet.dart';
import '../../data/keep_in_touch.dart';
import '../../data/app_database.dart';
import '../../log_error.dart';

Color get _amber => inkFor(const Color(0xff8a6512));

/// The painted icon for a way of catching up.
String catchUpArt(CatchUpWay way) => switch (way) {
  CatchUpWay.saw => 'met-up',
  CatchUpWay.called => 'called',
  CatchUpWay.messaged => 'messaged',
  CatchUpWay.video => 'video',
};

/// Pine while there's time, amber in the last week, coral once overdue.
Color keepInTouchColour(KeepInTouch keep, DateTime today) {
  final left = keep.daysLeft(today) ?? keep.gapDays;
  if (left < 0) return coral;
  if (left <= 7) return _amber;
  return pine;
}

/// "Overdue", "Due today", "Due Mon" or "In 5 weeks".
String keepInTouchStatus(KeepInTouch keep, DateTime today) {
  final left = keep.daysLeft(today);
  final due = keep.due;
  if (left == null || due == null) return '';
  if (left < 0) return 'Overdue';
  if (left == 0) return 'Due today';
  if (left == 1) return 'Due tomorrow';
  if (left < 7) {
    return 'Due ${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][due.weekday - 1]}';
  }
  if (left < 14) return 'In $left days';
  if (left < 63) return 'In ${left ~/ 7} weeks';
  return 'In ${left ~/ 30} months';
}

/// Whose catch-up is soonest, most overdue first.
List<MapEntry<int, KeepInTouch>> byDue(
  Map<int, KeepInTouch> keep,
  DateTime today,
) => keep.entries.toList()
  ..sort(
    (a, b) => (a.value.daysLeft(today) ?? 9999).compareTo(
      b.value.daysLeft(today) ?? 9999,
    ),
  );

class KeepInTouchAvatar extends StatelessWidget {
  const KeepInTouchAvatar(this.name, {super.key, this.size = 42, this.ring});

  final String name;
  final double size;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+'));
    final initials = parts.isEmpty || parts.first.isEmpty
        ? '?'
        : parts.length == 1
        ? parts.first[0].toUpperCase()
        : '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AreaColour.lists.background,
        border: ring == null ? null : Border.all(color: ring!, width: 2.5),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: AreaColour.lists.foreground,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.34,
        ),
      ),
    );
  }
}

/// One person in People's Keep in touch section.
class KeepInTouchRow extends StatelessWidget {
  const KeepInTouchRow({
    super.key,
    required this.name,
    required this.keep,
    required this.today,
    required this.onTap,
  });

  final String name;
  final KeepInTouch keep;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colour = keepInTouchColour(keep, today);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            KeepInTouchAvatar(name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        keepInTouchStatus(keep, today),
                        style: TextStyle(
                          color: colour,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '${lastCatchUpLabel(keep, today)} · '
                    '${keepInTouchGapLabel(keep.gapDays).toLowerCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: keep.progress(today),
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                    backgroundColor: track,
                    color: colour,
                    semanticsLabel: 'Time since you caught up with $name',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The card on someone's page: when you last caught up, and buttons to log it.
class KeepInTouchCard extends StatelessWidget {
  const KeepInTouchCard({
    super.key,
    required this.firstName,
    required this.keep,
    required this.today,
    required this.onLog,
    required this.onEdit,
  });

  final String firstName;
  final KeepInTouch keep;
  final DateTime today;
  final ValueChanged<CatchUpWay> onLog;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colour = keepInTouchColour(keep, today);
    final left = keep.daysLeft(today) ?? keep.gapDays;
    final heading = left < 0
        ? 'KEEP IN TOUCH · OVERDUE'
        : left == 0
        ? 'KEEP IN TOUCH · DUE TODAY'
        : left <= 7
        ? 'KEEP IN TOUCH · DUE IN $left ${left == 1 ? 'DAY' : 'DAYS'}'
        : 'KEEP IN TOUCH';
    final entry = keep.lastEntry;
    final title = entry == null
        ? 'No catch-ups with $firstName logged yet'
        : '${switch (entry.how) {
            CatchUpWay.saw => 'Last saw $firstName',
            CatchUpWay.called => 'Last called $firstName',
            CatchUpWay.messaged => 'Last messaged $firstName',
            CatchUpWay.video => 'Last video call with $firstName',
          }} ${agoLabel(entry.date, today)}';
    final over = -left;
    return Container(
      key: const ValueKey('keep-in-touch-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: porcelain,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const PaintedTile('keep-in-touch', size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      heading,
                      style: TextStyle(
                        color: colour,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Keep in touch settings for $firstName',
                icon: const Icon(Icons.more_horiz_rounded),
                onPressed: onEdit,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Aim: ${keepInTouchGapLabel(keep.gapDays).toLowerCase()}',
                  style: TextStyle(color: muted, fontSize: 13),
                ),
              ),
              Text(
                over > 0
                    ? over < 14
                          ? '$over ${over == 1 ? 'day' : 'days'} over'
                          : '${over ~/ 7} weeks over'
                    : keep.due == null
                    ? ''
                    : 'Due ${shortDayDate(keep.due!)}',
                style: TextStyle(color: muted, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: keep.progress(today),
            minHeight: 7,
            borderRadius: BorderRadius.circular(4),
            backgroundColor: track,
            color: colour,
          ),
          const SizedBox(height: 14),
          const Text(
            'Caught up? Log it',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (index, way) in CatchUpWay.values.indexed) ...[
                if (index > 0) const SizedBox(width: 8),
                Expanded(
                  child: Material(
                    color: AreaColour.lists.background,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      key: ValueKey('log-${way.name}'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onLog(way),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          children: [
                            PaintedTile(catchUpArt(way), size: 34),
                            const SizedBox(height: 4),
                            FittedBox(
                              child: Text(
                                way == CatchUpWay.video ? 'Video' : way.label,
                                style: TextStyle(
                                  color: AreaColour.lists.foreground,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Asks how and when you caught up, with an optional note, then saves it.
/// Returns true once logged.
Future<bool> showLogCatchUp(
  BuildContext context,
  AppDatabase database, {
  required HouseholdRecord person,
  required KeepInTouch keep,
  CatchUpWay how = CatchUpWay.saw,
}) async {
  final saved = await showSheet<bool>(
    context,
    useSafeArea: true,
    builder: (_) => _LogCatchUpSheet(
      database: database,
      person: person,
      keep: keep,
      how: how,
    ),
  );
  return saved ?? false;
}

class _LogCatchUpSheet extends StatefulWidget {
  const _LogCatchUpSheet({
    required this.database,
    required this.person,
    required this.keep,
    required this.how,
  });

  final AppDatabase database;
  final HouseholdRecord person;
  final KeepInTouch keep;
  final CatchUpWay how;

  @override
  State<_LogCatchUpSheet> createState() => _LogCatchUpSheetState();
}

class _LogCatchUpSheetState extends State<_LogCatchUpSheet> {
  late var _how = widget.how;
  var _date = DateUtils.dateOnly(DateTime.now());
  final _note = TextEditingController();
  var _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.database.logCatchUp(
        widget.person.id,
        _date,
        _how,
        _note.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error, stack) {
      logError(error, stack);
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not log that catch-up.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = DateUtils.addDaysToDate(today, -1);
    final counts = widget.keep.counts.contains(_how);
    final next = DateUtils.addDaysToDate(_date, widget.keep.gapDays);
    final name = widget.person.fields['title'] ?? '';
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                KeepInTouchAvatar(name, size: 44),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'How did you catch up?',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (final (index, way) in CatchUpWay.values.indexed) ...[
                  if (index > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      selected: _how == way,
                      button: true,
                      child: Material(
                        color: _how == way
                            ? Theme.of(context).colorScheme.primaryContainer
                            : sheetCard,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: _how == way
                                ? Theme.of(context).colorScheme.primary
                                : sheetRule,
                            width: 1.5,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => setState(() => _how = way),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Column(
                              children: [
                                PaintedTile(catchUpArt(way), size: 38),
                                const SizedBox(height: 6),
                                FittedBox(
                                  child: Text(
                                    way.label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SettingsLabel('When'),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Today'),
                  selected: _date == today,
                  onSelected: (_) => setState(() => _date = today),
                ),
                ChoiceChip(
                  label: const Text('Yesterday'),
                  selected: _date == yesterday,
                  onSelected: (_) => setState(() => _date = yesterday),
                ),
                ChoiceChip(
                  label: Text(
                    _date == today || _date == yesterday
                        ? 'Pick a date'
                        : shortDayDate(_date),
                  ),
                  selected: _date != today && _date != yesterday,
                  onSelected: (_) async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(today.year - 5),
                      lastDate: today,
                    );
                    if (picked != null) setState(() => _date = picked);
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Anything to remember? (optional)',
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.notifications_none_rounded, size: 18, color: muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    counts
                        ? 'Next nudge: ${shortDayDate(next)}'
                        : '${_how.countsLabel} don’t count for $name, so '
                              'this won’t reset the reminder.',
                    style: TextStyle(color: muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text('Log catch-up'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Recent catch-ups on someone's page.
class CatchUpHistory extends StatelessWidget {
  const CatchUpHistory({super.key, required this.entries});

  final List<CatchUpEntry> entries;

  @override
  Widget build(BuildContext context) => SettingsGroup(
    children: [
      for (final entry in entries)
        ListTile(
          leading: PaintedTile(catchUpArt(entry.how), size: 34),
          title: Text(entry.note.isEmpty ? entry.how.label : entry.note),
          subtitle: entry.note.isEmpty ? null : Text(entry.how.label),
          trailing: Text(
            shortDayDate(entry.date),
            style: TextStyle(color: muted),
          ),
        ),
    ],
  );
}

/// Asks how often to keep in touch when none of [keepInTouchGaps] fit.
/// Returns a number of days, or null when it's cancelled.
Future<int?> pickKeepInTouchGap(BuildContext context, int days) =>
    showEditSheet<int>(context, builder: (_) => _GapPicker(days: days));

class _GapPicker extends StatefulWidget {
  const _GapPicker({required this.days});

  final int days;

  @override
  State<_GapPicker> createState() => _GapPickerState();
}

class _GapPickerState extends State<_GapPicker> {
  late int _count = splitGap(widget.days).count;
  late GapUnit _unit = splitGap(widget.days).unit;

  @override
  Widget build(BuildContext context) => EditSheet(
    title: 'How often?',
    save: 'Done',
    onSave: () => Navigator.pop(context, _count * _unit.days),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EveryPicker(
          count: _count,
          most: _unit.most,
          unit: _unit.name,
          units: [for (final unit in GapUnit.values) unit.name],
          onChanged: (chosen, name) => setState(() {
            _unit = GapUnit.values.byName(name);
            _count = chosen > _unit.most ? _unit.most : chosen;
          }),
        ),
        const SizedBox(height: 12),
        Text(
          'Counted from when you last caught up.',
          style: TextStyle(color: muted),
        ),
      ],
    ),
  );
}
