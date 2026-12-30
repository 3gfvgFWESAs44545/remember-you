import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/quick_add.dart';

import '../../app/design.dart';
import '../../app/festive_art.dart';
import '../../app/festive_cards.dart';
import '../../app/palette.dart';
import '../../data/app_database.dart';
import 'occasion_art.dart';
import 'occasion_history_page.dart';
import 'occasion_starter_checklists.dart';
import 'plan_dialogs.dart';
import '../lists/assignee.dart';
import '../lists/wish_list_sheet.dart';
import '../people/about_you_page.dart' show SurpriseNote;
import '../../data/occasion_gift_people.dart';
import '../../data/occasion_plans.dart';
import '../../data/milestones.dart';
import '../../data/occasion_calendar.dart';
import '../../data/task_assignment.dart';
import '../../data/task_repeat.dart';
import '../people/birthday_settings_page.dart' show birthdaysShowAgeKey;
import '../people/birthday_fields.dart' show unknownBirthYear;

class OccasionPlanPage extends StatefulWidget {
  const OccasionPlanPage({
    super.key,
    required this.database,
    required int occasionId,
    required this.onEdit,
    required this.onDelete,
    required this.onAddGift,
    this.onAddGiftFor,
    this.onEditGift,
    this.onAddPastGift,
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
    this.onAddPastGift,
    this.onRecordsChanged,
  }) : recordId = personId,
       onAddGiftFor = null,
       onEdit = null,
       onDelete = null,
       isBirthday = true;

  final AppDatabase database;
  final int recordId;
  final bool isBirthday;
  final Future<void> Function(HouseholdRecord)? onEdit;
  final Future<void> Function(HouseholdRecord)? onDelete;
  final Future<void> Function(HouseholdRecord)? onOpenPerson;
  final Future<void> Function(HouseholdRecord, DateTime?) onAddGift;

  /// Adds a gift at this occasion for someone on its list.
  final Future<void> Function(HouseholdRecord occasion, HouseholdRecord person)?
  onAddGiftFor;

  /// Opens a gift's editor. The plan page deletes gifts itself.
  final Future<void> Function(HouseholdRecord gift)? onEditGift;

  /// Adds a gift to a year that's gone, from History.
  final Future<void> Function(HouseholdRecord record, PlanHistoryEntry year)?
  onAddPastGift;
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
      HouseholdRoster roster,

      /// What the household members this plan is for would like, by person.
      Map<int, List<HouseholdRecord>> wishes,

