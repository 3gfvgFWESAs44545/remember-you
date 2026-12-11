import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design.dart';
import '../../app/list_filter_button.dart';
import '../../data/extra_tools.dart';
import '../../data/occasion_calendar.dart';
import '../../data/optional_list_dates.dart';
import '../../data/shopping_database.dart';
import '../../data/task_repeat.dart';
import 'list_settings_page.dart';
import 'task_editor_page.dart';
import 'task_settings_page.dart';

typedef _ListData = ({
  List<HouseholdRecord> records,
  Map<int, HouseholdRecord> people,
  List<String> members,
  String login,
  TaskPreferences? tasks,
  int catchUpDays,
  bool shareWishes,
});

enum _TaskFilter { all, today, repeating, mine }

class OptionalListPage extends StatefulWidget {
  const OptionalListPage({
    super.key,
    required this.database,
    required this.list,
    required this.onChanged,
    this.addOnOpen = false,
    this.highlightRecordId,
  });

  final ShoppingDatabase database;
  final OptionalList list;
  final Future<void> Function() onChanged;
  final bool addOnOpen;

  /// A task or catch-up opened from a phone reminder: scrolled to and marked.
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
  final _highlightKey = GlobalKey();
  late int? _highlighted = widget.highlightRecordId;
  Timer? _highlightTimer;

  RecordKind get _kind => switch (widget.list) {
    OptionalList.tasks => RecordKind.tasks,
    OptionalList.catchUp => RecordKind.catchUp,
    OptionalList.wishes => RecordKind.wishes,
    OptionalList.recommendations => throw StateError(
      'Use the Recommendations page',
    ),
  };

