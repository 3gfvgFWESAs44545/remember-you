import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/quick_add.dart';

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../data/app_database.dart';
import 'occasion_art.dart';
import 'occasion_history_page.dart';
import 'occasion_starter_checklists.dart';
import '../../data/occasion_gift_people.dart';
import '../../data/occasion_plans.dart';
import '../../data/milestones.dart';
import '../../data/task_repeat.dart';

class OccasionPlanPage extends StatefulWidget {
  const OccasionPlanPage({
    super.key,
    required this.database,
    required int occasionId,
    required this.onEdit,
    required this.onComplete,
    required this.onDelete,
    required this.onAddGift,
    this.onAddGiftFor,
    this.onEditGift,
    this.onRecordsChanged,
  }) : recordId = occasionId,
       onOpenPerson = null,
       isBirthday = false;

  const OccasionPlanPage.birthday({
    super.key,
    required this.database,
    required int personId,
    required this.onOpenPerson,
    required this.onAddGift,
    this.onEditGift,
    this.onRecordsChanged,
  }) : recordId = personId,
       onAddGiftFor = null,
       onEdit = null,
       onComplete = null,
       onDelete = null,
       isBirthday = true;

  final AppDatabase database;
  final int recordId;
  final bool isBirthday;
  final Future<void> Function(HouseholdRecord)? onEdit;
  final Future<void> Function(HouseholdRecord)? onComplete;
  final Future<void> Function(HouseholdRecord)? onDelete;
  final Future<void> Function(HouseholdRecord)? onOpenPerson;
  final Future<void> Function(HouseholdRecord, DateTime?) onAddGift;

  /// Adds a gift at this occasion for someone on its list.
  final Future<void> Function(HouseholdRecord occasion, HouseholdRecord person)?
  onAddGiftFor;

  /// Opens a gift's editor. The plan page deletes gifts itself.
  final Future<void> Function(HouseholdRecord gift)? onEditGift;
  final Future<void> Function()? onRecordsChanged;

  @override
  State<OccasionPlanPage> createState() => _OccasionPlanPageState();
}

class _OccasionPlanPageState extends State<OccasionPlanPage> {
  late var _plan = _load();
  late final StreamSubscription<void> _updates;
  bool _saving = false;
  bool _tasksOpen = true;
  bool _giftsOpen = true;

  /// What the bottom bar's + adds here: a gift or a task on this plan.
  QuickAddTarget _quickAdd = const QuickAddTarget();

  @override
  void initState() {
    super.initState();
    _updates = widget.database.sharedUpdates.listen((_) => _refresh());
    QuickAdd.register(this, () => _quickAdd);
  }

  @override
  void dispose() {
    QuickAdd.unregister(this);
    _updates.cancel();
    super.dispose();
  }

  Future<
    ({
      HouseholdRecord? record,
      List<HouseholdRecord> gifts,
      List<HouseholdRecord> people,
      List<HouseholdRecord> tasks,
    })
  >
  _load() async {
    final records = await widget.database.loadRecords(
      widget.isBirthday ? RecordKind.people : RecordKind.occasions,
    );
    final gifts = await widget.database.loadRecords(RecordKind.gifts);
    // Who you buy for at an occasion comes from People, and their automatic
    // gift tasks from Tasks.
    final people = widget.isBirthday
        ? const <HouseholdRecord>[]
        : await widget.database.loadRecords(RecordKind.people);
    final tasks = widget.isBirthday
        ? const <HouseholdRecord>[]
        : await widget.database.loadRecords(RecordKind.tasks);
    return (
      people: people,
      tasks: tasks,
      record: records
          .where((record) => record.id == widget.recordId)
          .firstOrNull,
      gifts: gifts
          .where(
            (gift) => widget.isBirthday
                ? plannedBirthdayGiftYear(gift, widget.recordId) != null
                : gift.fields['occasionId'] == '${widget.recordId}',
          )
          .toList(),
    );
  }

  void _refresh() {
    if (mounted) {
      setState(() {
        _plan = _load();
      });
    }
  }