      /// Whether birthdays say how old someone is turning.
      bool showAges,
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
        : await widget.database.loadPeopleToBuyFor();
    final tasks = widget.isBirthday
        ? const <HouseholdRecord>[]
        : await widget.database.loadRecords(RecordKind.tasks);
    final record = records
        .where((record) => record.id == widget.recordId)
        .firstOrNull;
    return (
      showAges: await widget.database.readSetting(birthdaysShowAgeKey) != 'no',
      wishes: {
        for (final person in widget.isBirthday ? [?record] : people)
          if (isHouseholdMember(person))
            person.id: await widget.database.loadWishesOf(person),
      },
      roster: await loadHouseholdRoster(widget.database),
      people: people,
      tasks: tasks,
      record: record,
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
    final history = readPlanHistory(record.fields['birthdayTaskHistory']);
    await widget.database.saveRecord(
      birthday == null ? RecordKind.occasions : RecordKind.people,
      {
        ...record.fields,
        if (birthday == null) 'tasks': writeOccasionTasks(tasks),
        if (birthday != null) ...{
          'birthdayTaskYear': '${birthday.year}',
          'birthdayTasks': writeOccasionTasks(tasks),
        },
        // Unless it's there already, from changing it in History.
        if (lastYear.isNotEmpty &&
            !history.any((entry) => entry.order == savedYear))
          'birthdayTaskHistory': writePlanHistory(history, (
            order: savedYear!,
            date: '$savedYear',
            tasks: lastYear,
            notes: '',
          )),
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
      builder: (_) => const PlanTaskDialog(),
    );
    if (title == null || !mounted) return;
    await saveTasks([...tasks, planTask(title)]);
  }

  Future<void> _assignTask(
    HouseholdRoster roster,
    List<OccasionTask> tasks,
    int index,
    Future<void> Function(List<OccasionTask>) saveTasks,
  ) async {
    final task = tasks[index];
    final member = await pickAssignee(
      context,
      roster,
      task: task.title,
      assigned: task.assignedTo,
    );
    if (member == null || member == task.assignedTo || !mounted) return;
    if (roster.isMe(member)) {
      await notePlanTaskTaken(widget.database, widget.recordId, task.title);
    }
    await saveTasks([...tasks]..[index] = task.copyWith(assignedTo: member));
  }

  /// [roster] is who the task can be given to, or null when this plan stays
  /// on the phone and nobody else would see it.
  Widget _task(
    List<OccasionTask> tasks,
    int index,
    Future<void> Function(List<OccasionTask>) saveTasks, {
    HouseholdRoster? roster,
  }) {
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
      subtitle:
          roster == null ||
              (task.done ? task.assignedTo.isEmpty : !roster.canAssign)
          ? null
          : Align(
              alignment: AlignmentDirectional.centerStart,
              child: AssigneeChip(
                key: ValueKey('plan-task-assignee-$index'),
                roster: roster,
                assigned: task.assignedTo,
                task: task.title,
                onTap: _saving || task.done
                    ? null
                    : () => _assignTask(roster, tasks, index, saveTasks),
              ),
            ),
      value: task.done,
      onChanged: _saving
          ? null
          : (checked) => saveTasks(
              [...tasks]..[index] = task.copyWith(done: checked ?? false),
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
                      builder: (_) => PlanTaskDialog(initial: task.title),
                    );
                    if (result == null || !mounted) return;
                    // Your own new wording isn't news to you.
                    if (result.isNotEmpty &&
                        (roster?.isMe(task.assignedTo) ?? false)) {
                      await notePlanTaskTaken(
                        widget.database,
                        widget.recordId,
                        result,
                      );
                    }
                    final updated = [...tasks];
                    if (result.isEmpty) {
                      updated.removeAt(index);
                    } else {
                      updated[index] = task.copyWith(title: result);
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

  static const _presents = ['present-green', 'present-red', 'present-blue'];

  /// [wrapped] shows a present in place of the tick, once the whole plan is
  /// finished. It's still a checkbox to tap and to a screen reader.
  Widget _gift(
    HouseholdRecord gift, {
    GiftPerson? forPerson,
    bool wrapped = false,
  }) {
    final fields = gift.fields;
    final outstanding = isGiftOutstanding(gift);
    final given = fields['status'] == 'Given';
    final title = Text(
      fields['title']!,
      style: TextStyle(
        decoration: outstanding || wrapped ? null : TextDecoration.lineThrough,
        color: outstanding || wrapped ? ink : inkFor(const Color(0xff536158)),
      ),
    );
    final subtitle = Text(
      [
        if (outstanding) 'Idea',
        if (!outstanding) given ? 'Given' : 'Bought',
        if (widget.isBirthday &&
            (fields['visibility'] == 'Private surprise' ||
                fields['visibility'] == 'Household'))
          fields['visibility']!,
      ].join(' · '),
    );
    final toggle = _saving || given
        ? null
        : () => _change(() async {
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
          });
    final buttons = Row(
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
    );
    if (wrapped) {
      return MergeSemantics(
        child: Semantics(
          checked: true,
          child: ListTile(
            leading: SizedBox(
              width: 40,
              child: Center(
                child: FestivePicture(
                  _presents[gift.id % _presents.length],
                  width: 34,
                  still: true,
                ),
              ),
            ),
            title: title,
            subtitle: subtitle,
            trailing: buttons,
            onTap: toggle,
          ),
        ),
      );
    }
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      title: title,
      subtitle: subtitle,
      value: !outstanding,
      onChanged: toggle == null ? null : (_) => toggle(),
      secondary: buttons,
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

  /// Points to [person]'s Wish List, unless there's nothing on it.
  Widget? _wishList(
    HouseholdRecord person,
    List<HouseholdRecord>? wishes, {
    required String occasion,
    required Map<String, String> plan,
  }) => wishes == null || wishes.isEmpty
      ? null
      : WishListCard(
          key: ValueKey('wish-list-${person.id}'),
          name: person.fields['title']!.trim().split(' ').first,
          wishes: wishes,
          onTap: _saving
              ? null
              : () => _change(
                  () => showWishListSheet(
                    context,
                    widget.database,
                    person: person,
                    occasion: occasion,
                    plan: plan,
                  ),
                ),
        );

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
      builder: (_) => PlanNotesDialog(initial: record.fields[key] ?? ''),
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

  int _giftYear(HouseholdRecord gift) => widget.isBirthday
      ? plannedBirthdayGiftYear(gift, widget.recordId)!
      : occasionOccurrence(gift.fields);

  /// The year being planned: a birthday's year, or an occasion's occurrence.
  int? _currentYear(HouseholdRecord record) => widget.isBirthday
      ? birthdayPlanDate(record, DateTime.now())?.year
      : occasionOccurrence(record.fields);

  /// Earlier years, oldest first, from saved checklists and earlier gifts.
  List<PlanHistoryEntry> _historyEntries(
    HouseholdRecord record,
    String title,
    List<HouseholdRecord> gifts,
  ) {
    final current = _currentYear(record);
    if (current == null) return const [];
    final earlierGifts = gifts
        .where((gift) => _giftYear(gift) < current)
        .toList();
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
          () => (order: year, date: '$year', tasks: tasks, notes: ''),
        );
      }
    }
    final orders = {
      ...saved.keys,
      for (final gift in earlierGifts) _giftYear(gift),
    }.where((order) => order < current).toList()..sort();

    /// The date of that year's occasion, or just the year for a birthday.
    String dateOf(int order) {
      if (widget.isBirthday) return '$order';
      final date = saved[order]?.date ?? '';
      if (DateTime.tryParse(date) != null) return date;
      return earlierGifts
              .where((gift) => _giftYear(gift) == order)
              .map((gift) => gift.fields['occasionDate'] ?? '')
              .where((date) => DateTime.tryParse(date) != null)
              .firstOrNull ??
          '';
    }

    return [
      for (final order in orders)
        (
          order: order,
          label: [
            title,
            dateOf(order).split('-').first,
          ].where((part) => part.isNotEmpty).join(' '),
          date: dateOf(order),
          tasks: saved[order]?.tasks ?? const [],
          notes: saved[order]?.notes ?? '',
          gifts: earlierGifts
              .where((gift) => _giftYear(gift) == order)
              .toList(),
        ),
    ];
  }

  /// Saves last changes to a year that's gone.
  Future<void> _saveYear(
    PlanHistoryEntry year, {
    List<OccasionTask>? tasks,
    String? notes,
  }) => _change(() async {
    final record = (await _load()).record;
    if (record == null) throw const StaleRecordException();
    final key = widget.isBirthday ? 'birthdayTaskHistory' : 'planHistory';
    final history = readPlanHistory(record.fields[key]);
    final saved = history
        .where((entry) => entry.order == year.order)
        .firstOrNull;
    if (saved != null &&
        (saved.notes != year.notes || !listEquals(saved.tasks, year.tasks))) {
      throw const StaleRecordException();
    }
    await widget.database.saveRecord(
      widget.isBirthday ? RecordKind.people : RecordKind.occasions,
      {
        ...record.fields,
        key: writePlanHistory(history, (
          order: year.order,
          date: year.date,
          tasks: tasks ?? year.tasks,
          notes: notes ?? year.notes,
        )),
      },
      id: record.id,
      expected: record.fields,
    );
  });

  Future<void> _openHistory(
    HouseholdRecord record,
    String title,
    List<PlanHistoryEntry> entries, {
    int? order,
    required bool showGifts,
  }) async {
    final editGift = widget.onEditGift;
    final addGift = widget.onAddPastGift;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => OccasionHistoryPage(
          title: title,
          entries: entries,
          openOrder: order,
          showGifts: showGifts,
          reload: () async {
            final plan = await _load();
            final record = plan.record;
            return record == null
                ? const []
                : _historyEntries(record, title, plan.gifts);
          },
          onSaveTasks: (year, tasks) => _saveYear(year, tasks: tasks),
          onSaveNotes: (year, notes) => _saveYear(year, notes: notes),
          onTickGift: (gift) => _change(
            () => widget.database.saveRecord(
              RecordKind.gifts,
              {
                ...gift.fields,
                'status': isGiftOutstanding(gift) ? 'Bought' : 'To buy',
              },
              id: gift.id,
              expected: gift.fields,
            ),
          ),
          onEditGift: editGift == null
              ? null
              : (gift) => _change(() => editGift(gift)),
          onAddGift: addGift == null
              ? null
              : (year) => _change(() => addGift(record, year)),
        ),
      ),
    );
    if (mounted) _refresh();
  }

  /// What was worth remembering last time, or, while it's still fresh, a
  /// nudge to write it down.
  Widget? _lastTime(
    List<PlanHistoryEntry> history, {
    required bool nudge,
    required void Function(PlanHistoryEntry year) open,
  }) {
    final noted = history.where((year) => year.notes.isNotEmpty).lastOrNull;
    final latest = history.lastOrNull;
    final date = DateTime.tryParse(latest?.date ?? '');
    final fresh =
        nudge &&
        date != null &&
        latest!.notes.isEmpty &&
        DateTime.now().difference(date).inDays <= 60;
    final year = fresh ? latest : noted;
    if (year == null) return null;
    return Card(
      key: const ValueKey('last-time'),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(
          fresh ? Icons.edit_note_rounded : Icons.sticky_note_2_outlined,
          color: accent,
        ),
        title: Text(
          fresh ? 'Add notes about ${year.label}' : 'Notes from ${year.label}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          fresh
              ? 'They’ll be here when you plan the next one. You can still '
                    'change its gifts and tasks too.'
              : year.notes,
          maxLines: 6,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _saving ? null : () => open(year),
      ),
    );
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
      final year = _currentYear(record);
      final currentGifts = plan!.gifts.where((gift) => _giftYear(gift) == year);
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
      final gentle = milestone && milestoneGentle(record.fields);
      final born = birthday == null
          ? null
          : DateTime.tryParse(record.fields['date'] ?? '')?.year;
      final age = plan.showAges && born != null && born > unknownBirthYear
          ? birthday!.year - born
          : null;
      // The last thing ticked off wraps up the presents too.
      final finished = festiveCards.value && !gentle && total > 0 && left == 0;
      final starter = starterChecklistFor(art);
      final history = _historyEntries(record, title, plan.gifts);
      void openHistory([PlanHistoryEntry? year]) => unawaited(
        _openHistory(
          record,
          title,
          history,
          order: year?.order,
          showGifts: showGifts,
        ),
      );
      final lastTime = _lastTime(
        history,
        nudge: birthday == null && !milestone,
        open: openHistory,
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
                onPressed: openHistory,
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
                icon: const Icon(Icons.more_horiz_rounded),
                enabled: !_saving,
                onSelected: (action) => _change(
                  () => switch (action) {
                    'edit' => widget.onEdit!(record),
                    _ => widget.onDelete!(record),
                  },
                ),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(milestone ? 'Edit milestone' : 'Edit occasion'),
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
                ValueListenableBuilder(
                  valueListenable: festiveCards,
                  builder: (context, festive, _) => festive && !gentle
                      ? FestivePlanBanner(
                          look: FestiveLook.of(art.iconKey, age: age),
                          title: age != null && age > 0
                              ? '$name turns $age'
                              : title,
                          date: date == null
                              ? ''
                              : MaterialLocalizations.of(
                                  context,
                                ).formatFullDate(date),
                          lineIcon: OccasionArtwork(art: art, size: 52),
                          done: total - left,
                          total: total,
                          status: total == 0
                              ? 'No tasks added yet'
                              : occasionRemainingLabel(left),
                        )
                      : FeatureBanner(
                          title: title,
                          leading: OccasionArtwork(
                            art: art,
                            size: 52,
                            plain: true,
                          ),
                          subtitle: date == null
                              ? ''
                              : MaterialLocalizations.of(
                                  context,
                                ).formatFullDate(date),
                          icon: art.icon,
                          background: porcelain,
                          foreground: ink,
                          footer: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (total > 0) ...[
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 230,
                                  ),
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
                ),
                if (birthday != null && isHouseholdMember(record)) ...[
                  const SizedBox(height: 12),
                  SurpriseNote(
                    'This plan stays on your phone. $name can’t see it.',
                  ),
                ],
                const SizedBox(height: 20),
                if (lastTime != null) ...[lastTime, const SizedBox(height: 14)],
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
                            _task(
                              tasks,
                              index,
                              saveTasks,
                              roster:
                                  birthday != null && isHouseholdMember(record)
                                  ? null
                                  : plan.roster,
                            ),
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
                                  planTask(title),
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
                    if (birthday != null && doneGifts.isEmpty)
                      ?_wishList(
                        record,
                        plan.wishes[record.id],
                        occasion: 'birthday',
                        plan: {
                          'occasion': 'Birthday',
                          'occasionDate': dateValue(birthday),
                          'birthdayGiftYear': '${birthday.year}',
                        },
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
                                _gift(
                                  gift,
                                  forPerson: entry,
                                  wrapped: finished,
                                ),
                          ],
                        ),
                      ),
                      if (entry.stillToBuyFor)
                        ?_wishList(
                          entry.person,
                          plan.wishes[entry.person.id],
                          occasion: name,
                          plan: giftOccasionFields(record),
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
                              for (final gift in personGifts)
                                _gift(gift, wrapped: finished),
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
