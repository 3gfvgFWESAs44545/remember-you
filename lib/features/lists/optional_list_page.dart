import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/date_style.dart';
import '../../app/design.dart';
import '../../app/list_menu.dart';
import '../../data/extra_tools.dart';
import '../../data/app_database.dart';
import '../../data/list_sort.dart';
import '../../data/occasion_gift_people.dart';
import '../../data/task_assignment.dart';
import '../../data/task_repeat.dart';
import '../occasions/occasion_art.dart';
import '../occasions/planning_page.dart';
import 'assignee.dart';
import 'list_copy.dart';
import 'list_options.dart';
import 'wish_editor.dart';
import 'wish_settings_page.dart';
import 'task_editor_page.dart';
import 'task_settings_page.dart';
import '../../log_error.dart';

typedef _ListData = ({
  List<HouseholdRecord> records,

  /// Occasions, to open the one an automatic gift task belongs to.
  List<HouseholdRecord> occasions,
  HouseholdRoster roster,
  TaskPreferences? tasks,
  ListSort sort,

  /// The order things were dragged into, for My own order.
  List<String> order,

  /// The others in the household by their lower-case login, and what you're
  /// getting them, to plan their wishes.
  Map<String, ({HouseholdRecord person, List<HouseholdRecord> gifts})> members,
});

enum _TaskFilter { all, today, repeating, mine }

class OptionalListPage extends StatefulWidget {
  const OptionalListPage({
    super.key,
    required this.database,
    required this.list,
    required this.onChanged,
    this.addOnOpen = false,
    this.showAppBar = false,
    this.highlightRecordId,
  });

  final AppDatabase database;
  final AppList list;
  final Future<void> Function() onChanged;
  final bool addOnOpen;

  /// For the way back, when it's opened from another screen.
  final bool showAppBar;

  /// A task opened from a phone reminder: scrolled to and marked.
  final int? highlightRecordId;

  @override
  State<OptionalListPage> createState() => _OptionalListPageState();
}

class _OptionalListPageState extends State<OptionalListPage> {
  late var _data = _load();
  StreamSubscription<void>? _updates;
  bool _saving = false;
  bool _filtered = false;
  _TaskFilter _taskFilter = _TaskFilter.all;

  /// Gift groups opened in place, for an occasion with no plan to open.
  final _openGroups = <String>{};
  final _highlightKey = GlobalKey();
  late int? _highlighted = widget.highlightRecordId;
  Timer? _highlightTimer;

  RecordKind get _kind => switch (widget.list) {
    AppList.tasks => RecordKind.tasks,
    AppList.wishes => RecordKind.wishes,
    _ => throw StateError('${widget.list.label} has its own page'),
  };

  String get _itemName => widget.list == AppList.tasks ? 'task' : 'wish';

