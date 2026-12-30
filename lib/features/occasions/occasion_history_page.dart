import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/quick_add.dart';
import '../../app/text_sheet.dart';
import '../../data/app_database.dart';
import '../../data/occasion_plans.dart';
import 'gift_sheet.dart';
import 'plan_sheets.dart';

/// One past occasion or birthday: what was done and what was bought.
typedef PlanHistoryEntry = ({
  /// Sorts entries oldest first, such as the year or the occurrence number.
  int order,
  String label,

  /// The day it was, a year alone for a birthday, or empty when not known.
  String date,
  List<OccasionTask> tasks,
  String notes,
  List<HouseholdRecord> gifts,
});

/// Gifts grouped under each person's name, in the order they first appear.
/// Gifts with no person go under [unassigned].
Map<String, List<HouseholdRecord>> giftsByPerson(
  Iterable<HouseholdRecord> gifts, {
  String unassigned = 'Not for anyone yet',
}) {
  final groups = <String, List<HouseholdRecord>>{};
  for (final gift in gifts) {
    final person = (gift.fields['person'] ?? '').trim();
    (groups[person.isEmpty ? unassigned : person] ??= []).add(gift);
  }
  final missing = groups.remove(unassigned);
  return {...groups, unassigned: ?missing};
}

/// Steps back and forward through earlier years of an occasion, and takes last
/// changes to them: notes, tasks and gifts.
class OccasionHistoryPage extends StatefulWidget {
  const OccasionHistoryPage({
    super.key,
    required this.title,
    required this.entries,
    required this.reload,
    required this.onSaveTasks,
    required this.onSaveNotes,
    required this.onTickGift,
    required this.onDeleteGift,
    this.onEditGift,
    this.onAddGift,
    this.openOrder,
    this.showGifts = true,
  });

  final String title;

  /// Oldest first. The page opens on [openOrder], or the newest.
  final List<PlanHistoryEntry> entries;
  final int? openOrder;

  /// Off for gentle milestones, which don't plan gifts.
  final bool showGifts;

  /// The entries again, after a change.
  final Future<List<PlanHistoryEntry>> Function() reload;
  final Future<void> Function(PlanHistoryEntry year, List<OccasionTask> tasks)
  onSaveTasks;
  final Future<void> Function(PlanHistoryEntry year, String notes) onSaveNotes;

  /// Switches a gift between bought and not bought.
  final Future<void> Function(HouseholdRecord gift) onTickGift;
  final Future<void> Function(HouseholdRecord gift) onDeleteGift;
  final Future<void> Function(HouseholdRecord gift)? onEditGift;
  final Future<void> Function(PlanHistoryEntry year)? onAddGift;

  @override
  State<OccasionHistoryPage> createState() => _OccasionHistoryPageState();
}

class _OccasionHistoryPageState extends State<OccasionHistoryPage> {
  late var _entries = widget.entries;
  late var _index = _indexOf(widget.openOrder);
  bool _saving = false;

  int _indexOf(int? order) {
    final index = _entries.indexWhere((entry) => entry.order == order);
    return index < 0 ? _entries.length - 1 : index;
  }

  @override
  void initState() {
    super.initState();
    // The + adds to the year showing, not to the plan underneath.
    QuickAdd.register(this, () {
      if (_entries.isEmpty) return const QuickAddTarget();
      final entry = _entries[_index];
      final addGift = widget.onAddGift;
      return QuickAddTarget(
        forName: entry.label,
        onGift: !widget.showGifts || addGift == null
            ? null
            : () => _change(() => addGift(entry)),
        onTask: () => _addTask(entry),
      );
    });
  }

  @override
  void dispose() {
    QuickAdd.unregister(this);
    super.dispose();
  }