  String get _itemName => switch (widget.list) {
    OptionalList.tasks => 'task',
    OptionalList.catchUp => 'person to catch up with',
    _ => 'wish',
  };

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
    } catch (_) {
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
    final login = db.sharedShopping
        ? await db.readSetting(householdLoginKey) ?? ''
        : '';
    final rawMembers = db.sharedShopping
        ? await db.readSetting(householdMembersKey)
        : null;
    List<String> members = [];
    try {
      final parsed = jsonDecode(rawMembers ?? '[]');
      if (parsed is List) members = parsed.whereType<String>().toList();
    } on FormatException {
      // A later household sync refreshes the roster.
    }
    return (
      records: await db.loadRecords(_kind),
      people: widget.list == OptionalList.catchUp
          ? {
              for (final person in await db.loadRecords(RecordKind.people))
                person.id: person,
            }
          : <int, HouseholdRecord>{},
      members: members,
      login: login,
      tasks: widget.list == OptionalList.tasks
          ? await loadTaskPreferences(db)
          : null,
      catchUpDays: await loadCatchUpDefaultDays(db),
      shareWishes: await loadWishesShareByDefault(db),
    );
  }

  void _reload() => setState(() {
    _data = _load();
  });

  Future<void> _openSettings() async {
    final page = switch (widget.list) {
      OptionalList.tasks => TaskSettingsPage(database: widget.database),
      OptionalList.catchUp || OptionalList.wishes => ListSettingsPage(
        database: widget.database,
        list: widget.list,
      ),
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
    } catch (_) {
      if (mounted) {
        _reload();
        _message('Could not save the change. Try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(_ListData data, [HouseholdRecord? record]) async {
    if (widget.list == OptionalList.tasks) {
      await _save(() async {
        await editTask(context, widget.database, record: record);
      });
      return;
    }
    if (widget.list == OptionalList.catchUp &&
        record == null &&
        data.people.isEmpty) {
      _message('Add someone in People first.');
      return;
    }
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _ListEditor(
        list: widget.list,
        data: data,
        record: record,
        household: widget.database.sharedShopping,
      ),
    );
    if (result == null || !mounted) return;
    await _save(
      () => widget.database.saveRecord(
        _kind,
        result,
        id: record?.id,
        expected: record?.fields,
      ),
    );
  }

  Future<void> _delete(HouseholdRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          widget.list == OptionalList.catchUp
              ? 'Remove visit history?'
              : 'Delete $_itemName?',
        ),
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

  Future<void> _logVisit(HouseholdRecord record) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      helpText: 'When did you catch up?',
      initialDate: today,
      firstDate: DateTime(1900),
      lastDate: today,
    );
    if (date == null || !mounted) return;
    final dates = {...visitDates(record.fields), dateValue(date)}.toList()
      ..sort();
    await _save(
      () => widget.database.saveRecord(
        _kind,
        {...record.fields, 'visitDates': jsonEncode(dates)},
        id: record.id,
        expected: record.fields,
      ),
    );
  }

  bool _mine(HouseholdRecord wish, _ListData data) {
    final author = wish.fields['addedBy'];
    return wish.fields['visibility'] != 'Household' ||
        (author != null && author.toLowerCase() == data.login.toLowerCase());
  }

  Future<void> _copy(Iterable<HouseholdRecord> wishes) async {
    final message = [
      for (final wish in wishes)
        [
          wish.fields['title']!,
          if ((wish.fields['link'] ?? '').isNotEmpty) wish.fields['link']!,
          if ((wish.fields['notes'] ?? '').isNotEmpty) wish.fields['notes']!,
        ].join('\n'),
    ].join('\n\n');
    try {
      await Clipboard.setData(ClipboardData(text: message));
      if (mounted) _message('Copied. Paste it into a message to share.');
    } catch (_) {
      if (mounted) _message('Could not copy the list.');
    }
  }

  String _date(String value) =>
      MaterialLocalizations.of(context).formatMediumDate(DateTime.parse(value));

  Widget _item(HouseholdRecord record, _ListData data) {
    final fields = record.fields;
    final person =
        data.people[int.tryParse(fields['personId'] ?? '')]?.fields['title'];
    final title = person ?? fields['title']!;
    final visits = visitDates(fields);
    final nextVisit = catchUpDue(fields);
    final needsVisit =
        nextVisit != null &&
        !nextVisit.isAfter(DateUtils.dateOnly(DateTime.now()));
    final task = widget.list == OptionalList.tasks;
    final catchUp = widget.list == OptionalList.catchUp;
    final wish = widget.list == OptionalList.wishes;
    final mine = !wish || _mine(record, data);
    final repeat = task ? TaskRepeat.parse(fields['repeat']) : null;
    final lines = [
      if (repeat != null) '↻ ${repeat.label}',
      if (task && DateTime.tryParse(fields['date'] ?? '') != null)
        'Due ${_date(fields['date']!)}',
      if (task && (fields['assignedTo'] ?? '').isNotEmpty)
        'Assigned to @${fields['assignedTo']}',
      if (task && (fields['person'] ?? '').isNotEmpty)
        (fields['autoGift'] ?? '').isNotEmpty
            ? 'Added for ${fields['person']}’s ${fields['occasion'] ?? 'occasion'} · Auto'
            : 'For ${fields['person']}',
      if (catchUp)
        visits.isEmpty
            ? 'No visits logged'
            : 'Last caught up ${_date(visits.last)}',
      if (catchUp && needsVisit && person != null)
        catchUpSuggestion(person, record.id)
      else if (catchUp && nextVisit != null && person != null)
        'Reminder ${_date(dateValue(nextVisit))}',
      if (wish)
        mine
            ? (fields['visibility'] == 'Household'
                  ? 'Shared with household'
                  : 'Private')
            : 'From @${fields['addedBy']}',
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
                              ? const TextStyle(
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
              PopupMenuButton<String>(
                tooltip: 'Options for $title',
                enabled: !_saving,
                onSelected: (action) {
                  switch (action) {
                    case 'edit':
                      _edit(data, record);
                    case 'delete':
                      _delete(record);
                    case 'copy':
                      _copy([record]);
                  }
                },
                itemBuilder: (_) => [
                  if (wish)
                    const PopupMenuItem(
                      value: 'copy',
                      child: Text('Copy idea'),
                    ),
                  if (mine) ...[
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ],
              ),
            ],
          ),
          if (catchUp)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: TextButton.icon(
                  onPressed: _saving || person == null
                      ? null
                      : () => _logVisit(record),
                  icon: const Icon(Icons.event_available_outlined),
                  label: const Text('Log visit'),
                ),
              ),
            ),
          if (catchUp && visits.isNotEmpty)
            ExpansionTile(
              title: Text('Visit history (${visits.length})'),
              children: [
                for (final date in visits.reversed)
                  ListTile(dense: true, title: Text(_date(date))),
              ],
            ),
        ],
      ),
    );
  }

  Widget _section(String label) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 8),
    child: Text(label, style: pageHeading.copyWith(fontSize: 22)),
  );

  Widget _list(_ListData data) {
    final filterLabel = switch (widget.list) {
      OptionalList.tasks => null,
      OptionalList.catchUp => 'Due to catch up',
      OptionalList.wishes when widget.database.sharedShopping =>
        'My ideas only',
      _ => null,
    };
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
            fields['assignedTo']?.toLowerCase() == data.login.toLowerCase(),
        };
      }
      if (!_filtered || filterLabel == null) return true;
      return switch (widget.list) {
        OptionalList.tasks =>
          record.fields['assignedTo']?.toLowerCase() ==
              data.login.toLowerCase(),
        OptionalList.catchUp =>
          !(catchUpDue(record.fields)?.isAfter(today) ?? true),
        OptionalList.wishes => _mine(record, data),
        _ => false,
      };
    }).toList();
    final task = widget.list == OptionalList.tasks;
    final wish = widget.list == OptionalList.wishes;
    final keepDone = taskPreferences?.done == TaskDoneStyle.keep;
    final active = task
        ? records
              .where((item) => keepDone || item.fields['complete'] != 'yes')
              .toList()
        : records;
    if (task) {
      String due(HouseholdRecord item) =>
          (item.fields['date'] ?? '').isEmpty ? '9999' : item.fields['date']!;
      active.sort((a, b) {
        if (taskPreferences?.sort == TaskSort.newest) {
          return b.id.compareTo(a.id);
        }
        final date = due(a).compareTo(due(b));
        return date == 0 ? b.id.compareTo(a.id) : date;
      });
    }
    final finished = task && !keepDone
        ? records.where((item) => item.fields['complete'] == 'yes').toList()
        : <HouseholdRecord>[];
    final mine = wish
        ? records.where((item) => _mine(item, data)).toList()
        : active;
    final shared = wish
        ? records.where((item) => !_mine(item, data)).toList()
        : <HouseholdRecord>[];
    final showFilter = filterLabel != null && data.records.isNotEmpty;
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
          art: switch (widget.list) {
            OptionalList.tasks => SectionArtwork.lifeAdmin,
            OptionalList.catchUp => SectionArtwork.people,
            _ => SectionArtwork.gifts,
          },
          actions: [
            if (switch (widget.list) {
                  OptionalList.tasks =>
                    'Task list settings: repeats, done tasks, defaults',
                  OptionalList.catchUp => 'Catch Up settings: how often',
                  OptionalList.wishes => 'Wish List settings: sharing',
                  OptionalList.recommendations => null,
                }
                case final tooltip?)
              CircleIconButton(
                icon: Icons.settings_outlined,
                tooltip: tooltip,
                onPressed: _saving ? null : _openSettings,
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
                if (filter != _TaskFilter.mine || data.login.isNotEmpty)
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
        if (!task || showFilter) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 10,
                  children: [
                    if (!task)
                      FilledButton.icon(
                        onPressed: _saving ? null : () => _edit(data),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(
                          widget.list == OptionalList.catchUp
                              ? 'Track a person'
                              : 'Add $_itemName',
                        ),
                      ),
                    if (wish && mine.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => _copy(mine),
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('Copy my list'),
                      ),
                  ],
                ),
              ),
              if (showFilter)
                ListFilterButton(
                  value: _filtered,
                  options: {false: 'All', true: filterLabel},
                  onChanged: (selected) => setState(() => _filtered = selected),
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
        if (widget.list == OptionalList.catchUp && data.people.isEmpty)
          const Text(
            'Add friends or family in People to start tracking visits.',
          ),
        if ((_filtered || _taskFilter != _TaskFilter.all) &&
            data.records.isNotEmpty &&
            records.isEmpty)
          const Text('No items match this filter.'),
        if (wish && mine.isNotEmpty && shared.isNotEmpty) _section('My ideas'),
        for (final record in mine) _item(record, data),
        if (finished.isNotEmpty) ...[
          _section('Ticked off'),
          for (final record in finished) _item(record, data),
        ],
        if (shared.isNotEmpty) ...[
          _section('From your household'),
          for (final record in shared) _item(record, data),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: DecoratedBox(
      decoration: const BoxDecoration(gradient: blushWash),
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

class _ListEditor extends StatefulWidget {
  const _ListEditor({
    required this.list,
    required this.data,
    required this.record,
    required this.household,
  });

  final OptionalList list;
  final _ListData data;
  final HouseholdRecord? record;
  final bool household;

  @override
  State<_ListEditor> createState() => _ListEditorState();
}

class _ListEditorState extends State<_ListEditor> {
  final _form = GlobalKey<FormState>();
  Map<String, String> get _fields => widget.record?.fields ?? const {};
  late final _title = TextEditingController(text: _fields['title']);
  late final _link = TextEditingController(text: _fields['link']);
  late final _notes = TextEditingController(text: _fields['notes']);
  late final _days = TextEditingController(
    text: _fields['remindAfterDays'] ?? '${widget.data.catchUpDays}',
  );
  late int? _person = int.tryParse(_fields['personId'] ?? '');
  late String? _assignee =
      widget.record == null && widget.data.tasks?.assignToMe == true
      ? widget.data.login
      : _fields['assignedTo'];
  late TaskRepeat? _repeat = TaskRepeat.parse(_fields['repeat']);
  late final _everyDays = TextEditingController(
    text: switch (_repeat) {
      EveryDays(:final days) when days > 1 => '$days',
      _ => '3',
    },
  );
  late DateTime? _date = DateTime.tryParse(_fields['date'] ?? '');
  DateTime? _firstVisit;
  late bool _shared = widget.record == null
      ? widget.household && widget.data.shareWishes
      : _fields['visibility'] == 'Household';

  @override
  void dispose() {
    _title.dispose();
    _link.dispose();
    _notes.dispose();
    _days.dispose();
    _everyDays.dispose();
    super.dispose();
  }

  Future<void> _pickDate({bool visit = false}) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      helpText: visit ? 'When did you catch up?' : 'When is it due?',
      firstDate: DateTime(1900),
      initialDate: (visit ? _firstVisit : _date) ?? today,
      lastDate: visit ? today : DateTime(2101),
    );
    if (date != null && mounted) {
      setState(() {
        if (visit) {
          _firstVisit = date;
        } else {
          _date = date;
        }
      });
    }
  }

  Widget _repeatPicker() {
    final kind = switch (_repeat) {
      null => 'none',
      EveryDays(:final days) => days == 1 ? 'daily' : 'every',
      Weekly() => 'weekly',
      Monthly() => 'monthly',
      Yearly() => 'yearly',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: kind,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Repeat',
            prefixIcon: Icon(Icons.repeat_rounded),
          ),
          items: const [
            DropdownMenuItem(value: 'none', child: Text('Does not repeat')),
            DropdownMenuItem(value: 'daily', child: Text('Daily')),
            DropdownMenuItem(
              value: 'weekly',
              child: Text('Weekly on set days'),
            ),
            DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
            DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
            DropdownMenuItem(value: 'every', child: Text('Every few days')),
          ],
          onChanged: (value) => setState(() {
            _repeat = switch (value) {
              'daily' => const EveryDays(1),
              'weekly' => Weekly({(_date ?? DateTime.now()).weekday}),
              'monthly' => const Monthly(),
              'yearly' => const Yearly(),
              'every' => EveryDays(int.tryParse(_everyDays.text) ?? 3),
              _ => null,
            };
          }),
        ),
        if (_repeat case Weekly(:final weekdays)) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var day = 1; day <= 7; day++)
                FilterChip(
                  label: Text(Weekly.names[day - 1].substring(0, 3)),
                  tooltip: Weekly.names[day - 1],
                  selected: weekdays.contains(day),
                  showCheckmark: false,
                  onSelected: (on) => setState(() {
                    final next = {...weekdays};
                    on ? next.add(day) : next.remove(day);
                    _repeat = Weekly(next);
                  }),
                ),
            ],
          ),
        ],
        if (_repeat case EveryDays(:final days) when days > 1) ...[
          const SizedBox(height: 10),
          TextFormField(
            controller: _everyDays,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Every how many days?',
            ),
            validator: (value) {
              final days = int.tryParse(value?.trim() ?? '');
              return days == null || days < 2 || days > 365
                  ? 'Enter 2 to 365 days.'
                  : null;
            },
          ),
        ],
      ],
    );
  }

  String _dateLabel(DateTime date) =>
      MaterialLocalizations.of(context).formatMediumDate(date);

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final data = switch (widget.list) {
      OptionalList.tasks => {
        ..._fields,
        'title': _title.text.trim(),
        'date': _date == null ? '' : dateValue(_date!),
        'assignedTo': _assignee ?? '',
        'repeat': switch (_repeat) {
          EveryDays(:final days) when days > 1 => EveryDays(
            int.tryParse(_everyDays.text.trim()) ?? days,
          ).value,
          final repeat? => repeat.value,
          null => '',
        },
      },
      OptionalList.catchUp => {
        ..._fields,
        'title':
            widget.data.people[_person]?.fields['title'] ?? _fields['title']!,
        'personId': '$_person',
        'startedAt': _fields['startedAt'] ?? dateValue(DateTime.now()),
        'visitDates':
            _fields['visitDates'] ??
            jsonEncode([if (_firstVisit != null) dateValue(_firstVisit!)]),
        'remindAfterDays': _days.text.trim(),
      },
      _ => {
        ..._fields,
        'title': _title.text.trim(),
        'link': _link.text.trim(),
        'notes': _notes.text.trim(),
        'addedBy': _shared ? widget.data.login : '',
        'visibility': _shared ? 'Household' : 'Private',
      },
    };
    Navigator.pop(context, data);
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.list == OptionalList.tasks;
    final catchUp = widget.list == OptionalList.catchUp;
    final wish = widget.list == OptionalList.wishes;
    final editing = widget.record != null;
    final tracked = widget.data.records
        .map((item) => item.fields['personId'])
        .toSet();
    final people = [
      for (final person in widget.data.people.values)
        if (!tracked.contains('${person.id}')) person,
    ];
    final members = {
      if (_assignee case final name? when name.isNotEmpty) name,
      ...widget.data.members,
    };
    return AlertDialog(
      title: Text(
        catchUp
            ? (editing ? 'Visit reminder' : 'Who do you want to catch up with?')
            : '${editing ? 'Edit' : 'Add'} ${task ? 'task' : 'wish'}',
      ),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!catchUp)
              TextFormField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: task ? 'Task' : 'Gift idea',
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Enter a name.' : null,
              ),
            if (task) ...[
              const SizedBox(height: 10),
              Wrap(
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.event_outlined),
                    label: Text(
                      _date == null
                          ? 'Set due date'
                          : 'Due ${_dateLabel(_date!)}',
                    ),
                  ),
                  if (_date != null)
                    TextButton(
                      onPressed: () => setState(() => _date = null),
                      child: const Text('Clear'),
                    ),
                ],
              ),
              if (widget.data.tasks?.allowRepeats ?? false) ...[
                const SizedBox(height: 10),
                _repeatPicker(),
              ],
              if (widget.household) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _assignee?.isNotEmpty == true ? _assignee : '',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Assigned to'),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Unassigned'),
                    ),
                    for (final member in members)
                      DropdownMenuItem(value: member, child: Text('@$member')),
                  ],
                  onChanged: (value) => _assignee = value,
                ),
                const SizedBox(height: 8),
                Text(
                  members.isEmpty
                      ? 'Sync with GitHub to load household members.'
                      : 'Only the assigned member gets an alert after syncing with phone reminders on.',
                ),
              ],
            ],
            if (catchUp) ...[
              if (!editing) ...[
                DropdownButtonFormField<int>(
                  initialValue: _person,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Person'),
                  items: [
                    for (final person in people)
                      DropdownMenuItem(
                        value: person.id,
                        child: Text(person.fields['title']!),
                      ),
                  ],
                  onChanged: (value) => _person = value,
                  validator: (value) =>
                      value == null ? 'Choose a person.' : null,
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _pickDate(visit: true),
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    _firstVisit == null
                        ? 'Last visit (optional)'
                        : _dateLabel(_firstVisit!),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextFormField(
                controller: _days,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Remind me after (days)',
                  helperText: 'Enter 0 to turn reminders off.',
                ),
                validator: (value) {
                  final days = int.tryParse(value?.trim() ?? '');
                  return days == null || days < 0 || days > 365
                      ? 'Enter 0 to 365 days.'
                      : null;
                },
              ),
            ],
            if (wish) ...[
              const SizedBox(height: 10),
              TextFormField(
                controller: _link,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Link (optional)'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notes,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
              ),
              if (widget.household)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _shared,
                  title: const Text('Share with household'),
                  subtitle: Text(
                    widget.data.login.isEmpty
                        ? 'Sync with GitHub before sharing.'
                        : 'Other members can see this idea after they sync.',
                  ),
                  onChanged: widget.data.login.isEmpty
                      ? null
                      : (value) => setState(() => _shared = value),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