  @override
  void initState() {
    super.initState();
    _updates = widget.database.sharedUpdates.listen((_) {
      if (mounted) _reload();
    });
    if (_highlighted != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealHighlight());
    }
    if (widget.addOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          final data = await _data;
          if (mounted) await _edit(data);
        } catch (_) {
          // The list already provides a retry when its data cannot load.
        }
      });
    }
  }

  Future<void> _revealHighlight() async {
    try {
      await _data;
    } catch (error, stack) {
      logError(error, stack);
      return;
    }
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _highlightKey.currentContext;
      if (target == null || !mounted) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0.2,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
      _highlightTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _highlighted = null);
      });
    });
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _updates?.cancel();
    super.dispose();
  }

  Future<_ListData> _load() async {
    final db = widget.database;
    return (
      records: await db.loadRecords(_kind),
      occasions: widget.list == AppList.tasks
          ? await db.loadRecords(RecordKind.occasions)
          : const <HouseholdRecord>[],
      roster: await loadHouseholdRoster(db),
      tasks: widget.list == AppList.tasks
          ? await loadTaskPreferences(db)
          : null,
      sort: await db.readListSort(widget.list),
      order: await db.readListOrder(widget.list),
      members: {
        if (widget.list == AppList.wishes && db.isHousehold)
          ...await _loadMembers(),
      },
    );
  }

  Future<Map<String, ({HouseholdRecord person, List<HouseholdRecord> gifts})>>
  _loadMembers() async {
    final gifts = await widget.database.loadRecords(RecordKind.gifts);
    return {
      for (final person in await widget.database.loadPeopleToBuyFor())
        if (isHouseholdMember(person))
          person.fields[memberField]!.trim().toLowerCase(): (
            person: person,
            gifts: [
              for (final gift in gifts)
                if (gift.fields['personId'] == '${person.id}') gift,
            ],
          ),
    };
  }

  Future<void> _plan(HouseholdRecord person, HouseholdRecord wish) =>
      _save(() async {
        await widget.database.planWish(person, wish);
        if (mounted) _message('Added to your gifts. Only you can see it.');
      });

  void _reload() => setState(() {
    _data = _load();
  });

  Future<void> _openSettings() async {
    final page = switch (widget.list) {
      AppList.tasks => TaskSettingsPage(database: widget.database),
      AppList.wishes => WishSettingsPage(database: widget.database),
      _ => null,
    };
    if (page == null) return;
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted) _reload();
  }

  Future<void> _setTaskDone(
    HouseholdRecord record,
    bool done,
    _ListData data,
  ) => _save(() async {
    if (done) {
      await completeTask(
        widget.database,
        record,
        repeatFromDone: data.tasks?.repeatFromDone ?? false,
      );
    } else {
      await widget.database.saveRecord(
        _kind,
        {...record.fields, 'complete': 'no', 'completedAt': ''},
        id: record.id,
        expected: record.fields,
      );
    }
  });

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
      if (mounted) _reload();
      await widget.onChanged();
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        _reload();
        _message('Could not save the change. Try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(_ListData data, [HouseholdRecord? record]) async {
    if (widget.list == AppList.tasks) {
      await _save(() async {
        await editTask(context, widget.database, record: record);
      });
      return;
    }
    await _save(() async {
      await editWish(context, widget.database, record: record);
    });
  }

  Future<void> _delete(HouseholdRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $_itemName?'),
        content: Text(record.fields['title']!),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _save(
      () => widget.database.deleteRecord(
        _kind,
        record.id,
        expected: record.fields,
      ),
    );
  }

  bool _mine(HouseholdRecord wish, _ListData data) {
    final author = wish.fields['addedBy'];
    return wish.fields['visibility'] != 'Household' ||
        (author != null &&
            author.toLowerCase() == data.roster.me.toLowerCase());
  }

  /// Who a shared wish belongs to, by their lower-case name or login.
  static String _owner(HouseholdRecord wish) =>
      (wish.fields['addedBy'] ?? '').trim().toLowerCase();

  Future<void> _copyWish(HouseholdRecord wish) async {
    final message = [
      wish.fields['title']!,
      if ((wish.fields['link'] ?? '').isNotEmpty) wish.fields['link']!,
      if ((wish.fields['notes'] ?? '').isNotEmpty) wish.fields['notes']!,
    ].join('\n');
    try {
      await Clipboard.setData(ClipboardData(text: message));
      if (mounted) _message('Copied. Paste it into a message to share.');
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) _message('Could not copy the wish.');
    }
  }

  /// How someone's name reads to whoever is sent the list, where "Me" would
  /// be them.
  String _nameToSend(String member, _ListData data) => !data.roster.isMe(member)
      ? data.roster.nameOf(member)
      : switch (data.roster.names[member.trim().toLowerCase()]) {
          final name? when name.isNotEmpty => name,
          _ => member,
        };

  /// Everything to do with the whole list, from its ⋯ button. [mine] is what
  /// can be dragged about, and [finished] what's under Ticked off.
  Future<void> _openOptions(
    _ListData data, {
    required List<_Entry> mine,
    required List<_Entry> finished,
  }) async {
    final task = widget.list == AppList.tasks;
    final records = [
      for (final entry in [...mine, ...finished])
        ...entry.group?.tasks ?? [entry.record!],
    ];
    CopyItem line(HouseholdRecord record) {
      final fields = record.fields;
      final assignee = fields['assignedTo'] ?? '';
      return CopyItem(
        fields['title']!,
        date: task && DateTime.tryParse(fields['date'] ?? '') != null
            ? datedFrom(DateTime.parse(fields['date']!), DateTime.now())
            : '',
        who: task && assignee.isNotEmpty ? _nameToSend(assignee, data) : '',
        notes: fields['notes'] ?? '',
        link: fields['link'] ?? '',
        done: task && fields['complete'] == 'yes',
        gift: _GiftGroup.keyOf(record) != null,
      );
    }

    await showListOptions(
      context,
      database: widget.database,
      list: widget.list,
      sort: data.sort,
      people: data.roster.canAssign,
      copy: ListCopy(
        title: task ? 'Task List' : 'Wish List',
        detailsLabel: task ? 'Dates and notes' : 'Links and notes',
        left: task ? 'to do' : '',
        roomToAdd: task,
        sections: [
          (heading: '', items: [for (final record in records) line(record)]),
        ],
      ),
      order: [
        for (final entry in mine)
          (
            keys: _keysOf(entry),
            title: switch (entry.group) {
              final group? => group.label,
              null => entry.record!.fields['title']!,
            },
            detail: switch (entry.record?.fields['date']) {
              final date? when task && DateTime.tryParse(date) != null =>
                'Due ${_date(date)}',
              _ => '',
            },
          ),
      ],
      known: {for (final record in data.records) '${record.id}'},
      show: task || !widget.database.isHousehold || data.records.isEmpty
          ? null
          : (
              detail: _filtered ? 'My wishes only' : 'Everyone’s wishes',
              pick: () async {
                final picked = await pickFromList<bool>(
                  context,
                  title: 'Show',
                  selected: _filtered,
                  choices: const [
                    (value: false, label: 'Everyone’s wishes', detail: ''),
                    (value: true, label: 'My wishes only', detail: ''),
                  ],
                );
                if (picked == null || !mounted) return;
                setState(() => _filtered = picked.value);
              },
            ),
      settings: (
        detail: task ? 'Repeats, done tasks, defaults' : 'Sharing',
        open: _openSettings,
      ),
    );
    if (mounted) _reload();
  }

  static List<String> _keysOf(_Entry entry) => [
    for (final record in entry.group?.tasks ?? [entry.record!]) '${record.id}',
  ];

  String _date(String value) =>
      MaterialLocalizations.of(context).formatMediumDate(DateTime.parse(value));

  Widget _item(HouseholdRecord record, _ListData data) {
    final fields = record.fields;
    final title = fields['title']!;
    final task = widget.list == AppList.tasks;
    final wish = widget.list == AppList.wishes;
    final mine = !wish || _mine(record, data);
    final repeat = task ? TaskRepeat.parse(fields['repeat']) : null;
    final assignee = fields['assignedTo'] ?? '';
    // One short line for a task: repeat, due date, who it's for, and who's
    // doing it when that isn't you.
    final taskLine = [
      if (repeat != null) '↻ ${repeat.label}',
      if (task && DateTime.tryParse(fields['date'] ?? '') != null)
        'Due ${_date(fields['date']!)}',
      if (task && (fields['person'] ?? '').isNotEmpty)
        'For ${fields['person']}',
      if (task && assignee.isNotEmpty && !data.roster.isMe(assignee))
        data.roster.nameOf(assignee),
    ].join(' · ');
    final lines = [
      if (taskLine.isNotEmpty) taskLine,
      if (wish && mine && widget.database.isHousehold)
        fields['visibility'] == 'Household'
            ? 'Shared with household'
            : 'Private, only you can see it',
      if (wish && (fields['link'] ?? '').isNotEmpty) fields['link']!,
      if (wish && (fields['notes'] ?? '').isNotEmpty) fields['notes']!,
    ];
    final footer = lines.isEmpty ? null : Text(lines.join('\n'));
    final highlighted = record.id == _highlighted;
    return Card(
      key: highlighted ? _highlightKey : ValueKey(record.id),
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      shape: highlighted
          ? RoundedRectangleBorder(
              side: BorderSide(
                color: Theme.of(context).colorScheme.primary,
                width: 2.5,
              ),
              borderRadius: cardRadius,
            )
          : null,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: task
                    ? ListTile(
                        key: ValueKey('task-${record.id}'),
                        contentPadding: const EdgeInsets.only(left: 4),
                        leading: Checkbox(
                          value: fields['complete'] == 'yes',
                          onChanged: _saving
                              ? null
                              : (checked) =>
                                    _setTaskDone(record, checked == true, data),
                        ),
                        title: Text(
                          title,
                          style: fields['complete'] == 'yes'
                              ? TextStyle(
                                  color: muted,
                                  decoration: TextDecoration.lineThrough,
                                )
                              : null,
                        ),
                        subtitle: footer,
                        onTap: _saving ? null : () => _edit(data, record),
                      )
                    : ListTile(title: Text(title), subtitle: footer),
              ),
              if (task && assignee.isNotEmpty)
                Tooltip(
                  message: data.roster.isMe(assignee)
                      ? 'You’re doing it'
                      : '${data.roster.nameOf(assignee)} is doing it',
                  child: AssigneeFace(
                    roster: data.roster,
                    assigned: assignee,
                    radius: 14,
                  ),
                ),
              if (!mine)
                if (data.members[_owner(record)] case final member?)
                  PlanWishButton(
                    wish: record,
                    planned: isWishPlanned(record, member.gifts),
                    onPlan: _saving ? null : () => _plan(member.person, record),
                  ),
              PopupMenuButton<String>(
                tooltip: 'Options for $title',
                icon: const Icon(Icons.more_horiz_rounded),
                enabled: !_saving,
                onSelected: (action) {
                  switch (action) {
                    case 'edit':
                      _edit(data, record);
                    case 'delete':
                      _delete(record);
                    case 'copy':
                      _copyWish(record);
                  }
                },
                itemBuilder: (_) => [
                  if (wish)
                    const PopupMenuItem(
                      value: 'copy',
                      child: Text('Copy wish'),
                    ),
                  if (mine) ...[
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// One row for all of an occasion's automatic gift tasks, such as
  /// "Christmas gifts · 4 still to buy". It opens the occasion's plan, where
  /// the people still to buy for are listed.
  Widget _giftGroup(_GiftGroup group, _ListData data) {
    final open = group.tasks
        .where((task) => task.fields['complete'] != 'yes')
        .toList();
    final first = group.tasks.first.fields;
    final birthday = group.occasionKey == 'birthday';
    final label = group.label;
    final dueDates = [
      for (final task in open)
        if (DateTime.tryParse(task.fields['date'] ?? '') != null)
          task.fields['date']!,
    ]..sort();
    final summary = [
      if (open.isEmpty)
        'All sorted'
      else if (birthday)
        'Still to buy'
      else
        '${open.length} still to buy',
      if (dueDates.isNotEmpty) 'Due ${_date(dueDates.first)}',
    ].join(' · ');
    final target = _giftGroupTarget(group, data);
    final expanded = _openGroups.contains(group.key);
    final highlighted = group.tasks.any((task) => task.id == _highlighted);
    final art = birthday
        ? OccasionArt.birthday
        : OccasionArt.forTitle(first['occasion'] ?? '');
    return Card(
      key: highlighted ? _highlightKey : ValueKey('gift-group-${group.key}'),
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      shape: highlighted
          ? RoundedRectangleBorder(
              side: BorderSide(
                color: Theme.of(context).colorScheme.primary,
                width: 2.5,
              ),
              borderRadius: cardRadius,
            )
          : null,
      child: Column(
        children: [
          ListTile(
            key: ValueKey('gift-group-tile-${group.key}'),
            leading: OccasionArtwork(art: art, size: 40),
            title: Text(
              label,
              style: open.isEmpty
                  ? TextStyle(
                      color: muted,
                      decoration: TextDecoration.lineThrough,
                    )
                  : null,
            ),
            subtitle: Text(summary),
            trailing: Icon(
              target != null
                  ? Icons.chevron_right_rounded
                  : expanded
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded,
            ),
            onTap: _saving
                ? null
                : target != null
                ? () => _openGiftPlan(target)
                : () => setState(
                    () => expanded
                        ? _openGroups.remove(group.key)
                        : _openGroups.add(group.key),
                  ),
          ),
          if (expanded && target == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
              child: Column(
                children: [for (final task in group.tasks) _item(task, data)],
              ),
            ),
        ],
      ),
    );
  }

  /// The plan a gift group opens: the birthday, or the occasion in
  /// Occasions with this date. Null when there's no such occasion saved.
  ({int? occasionId, int? birthdayId})? _giftGroupTarget(
    _GiftGroup group,
    _ListData data,
  ) {
    if (group.occasionKey == 'birthday') {
      final id = int.tryParse(group.tasks.first.fields['personId'] ?? '');
      return id == null ? null : (occasionId: null, birthdayId: id);
    }
    final matches = data.occasions
        .where((occasion) => giftOccasionKey(occasion) == group.occasionKey)
        .toList();
    final occasion =
        matches
            .where((occasion) => occasion.fields['date'] == group.date)
            .firstOrNull ??
        matches.where((o) => o.fields['complete'] != 'yes').firstOrNull;
    return occasion == null
        ? null
        : (occasionId: occasion.id, birthdayId: null);
  }

  Future<void> _openGiftPlan(
    ({int? occasionId, int? birthdayId}) target,
  ) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlanningPage(
          database: widget.database,
          kind: target.birthdayId == null
              ? RecordKind.occasions
              : RecordKind.people,
          title: 'Occasions',
          icon: Icons.event_outlined,
          tint: paper,
          openOccasionId: target.occasionId,
          openBirthdayId: target.birthdayId,
          onRecordsChanged: widget.onChanged,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Widget _section(String label) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 8),
    child: Text(label, style: pageHeading.copyWith(fontSize: 22)),
  );

  Widget _list(_ListData data) {
    final today = DateUtils.dateOnly(DateTime.now());
    final taskPreferences = data.tasks;
    final yesterday = dateValue(today.subtract(const Duration(days: 1)));
    final records = data.records.reversed.where((record) {
      final fields = record.fields;
      if (taskPreferences != null) {
        final done = fields['complete'] == 'yes';
        if (done &&
            taskPreferences.done == TaskDoneStyle.hideAfterDay &&
            (fields['completedAt'] ?? '').compareTo(yesterday) <= 0) {
          return false;
        }
        return switch (_taskFilter) {
          _TaskFilter.all => true,
          _TaskFilter.today =>
            !done &&
                (fields['date'] ?? '').isNotEmpty &&
                fields['date']!.compareTo(dateValue(today)) <= 0,
          _TaskFilter.repeating => TaskRepeat.parse(fields['repeat']) != null,
          _TaskFilter.mine =>
            fields['assignedTo']?.toLowerCase() == data.roster.me.toLowerCase(),
        };
      }
      return !_filtered || _mine(record, data);
    }).toList();
    final task = widget.list == AppList.tasks;
    final wish = widget.list == AppList.wishes;
    final keepDone = taskPreferences?.done == TaskDoneStyle.keep;
    final active = task
        ? records
              .where((item) => keepDone || item.fields['complete'] != 'yes')
              .toList()
        : records;
    String due(HouseholdRecord item) =>
        (item.fields['date'] ?? '').isEmpty ? '9999' : item.fields['date']!;
    String who(HouseholdRecord item) => switch (item.fields['assignedTo']) {
      null || '' => 'Nobody yet',
      final member when data.roster.isMe(member) => 'You',
      final member => data.roster.nameOf(member),
    };
    // You, then everyone else by name, then what nobody has taken on.
    String whoOrder(HouseholdRecord item) => switch (who(item)) {
      'You' => '0',
      'Nobody yet' => '2',
      final name => '1 ${name.toLowerCase()}',
    };
    // Gift tasks shared out between people go under the first of them.
    String whoFor(_Entry entry) => who(
      entry.record ??
          active.firstWhere((record) => entry.group!.tasks.contains(record)),
    );
    final byWho = data.sort == ListSort.who && data.roster.canAssign;
    active.sort((a, b) {
      final first = switch (data.sort) {
        ListSort.name => a.fields['title']!.toLowerCase().compareTo(
          b.fields['title']!.toLowerCase(),
        ),
        ListSort.who when byWho => whoOrder(a).compareTo(whoOrder(b)),
        _ => 0,
      };
      if (first != 0) return first;
      final date = task && data.sort != ListSort.newest
          ? due(a).compareTo(due(b))
          : 0;
      return date == 0 ? b.id.compareTo(a.id) : date;
    });
    final finished = task && !keepDone
        ? records.where((item) => item.fields['complete'] == 'yes').toList()
        : <HouseholdRecord>[];
    final mine = wish
        ? active.where((item) => _mine(item, data)).toList()
        : active;
    final shared = wish
        ? active.where((item) => !_mine(item, data)).toList()
        : <HouseholdRecord>[];
    // Automatic gift tasks show as one row per occasion, where the first of
    // them would be. A group counts as ticked off once every task in it is.
    final groups = <String, _GiftGroup>{};
    for (final record in records) {
      if (_GiftGroup.keyOf(record) case final key?) {
        (groups[key] ??= _GiftGroup.from(record)).tasks.add(record);
      }
    }
    bool groupDone(_GiftGroup group) =>
        group.tasks.every((task) => task.fields['complete'] == 'yes');
    List<_Entry> entries(
      Iterable<HouseholdRecord> items, {
      required bool done,
    }) {
      final shown = <String>{};
      return [
        for (final record in items)
          if (_GiftGroup.keyOf(record) case final key?)
            if ((keepDone || groupDone(groups[key]!) == done) && shown.add(key))
              (record: null, group: groups[key])
            else
              ...[]
          else
            (record: record, group: null),
      ];
    }

    var activeEntries = task
        ? entries(mine, done: false)
        : <_Entry>[for (final record in mine) (record: record, group: null)];
    if (data.sort == ListSort.own) {
      activeEntries = inOwnOrder(activeEntries, data.order, _keysOf);
    }
    final finishedEntries = entries(finished, done: true);
    return ListView(
      // Lay out every card so a reminder's item can be scrolled into view.
      scrollCacheExtent: widget.highlightRecordId == null
          ? null
          : const ScrollCacheExtent.pixels(100000),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 108),
      children: [
        SectionBanner(
          title: widget.list.label,
          subtitle: widget.list.description,
          actions: [
            ListMenuButton(
              label: listOptionsLabel(widget.list),
              narrowed: _filtered,
              onPressed: _saving
                  ? null
                  : () => _openOptions(
                      data,
                      mine: activeEntries,
                      finished: finishedEntries,
                    ),
            ),
          ],
        ),
        if (task && data.records.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final filter in _TaskFilter.values)
                if (filter != _TaskFilter.mine || data.roster.me.isNotEmpty)
                  ChoiceChip(
                    label: Text(switch (filter) {
                      _TaskFilter.all => 'All',
                      _TaskFilter.today => 'Today',
                      _TaskFilter.repeating => 'Repeating',
                      _TaskFilter.mine => 'Mine',
                    }),
                    selected: _taskFilter == filter,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _taskFilter = filter),
                  ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (task && data.records.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Text('Tap + to add your first task.'),
          ),
        if ((_filtered || _taskFilter != _TaskFilter.all) &&
            data.records.isNotEmpty &&
            records.isEmpty)
          const Text('No items match this filter.'),
        if (wish && mine.isNotEmpty && shared.isNotEmpty) _section('My wishes'),
        for (final (index, entry) in activeEntries.indexed) ...[
          if (byWho)
            if (whoFor(entry) case final name
                when index == 0 || name != whoFor(activeEntries[index - 1]))
              _section(name),
          entry.group == null
              ? _item(entry.record!, data)
              : _giftGroup(entry.group!, data),
        ],
        if (finishedEntries.isNotEmpty) ...[
          _section('Ticked off'),
          for (final entry in finishedEntries)
            entry.group == null
                ? _item(entry.record!, data)
                : _giftGroup(entry.group!, data),
        ],
        for (final MapEntry(key: owner, value: name) in {
          for (final wish in shared)
            _owner(wish): (wish.fields['addedBy'] ?? '').trim(),
        }.entries) ...[
          _section(
            owner.isEmpty
                ? 'From your household'
                : '${data.roster.nameOf(name)}’s wishes',
          ),
          for (final record in shared)
            if (_owner(record) == owner) _item(record, data),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.showAppBar ? AppBar(backgroundColor: paper) : null,
    body: ColoredBox(
      color: paper,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: FutureBuilder(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return OutlinedButton(
                    onPressed: _reload,
                    child: const Text('Could not load list. Retry'),
                  );
                }
                final data = snapshot.data;
                return data == null
                    ? const Center(child: CircularProgressIndicator())
                    : _list(data);
              },
            ),
          ),
        ),
      ),
    ),
  );
}

