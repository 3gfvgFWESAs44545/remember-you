import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../data/shopping_database.dart';
import 'birthday_dates.dart';
import 'occasion_art.dart';
import 'occasion_starter_checklists.dart';

typedef OccasionTask = ({String title, bool done});

List<OccasionTask> readOccasionTasks(String? encoded) {
  final decoded = jsonDecode(encoded ?? '[]');
  if (decoded is! List)
    throw const FormatException('Invalid occasion checklist');
  return [
    for (final item in decoded)
      (title: item['title'] as String, done: item['done'] as bool),
  ];
}

String writeOccasionTasks(Iterable<OccasionTask> tasks) => jsonEncode([
  for (final task in tasks) {'title': task.title, 'done': task.done},
]);

bool isGiftOutstanding(HouseholdRecord gift) =>
    !{'Bought', 'Given'}.contains(gift.fields['status']);

int occasionOccurrence(Map<String, String> fields) =>
    int.tryParse(fields['occasionOccurrence'] ?? '') ?? 0;

bool isCurrentOccasionGift(HouseholdRecord gift, HouseholdRecord occasion) =>
    gift.fields['occasionId'] == occasion.id.toString() &&
    occasionOccurrence(gift.fields) == occasionOccurrence(occasion.fields);

Map<String, String> giftOccasionFields(HouseholdRecord occasion) => {
  'occasion': occasion.fields['title']!,
  'occasionId': occasion.id.toString(),
  'occasionOccurrence': occasionOccurrence(occasion.fields).toString(),
  if (occasion.fields['date'] case final String date) 'occasionDate': date,
};

DateTime? birthdayPlanDate(HouseholdRecord person, DateTime today) {
  final birthday = DateTime.tryParse(person.fields['date'] ?? '');
  return birthday == null ? null : nextBirthday(birthday, today);
}

List<OccasionTask> readBirthdayTasks(HouseholdRecord person, int year) =>
    person.fields['birthdayTaskYear'] == '$year'
    ? readOccasionTasks(person.fields['birthdayTasks'])
    : const [];

int? plannedBirthdayGiftYear(HouseholdRecord gift, int personId) =>
    gift.fields['personId'] == '$personId'
    ? int.tryParse(gift.fields['birthdayGiftYear'] ?? '')
    : null;

String occasionRemainingLabel(int left) =>
    '$left ${left == 1 ? 'thing' : 'things'} left to do';

typedef OccasionProgress = ({int total, int left, int gifts, int bought});

extension OccasionCompletion on OccasionProgress {
  double get completedFraction => total == 0 ? 0 : (total - left) / total;
}

OccasionProgress occasionProgress(
  List<OccasionTask> tasks, {
  required int gifts,
  required int bought,
}) => (
  total: tasks.length + gifts,
  left: tasks.where((task) => !task.done).length + gifts - bought,
  gifts: gifts,
  bought: bought,
);

class OccasionPlanPage extends StatefulWidget {
  const OccasionPlanPage({
    super.key,
    required this.database,
    required int occasionId,
    required this.onEdit,
    required this.onComplete,
    required this.onDelete,
    required this.onAddGift,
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
    this.onRecordsChanged,
  }) : recordId = personId,
       onEdit = null,
       onComplete = null,
       onDelete = null,
       isBirthday = true;

  final ShoppingDatabase database;
  final int recordId;
  final bool isBirthday;
  final Future<void> Function(HouseholdRecord)? onEdit;
  final Future<void> Function(HouseholdRecord)? onComplete;
  final Future<void> Function(HouseholdRecord)? onDelete;
  final Future<void> Function(HouseholdRecord)? onOpenPerson;
  final Future<void> Function(HouseholdRecord, DateTime?) onAddGift;
  final Future<void> Function()? onRecordsChanged;

  @override
  State<OccasionPlanPage> createState() => _OccasionPlanPageState();
}