  Future<void> _change(Future<void> Function() operation) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await operation();
      await widget.onRecordsChanged?.call();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StaleRecordException
                  ? 'This plan changed. Review the latest version and try again.'
                  : 'Could not save the plan. Try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        _refresh();
      }
    }
  }

  Future<void> _saveTasks(
    HouseholdRecord record,
    DateTime? birthday,
    List<OccasionTask> tasks,
  ) => _change(() async {
    if (birthday != null &&
        birthdayPlanDate(record, DateTime.now())?.year != birthday.year) {
      throw const StaleRecordException();
    }
    // Keep last year's birthday checklist for History before starting a
    // new year's.
    final savedYear = int.tryParse(record.fields['birthdayTaskYear'] ?? '');
    final lastYear =
        birthday != null && savedYear != null && savedYear < birthday.year
        ? readOccasionTasks(record.fields['birthdayTasks'])
        : const <OccasionTask>[];
    await widget.database.saveRecord(
      birthday == null ? RecordKind.occasions : RecordKind.people,
      {
        ...record.fields,
        if (birthday == null) 'tasks': writeOccasionTasks(tasks),
        if (birthday != null) ...{
          'birthdayTaskYear': '${birthday.year}',
          'birthdayTasks': writeOccasionTasks(tasks),
        },
        if (lastYear.isNotEmpty)
          'birthdayTaskHistory': writePlanHistory(
            readPlanHistory(record.fields['birthdayTaskHistory']),
            (order: savedYear!, date: '$savedYear', tasks: lastYear),
          ),
      },
      id: record.id,
      expected: record.fields,
    );
  });

  Future<void> _addTask(
    List<OccasionTask> tasks,
    Future<void> Function(List<OccasionTask>) saveTasks,
  ) async {
    final title = await showDialog<String>(
      context: context,
      builder: (_) => const _TaskDialog(),
    );
    if (title == null || !mounted) return;
    await saveTasks([...tasks, (title: title, done: false)]);
  }

  Widget _task(
    List<OccasionTask> tasks,
    int index,
    Future<void> Function(List<OccasionTask>) saveTasks,
  ) {
    final task = tasks[index];
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        task.title,
        style: TextStyle(
          decoration: task.done ? TextDecoration.lineThrough : null,
          color: task.done ? inkFor(const Color(0xff536158)) : ink,
        ),
      ),
      value: task.done,
      onChanged: _saving
          ? null
          : (checked) => saveTasks(
              [...tasks]..[index] = (title: task.title, done: checked ?? false),
            ),
      secondary: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Edit ${task.title}',
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: _saving
                ? null
                : () async {
                    final result = await showDialog<String>(
                      context: context,
                      builder: (_) => _TaskDialog(initial: task.title),
                    );
                    if (result == null || !mounted) return;
                    final updated = [...tasks];
                    if (result.isEmpty) {
                      updated.removeAt(index);
                    } else {
                      updated[index] = (title: result, done: task.done);
                    }
                    await saveTasks(updated);
                  },
          ),
          IconButton(
            tooltip: 'Delete ${task.title}',
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
            onPressed: _saving
                ? null
                : () => saveTasks([...tasks]..removeAt(index)),
          ),
        ],
      ),
    );
  }

  Widget _gift(HouseholdRecord gift, {GiftPerson? forPerson}) {
    final fields = gift.fields;
    final outstanding = isGiftOutstanding(gift);
    final given = fields['status'] == 'Given';
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        fields['title']!,
        style: TextStyle(
          decoration: outstanding ? null : TextDecoration.lineThrough,
          color: outstanding ? ink : inkFor(const Color(0xff536158)),
        ),
      ),
      subtitle: Text(
        [
          if (outstanding) 'Idea',
          if (!outstanding) given ? 'Given' : 'Bought',
          if (widget.isBirthday &&
              (fields['visibility'] == 'Private surprise' ||
                  fields['visibility'] == 'Household'))
            fields['visibility']!,
        ].join(' · '),
      ),
      value: !outstanding,
      onChanged: _saving || given
          ? null
          : (_) => _change(() async {
              await widget.database.saveRecord(
                RecordKind.gifts,
                {...fields, 'status': outstanding ? 'Bought' : 'To buy'},
                id: gift.id,
                expected: fields,
              );
              // Buying their gift ticks off the "Arrange and buy a gift"
              // task in Tasks too, so its reminders stop.
              final task = forPerson?.task;
              if (task == null) return;
              final otherBought = forPerson!.gifts.any(
                (other) => other.id != gift.id && !isGiftOutstanding(other),
              );
              if (outstanding && !forPerson.taskDone) {
                await _setGiftTaskDone(task, true);
              } else if (!outstanding && forPerson.taskDone && !otherBought) {
                await _setGiftTaskDone(task, false);
              }
            }),
      secondary: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.onEditGift case final edit?)
            IconButton(
              tooltip: 'Edit ${fields['title']}',
              icon: const Icon(Icons.edit_outlined, size: 20),
              onPressed: _saving ? null : () => _change(() => edit(gift)),
            ),
          IconButton(
            tooltip: 'Delete ${fields['title']}',
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
            onPressed: _saving ? null : () => _deleteGift(gift),
          ),
        ],
      ),
    );
  }

  Future<void> _setGiftTaskDone(HouseholdRecord task, bool done) => done
      ? completeTask(widget.database, task, repeatFromDone: false)
      : widget.database.saveRecord(
          RecordKind.tasks,
          {...task.fields, 'complete': 'no', 'completedAt': ''},
          id: task.id,
          expected: task.fields,
        );

  /// Someone on the occasion's list with no gift saved yet.
  Widget _noGiftYet(HouseholdRecord occasion, GiftPerson entry) {
    final name = entry.person.fields['title']!;
    final task = entry.task;
    final done = entry.taskDone;
    final addGift = widget.onAddGiftFor;
    final add = addGift == null
        ? null
        : TextButton.icon(
            onPressed: _saving
                ? null
                : () => _change(() => addGift(occasion, entry.person)),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add gift'),
          );
    final title = Text(
      done ? 'Sorted' : 'Still to buy',
      style: TextStyle(
        decoration: done ? TextDecoration.lineThrough : null,
        color: done ? inkFor(const Color(0xff536158)) : ink,
      ),
    );
    final subtitle = Text(
      done ? 'Gift task ticked off' : 'No gift picked for $name yet',
    );
    if (task == null) {
      return ListTile(
        key: ValueKey('no-gift-${entry.person.id}'),
        leading: Icon(Icons.card_giftcard_outlined, color: muted),
        title: title,
        subtitle: subtitle,
        trailing: add,
      );
    }
    return CheckboxListTile(
      key: ValueKey('no-gift-${entry.person.id}'),
      controlAffinity: ListTileControlAffinity.leading,
      title: title,
      subtitle: subtitle,
      value: done,
      onChanged: _saving
          ? null
          : (checked) =>
                _change(() => _setGiftTaskDone(task, checked ?? false)),
      secondary: add,
    );
  }

  Future<void> _deleteGift(HouseholdRecord gift) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${gift.fields['title']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: coral),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _change(
      () => widget.database.deleteRecord(
        RecordKind.gifts,
        gift.id,
        expected: gift.fields,
      ),
    );
  }

  Future<void> _editNotes(HouseholdRecord record, String key) async {
    final notes = await showDialog<String>(
      context: context,
      builder: (_) => _NotesDialog(initial: record.fields[key] ?? ''),
    );
    if (notes == null || !mounted) return;
    await _change(
      () => widget.database.saveRecord(
        widget.isBirthday ? RecordKind.people : RecordKind.occasions,
        {...record.fields, key: notes},
        id: record.id,
        expected: record.fields,
      ),
    );
  }

  /// Earlier years, oldest first, from saved checklists and earlier gifts.
  List<PlanHistoryEntry> _historyEntries(
    HouseholdRecord record,
    String title,
    int current,
    List<HouseholdRecord> earlierGifts,
    int Function(HouseholdRecord) giftYear,
  ) {
    final saved = {
      for (final entry in readPlanHistory(
        record.fields[widget.isBirthday
            ? 'birthdayTaskHistory'
            : 'planHistory'],
      ))
        entry.order: entry,
    };
    if (widget.isBirthday) {
      final year = int.tryParse(record.fields['birthdayTaskYear'] ?? '');
      final tasks = readOccasionTasks(record.fields['birthdayTasks']);
      if (year != null && year < current && tasks.isNotEmpty) {
        saved.putIfAbsent(
          year,
          () => (order: year, date: '$year', tasks: tasks),
        );
      }
    }
    final orders = {
      ...saved.keys,
      for (final gift in earlierGifts) giftYear(gift),
    }.where((order) => order < current).toList()..sort();
    String yearOf(int order) {
      if (widget.isBirthday) return '$order';
      final date =
          DateTime.tryParse(saved[order]?.date ?? '') ??
          earlierGifts
              .where((gift) => giftYear(gift) == order)
              .map(
                (gift) => DateTime.tryParse(gift.fields['occasionDate'] ?? ''),
              )
              .nonNulls
              .firstOrNull;
      return date == null ? '' : '${date.year}';
    }

    return [
      for (final order in orders)
        (
          order: order,
          label: [
            title,
            yearOf(order),
          ].where((part) => part.isNotEmpty).join(' '),
          tasks: saved[order]?.tasks ?? const [],
          gifts: earlierGifts.where((gift) => giftYear(gift) == order).toList(),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _plan,
    builder: (context, snapshot) {
      final plan = snapshot.data;
      final record = plan?.record;
      final birthday = widget.isBirthday && record != null
          ? birthdayPlanDate(record, DateTime.now())
          : null;
      final milestone =
          !widget.isBirthday && record != null && isMilestone(record.fields);
      final pageTitle = widget.isBirthday
          ? 'Birthday plan'
          : milestone
          ? 'Milestone'
          : 'Occasion plan';
      if (record == null || (widget.isBirthday && birthday == null)) {
        return Scaffold(
          appBar: AppBar(title: Text(pageTitle)),
          body: Center(
            child: snapshot.hasError
                ? OutlinedButton(
                    onPressed: _refresh,
                    child: const Text('Could not load plan. Retry'),
                  )
                : plan == null
                ? const CircularProgressIndicator()
                : Text(
                    widget.isBirthday
                        ? 'This birthday is no longer on the calendar.'
                        : 'This occasion has been removed.',
                  ),
          ),
        );
      }
      final name = record.fields['title']!;
      final date = birthday ?? DateTime.tryParse(record.fields['date'] ?? '');
      final title = birthday != null
          ? "$name's birthday"
          : milestone && date != null
          ? milestoneHeadline(record.fields, date)
          : name;
      // Gentle milestones, such as remembering someone, don't plan gifts.
      final showGifts = !(milestone && milestoneGentle(record.fields));
      final tasks = birthday == null
          ? readOccasionTasks(record.fields['tasks'])
          : readBirthdayTasks(record, birthday.year);
      Future<void> saveTasks(List<OccasionTask> updated) =>
          _saveTasks(record, birthday, updated);
      _quickAdd = QuickAddTarget(
        forName: title,
        onGift: showGifts
            ? () => _change(() => widget.onAddGift(record, birthday))
            : null,
        onTask: () => _addTask(tasks, saveTasks),
      );
      final pending = [
        for (var index = 0; index < tasks.length; index++)
          if (!tasks[index].done) index,
      ];
      final done = [
        for (var index = 0; index < tasks.length; index++)
          if (tasks[index].done) index,
      ];
      int giftYear(HouseholdRecord gift) => birthday == null
          ? occasionOccurrence(gift.fields)
          : plannedBirthdayGiftYear(gift, record.id)!;
      final year = birthday?.year ?? occasionOccurrence(record.fields);
      final currentGifts = plan!.gifts.where((gift) => giftYear(gift) == year);
      final earlierGifts =
          plan.gifts.where((gift) => giftYear(gift) < year).toList()
            ..sort((a, b) => giftYear(b).compareTo(giftYear(a)));
      final gifts = currentGifts.where(isGiftOutstanding).toList();
      final doneGifts = currentGifts.where((gift) => !isGiftOutstanding(gift));
      // Everyone with this occasion ticked on their person page, even
      // before a gift is picked for them.
      final giftPeople = birthday == null && showGifts
          ? occasionGiftPeople(
              record,
              people: plan.people,
              gifts: currentGifts,
              tasks: plan.tasks,
            )
          : const <GiftPerson>[];
      final listedIds = {for (final entry in giftPeople) '${entry.person.id}'};
      final otherGifts = [
        ...gifts,
        ...doneGifts,
      ].where((gift) => !listedIds.contains(gift.fields['personId'])).toList();
      final emptyPeople = giftPeople.where((entry) => entry.gifts.isEmpty);
      final stillToBuyFor = giftPeople
          .where((entry) => entry.stillToBuyFor)
          .length;
      final progress = occasionProgress(
        tasks,
        gifts: currentGifts.length + emptyPeople.length,
        bought:
            doneGifts.length +
            emptyPeople.where((entry) => entry.taskDone).length,
      );
      final left = progress.left;
      final total = progress.total;
      final art = birthday == null
          ? OccasionArt.forRecord(record.fields)
          : OccasionArt.birthday;
      final starter = starterChecklistFor(art);
      final history = _historyEntries(
        record,
        title,
        year,
        earlierGifts,
        giftYear,
      );
      final notesKey = birthday == null ? 'notes' : 'birthdayNotes';
      final notes = record.fields[notesKey] ?? '';
      return Scaffold(
        appBar: AppBar(
          title: Text(pageTitle),
          actions: [
            if (history.isNotEmpty)
              IconButton(
                tooltip: 'History',
                icon: const Icon(Icons.history_rounded),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        OccasionHistoryPage(title: title, entries: history),
                  ),
                ),
              ),
            if (widget.onOpenPerson case final openPerson?)
              IconButton(
                tooltip: 'Person details',
                onPressed: _saving
                    ? null
                    : () => openPerson(record).then((_) => _refresh()),
                icon: const Icon(Icons.person_outline_rounded),
              )
            else
              PopupMenuButton<String>(
                enabled: !_saving,
                onSelected: (action) => _change(
                  () => switch (action) {
                    'edit' => widget.onEdit!(record),
                    'complete' => widget.onComplete!(record),
                    _ => widget.onDelete!(record),
                  },
                ),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(milestone ? 'Edit milestone' : 'Edit occasion'),
                  ),
                  // A milestone moves on to next year by itself.
                  if (record.fields['complete'] != 'yes' && !milestone)
                    const PopupMenuItem(
                      value: 'complete',
                      child: Text('Mark occasion complete'),
                    ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      milestone ? 'Delete milestone' : 'Delete occasion',
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
              children: [
                FeatureBanner(
                  title: title,
                  leading: OccasionArtwork(art: art, size: 52),
                  subtitle: date == null
                      ? ''
                      : MaterialLocalizations.of(context).formatFullDate(date),
                  icon: art.icon,
                  background: porcelain,
                  foreground: ink,
                  footer: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (total > 0) ...[
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 230),
                          child: LinearProgressIndicator(
                            value: progress.completedFraction,
                            minHeight: 5,
                            borderRadius: BorderRadius.circular(5),
                            color: pine,
                            backgroundColor: track,
                            semanticsLabel:
                                'Plan progress, ${total - left} of $total done',
                          ),
                        ),
                        const SizedBox(height: 9),
                      ],
                      Text(
                        total == 0
                            ? 'No tasks added yet'
                            : occasionRemainingLabel(left),
                        style: TextStyle(
                          color: muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _SectionHeader(
                  title: 'Tasks',
                  summary: tasks.isEmpty
                      ? 'None yet'
                      : '${done.length} of ${tasks.length} done',
                  open: _tasksOpen,
                  onToggle: () => setState(() => _tasksOpen = !_tasksOpen),
                ),
                if (_tasksOpen) ...[
                  if (tasks.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Tap + to add a task to this plan.',
                        style: TextStyle(color: muted),
                      ),
                    )
                  else
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final index in [...pending, ...done])
                            _task(tasks, index, saveTasks),
                        ],
                      ),
                    ),
                  // The starter checklist is for starting a plan from
                  // scratch, so it's only offered while there are no tasks.
                  if (starter != null && tasks.isEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _saving
                            ? null
                            : () => saveTasks([
                                for (final title in starter.tasks)
                                  (title: title, done: false),
                              ]),
                        icon: const Icon(Icons.checklist_rounded, size: 18),
                        label: Text('Add ${starter.label} starter checklist'),
                      ),
                    ),
                ],
                if (showGifts) ...[
                  const SizedBox(height: 18),
                  _SectionHeader(
                    title: 'Gifts',
                    summary: currentGifts.isEmpty && giftPeople.isEmpty
                        ? 'None yet'
                        : [
                            if (currentGifts.isNotEmpty)
                              '${doneGifts.length} of ${currentGifts.length} bought',
                            if (stillToBuyFor > 0) '$stillToBuyFor to buy for',
                          ].join(' · '),
                    open: _giftsOpen,
                    onToggle: () => setState(() => _giftsOpen = !_giftsOpen),
                  ),
                  if (_giftsOpen) ...[
                    if (currentGifts.isEmpty && giftPeople.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Tap + to add a gift idea.',
                          style: TextStyle(color: muted),
                        ),
                      ),
                    if (stillToBuyFor > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                        child: Text(
                          'Still to buy for: ${[for (final entry in giftPeople)
                            if (entry.stillToBuyFor) entry.person.fields['title']!].join(', ')}',
                          style: TextStyle(color: muted),
                        ),
                      ),
                    // Whoever is still to buy for comes first.
                    for (final entry in [
                      ...giftPeople.where((entry) => entry.stillToBuyFor),
                      ...giftPeople.where((entry) => !entry.stillToBuyFor),
                    ]) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                        child: Text(
                          entry.person.fields['title']!,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: muted,
                          ),
                        ),
                      ),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            if (entry.gifts.isEmpty)
                              _noGiftYet(record, entry)
                            else
                              for (final gift in [
                                ...entry.gifts.where(isGiftOutstanding),
                                ...entry.gifts.where(
                                  (gift) => !isGiftOutstanding(gift),
                                ),
                              ])
                                _gift(gift, forPerson: entry),
                          ],
                        ),
                      ),
                    ],
                    if (otherGifts.isNotEmpty)
                      for (final MapEntry(key: person, value: personGifts)
                          in giftsByPerson(otherGifts).entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                          child: Text(
                            person,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: muted,
                            ),
                          ),
                        ),
                        Card(
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (final gift in personGifts) _gift(gift),
                            ],
                          ),
                        ),
                      ],
                  ],
                ],
                const SizedBox(height: 18),
                Text('Notes', style: pageHeading.copyWith(fontSize: 22)),
                const SizedBox(height: 6),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    title: Text(
                      notes.isEmpty ? 'Add notes' : notes,
                      style: notes.isEmpty ? TextStyle(color: muted) : null,
                    ),
                    trailing: Icon(
                      notes.isEmpty ? Icons.add_rounded : Icons.edit_outlined,
                      size: 20,
                    ),
                    onTap: _saving ? null : () => _editNotes(record, notesKey),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _TaskDialog extends StatefulWidget {
  const _TaskDialog({this.initial});
  final String? initial;

  @override
  State<_TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends State<_TaskDialog> {
  late final _title = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isNotEmpty) Navigator.pop(context, title);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial == null ? 'Add task' : 'Edit task'),
    content: TextField(
      controller: _title,
      textCapitalization: TextCapitalization.sentences,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Task'),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      if (widget.initial != null)
        TextButton(
          onPressed: () => Navigator.pop(context, ''),
          child: const Text('Remove'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}

/// A section title that folds its list away when tapped.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.summary,
    required this.open,
    required this.onToggle,
  });

  final String title;
  final String summary;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: open,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Text(title, style: pageHeading.copyWith(fontSize: 22)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(summary, style: TextStyle(color: muted)),
            ),
            Icon(
              open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              color: muted,
            ),
          ],
        ),
      ),
    ),
  );
}

class _NotesDialog extends StatefulWidget {
  const _NotesDialog({required this.initial});
  final String initial;

  @override
  State<_NotesDialog> createState() => _NotesDialogState();
}

class _NotesDialogState extends State<_NotesDialog> {
  late final _notes = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Notes'),
    content: TextField(
      controller: _notes,
      autofocus: true,
      minLines: 3,
      maxLines: 8,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        hintText: 'Anything to remember for this one',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _notes.text.trim()),
        child: const Text('Save'),
      ),
    ],
  );
}