/// An occasion's automatic gift tasks, one per person, shown as one row.
class _GiftGroup {
  _GiftGroup._(this.key, this.occasionKey, this.date);

  /// What an automatic gift task's `autoGift` holds, `personId:key:date`,
  /// without the person: tasks with the same occasion and date group
  /// together. A birthday's stays with its person.
  static String? keyOf(HouseholdRecord task) {
    final parts = (task.fields['autoGift'] ?? '').split(':');
    if (parts.length != 3) return null;
    return parts[1] == 'birthday'
        ? '${parts[0]}:${parts[1]}:${parts[2]}'
        : '${parts[1]}:${parts[2]}';
  }

  factory _GiftGroup.from(HouseholdRecord task) {
    final parts = task.fields['autoGift']!.split(':');
    return _GiftGroup._(keyOf(task)!, parts[1], parts[2]);
  }

  final String key;

  /// Such as `christmas`, `birthday` or `occasion-12`.
  final String occasionKey;
  final String date;
  final tasks = <HouseholdRecord>[];

  String get label {
    final first = tasks.first.fields;
    return occasionKey == 'birthday'
        ? '${first['person'] ?? 'Someone'}’s birthday gift'
        : '${first['occasion'] ?? 'Occasion'} gifts';
  }
}

/// A row on the list: something saved, or an occasion's gift tasks.
typedef _Entry = ({HouseholdRecord? record, _GiftGroup? group});