class _OccasionPlanPageState extends State<OccasionPlanPage> {
  late var _plan = _load();
  late final StreamSubscription<void> _updates;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _updates = widget.database.sharedUpdates.listen((_) => _refresh());
  }

  @override
  void dispose() {
    _updates.cancel();
    super.dispose();
  }

  Future<({HouseholdRecord? record, List<HouseholdRecord> gifts})>
  _load() async {
    final records = await widget.database.loadRecords(
      widget.isBirthday ? RecordKind.people : RecordKind.occasions,
    );
    final gifts = await widget.database.loadRecords(RecordKind.gifts);
    return (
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
    if (mounted)
      setState(() {
        _plan = _load();
      });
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
    await widget.database.saveRecord(
      birthday == null ? RecordKind.occasions : RecordKind.people,
      {
        ...record.fields,
        if (birthday == null) 'tasks': writeOccasionTasks(tasks),
        if (birthday != null) ...{
          'birthdayTaskYear': '${birthday.year}',
          'birthdayTasks': writeOccasionTasks(tasks),
        },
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
          color: task.done ? const Color(0xff536158) : ink,
        ),
      ),
      value: task.done,
      onChanged: _saving
          ? null
          : (checked) => saveTasks(
              [...tasks]..[index] = (title: task.title, done: checked ?? false),
            ),
      secondary: IconButton(
        tooltip: 'Edit or remove ${task.title}',
        icon: const Icon(Icons.more_horiz),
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
    );
  }

  Widget _gift(HouseholdRecord gift) {
    final fields = gift.fields;
    final outstanding = isGiftOutstanding(gift);
    final person = fields['person'] ?? '';
    final given = fields['status'] == 'Given';
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        fields['title']!,
        style: TextStyle(
          decoration: outstanding ? null : TextDecoration.lineThrough,
          color: outstanding ? ink : const Color(0xff536158),
        ),
      ),
      subtitle: Text(
        [
          if (person.isNotEmpty) 'Gift for $person',
          if (outstanding && person.isEmpty) 'Gift to buy',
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
          : (_) => _change(
              () => widget.database.saveRecord(
                RecordKind.gifts,
                {...fields, 'status': outstanding ? 'Bought' : 'To buy'},
                id: gift.id,
                expected: fields,
              ),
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
      final pageTitle = widget.isBirthday ? 'Birthday plan' : 'Occasion plan';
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
      final title = birthday == null ? name : "$name's birthday";
      final date = birthday ?? DateTime.tryParse(record.fields['date'] ?? '');
      final tasks = birthday == null
          ? readOccasionTasks(record.fields['tasks'])
          : readBirthdayTasks(record, birthday.year);
      Future<void> saveTasks(List<OccasionTask> updated) =>
          _saveTasks(record, birthday, updated);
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
      final progress = occasionProgress(
        tasks,
        gifts: currentGifts.length,
        bought: doneGifts.length,
      );
      final left = progress.left;
      final total = progress.total;
      final art = birthday == null
          ? OccasionArt.forRecord(record.fields)
          : OccasionArt.birthday;
      final starter = starterChecklistFor(art);
      final taskTitles = {
        for (final task in tasks) task.title.trim().toLowerCase(),
      };
      final missingStarterTasks = [
        for (final title in starter?.tasks ?? const <String>[])
          if (!taskTitles.contains(title.toLowerCase()))
            (title: title, done: false),
      ];
      const bannerText = warmWhite;
      return Scaffold(
        appBar: AppBar(
          title: Text(pageTitle),
          actions: [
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
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('Edit occasion'),
                  ),
                  if (record.fields['complete'] != 'yes')
                    const PopupMenuItem(
                      value: 'complete',
                      child: Text('Mark occasion complete'),
                    ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete occasion'),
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
                  artwork: art == OccasionArt.christmas
                      ? 'assets/art/christmas-plan.png'
                      : art.assetPath,
                  subtitle: date == null
                      ? ''
                      : MaterialLocalizations.of(context).formatFullDate(date),
                  icon: art.icon,
                  background: art.color,
                  foreground: bannerText,
                  artColor: const Color(0xffffd8ba),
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
                            color: const Color(0xffffd8ba),
                            backgroundColor: bannerText.withValues(alpha: 0.2),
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
                          color: bannerText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      'What’s left to do',
                      style: pageHeading.copyWith(fontSize: 22),
                    ),
                    TextButton.icon(
                      onPressed: _saving
                          ? null
                          : () => _change(
                              () => widget.onAddGift(record, birthday),
                            ),
                      icon: const Icon(Icons.card_giftcard_outlined, size: 18),
                      label: const Text('Add gift'),
                    ),
                  ],
                ),
                if (left == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      total == 0
                          ? 'Add a task to start your plan.'
                          : 'You’re all caught up.',
                    ),
                  ),
                if (starter != null && missingStarterTasks.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _saving
                          ? null
                          : () => saveTasks([...tasks, ...missingStarterTasks]),
                      icon: const Icon(Icons.checklist_rounded, size: 18),
                      label: Text('Add ${starter.label} starter checklist'),
                    ),
                  ),
                if (left > 0)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final index in pending)
                          _task(tasks, index, saveTasks),
                        for (final gift in gifts) _gift(gift),
                      ],
                    ),
                  ),
                if (done.isNotEmpty || doneGifts.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text('Done', style: pageHeading.copyWith(fontSize: 22)),
                  Card(
                    color: const Color(0xffedf0e7),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final index in done)
                          _task(tasks, index, saveTasks),
                        for (final gift in doneGifts) _gift(gift),
                      ],
                    ),
                  ),
                ],
                if (earlierGifts.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ExpansionTile(
                      leading: const Icon(Icons.history_rounded, color: plum),
                      title: const Text('Gift history'),
                      subtitle: Text(
                        '${earlierGifts.length} ${earlierGifts.length == 1 ? 'gift' : 'gifts'} from earlier ${widget.isBirthday ? 'birthdays' : 'occasions'}',
                      ),
                      children: [
                        for (final gift in earlierGifts)
                          ListTile(
                            leading: const Icon(Icons.card_giftcard_outlined),
                            title: Text(gift.fields['title']!),
                            subtitle: Text(
                              [
                                if (gift.fields['person']
                                    case final String person
                                    when person.isNotEmpty)
                                  'Gift for $person',
                                if (DateTime.tryParse(
                                      gift.fields['occasionDate'] ?? '',
                                    )
                                    case final DateTime planned)
                                  MaterialLocalizations.of(
                                    context,
                                  ).formatYear(planned),
                                if (gift.fields['status']
                                    case final String status
                                    when status.isNotEmpty)
                                  status,
                              ].join(' · '),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (birthday == null &&
                    record.fields['notes']?.isNotEmpty == true) ...[
                  const SizedBox(height: 18),
                  Text('Notes', style: pageHeading.copyWith(fontSize: 22)),
                  Text(record.fields['notes']!),
                ],
              ],
            ),
          ),
        ),
        floatingActionButton: SafeArea(
          top: false,
          left: false,
          right: false,
          child: FloatingActionButton(
            onPressed: _saving ? null : () => _addTask(tasks, saveTasks),
            tooltip: 'Add task',
            shape: const CircleBorder(),
            child: const Icon(Icons.add),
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