  Future<void> _change(Future<void> Function() save) async {
    if (_saving) return;
    setState(() => _saving = true);
    final order = _entries[_index].order;
    try {
      await save();
      final entries = await widget.reload();
      if (!mounted) return;
      _entries = entries;
      _index = _indexOf(order);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addTask(PlanHistoryEntry entry) async {
    final title = await editLine(context, title: 'Add task', label: 'Task');
    if (title == null || !mounted) return;
    await _change(
      () => widget.onSaveTasks(entry, [
        ...entry.tasks,
        // Most often something you did but hadn't written down.
        planTask(title, done: true),
      ]),
    );
  }

  Future<void> _editTask(PlanHistoryEntry entry, int index) async {
    final task = entry.tasks[index];
    final title = await editLine(
      context,
      title: 'Edit task',
      label: 'Task',
      initial: task.title,
    );
    if (title == null || !mounted) return;
    await _change(
      () => widget.onSaveTasks(
        entry,
        [...entry.tasks]..[index] = task.copyWith(title: title),
      ),
    );
  }

  Future<void> _editNotes(PlanHistoryEntry entry) async {
    final notes = await editNotes(context, entry.notes);
    if (notes == null || !mounted) return;
    await _change(() => widget.onSaveNotes(entry, notes));
  }

  Widget _task(PlanHistoryEntry entry, int index) {
    final task = entry.tasks[index];
    Future<void> tick() => _change(
      () => widget.onSaveTasks(
        entry,
        [...entry.tasks]..[index] = task.copyWith(done: !task.done),
      ),
    );
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 6, right: 16),
      horizontalTitleGap: 8,
      leading: Checkbox(
        semanticLabel: task.title,
        value: task.done,
        onChanged: _saving ? null : (_) => tick(),
      ),
      title: Text(task.title),
      subtitle: task.done ? null : const Text('Not done'),
      onTap: _saving
          ? null
          : () => openPlanTask(
              context,
              task,
              plan: '${widget.title}, ${entry.label}',
              onTick: tick,
              onEdit: () => _editTask(entry, index),
              onDelete: () => _change(
                () => widget.onSaveTasks(
                  entry,
                  [...entry.tasks]..removeAt(index),
                ),
              ),
            ),
    );
  }

  Widget _gift(HouseholdRecord gift) {
    final title = gift.fields['title'] ?? '';
    final bought = !isGiftOutstanding(gift);
    final edit = widget.onEditGift;
    Future<void> tick() => _change(() => widget.onTickGift(gift));
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 6, right: 16),
      horizontalTitleGap: 8,
      leading: Checkbox(
        semanticLabel: title,
        value: bought,
        onChanged: _saving || gift.fields['status'] == 'Given'
            ? null
            : (_) => tick(),
      ),
      title: Text(title),
      subtitle: Text(bought ? gift.fields['status']! : 'Not bought'),
      onTap: _saving
          ? null
          : () => openGift(
              context,
              gift,
              onTick: tick,
              onEdit: edit == null ? null : () => _change(() => edit(gift)),
              onDelete: () => _change(() => widget.onDeleteGift(gift)),
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: paper,
    appBar: AppBar(
      backgroundColor: paper,
      title: Text('${widget.title} history'),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
          children: _entries.isEmpty
              ? [Text('Nothing saved yet.', style: TextStyle(color: muted))]
              : _year(_entries[_index]),
        ),
      ),
    ),
  );

  List<Widget> _year(PlanHistoryEntry entry) {
    final bought = entry.gifts.where((gift) => !isGiftOutstanding(gift));
    final notBought = entry.gifts.where(isGiftOutstanding);
    return [
      Row(
        children: [
          IconButton.outlined(
            tooltip: 'Earlier',
            onPressed: _index == 0 ? null : () => setState(() => _index--),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                entry.label,
                textAlign: TextAlign.center,
                style: pageHeading.copyWith(fontSize: 24),
              ),
            ),
          ),
          IconButton.outlined(
            tooltip: 'Later',
            onPressed: _index == _entries.length - 1
                ? null
                : () => setState(() => _index++),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          '${_index + 1} of ${_entries.length}',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted),
        ),
      ),
      const SettingsLabel('Notes'),
      SettingsGroup(
        children: [
          ListTile(
            title: Text(
              entry.notes.isEmpty
                  ? 'Add notes to look back on next time'
                  : entry.notes,
              style: entry.notes.isEmpty ? TextStyle(color: muted) : null,
            ),
            trailing: Icon(
              entry.notes.isEmpty
                  ? Icons.add_rounded
                  : Icons.chevron_right_rounded,
              size: 20,
            ),
            onTap: _saving ? null : () => _editNotes(entry),
          ),
        ],
      ),
      if (widget.showGifts) ...[
        const SettingsLabel('Gifts'),
        if (entry.gifts.isEmpty)
          Text(
            widget.onAddGift == null
                ? 'No gifts saved.'
                : 'No gifts saved. Tap + to add one.',
            style: TextStyle(color: muted),
          )
        else
          for (final MapEntry(key: person, value: gifts) in giftsByPerson([
            ...bought,
            ...notBought,
          ]).entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SettingsGroup(
                children: [
                  ListTile(
                    dense: true,
                    title: Text(
                      person,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  for (final gift in gifts) _gift(gift),
                ],
              ),
            ),
      ],
      const SettingsLabel('Tasks'),
      if (entry.tasks.isEmpty)
        Text(
          'No tasks saved. Tap + to add one.',
          style: TextStyle(color: muted),
        )
      else
        SettingsGroup(
          children: [
            for (final done in [true, false])
              for (var index = 0; index < entry.tasks.length; index++)
                if (entry.tasks[index].done == done) _task(entry, index),
          ],
        ),
    ];
  }
}
