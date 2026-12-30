import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/design.dart';
import '../../app/item_sheet.dart';
import '../../app/list_menu.dart';
import '../../app/sheet.dart';
import '../../data/extra_tools.dart';
import '../../data/app_database.dart';
import '../../data/list_sort.dart';
import '../../data/occasion_calendar.dart';
import '../../log_error.dart';
import '../lists/list_copy.dart';
import '../lists/list_options.dart';

enum _Category {
  movie('Movie', Icons.movie_outlined, 'watched'),
  tv('TV show', Icons.tv_outlined, 'watched'),
  game('Game', Icons.sports_esports_outlined, 'played'),
  book('Book', Icons.menu_book_outlined, 'read'),
  podcast('Podcast', Icons.headphones_outlined, 'listened to'),
  other('Other', Icons.star_outline_rounded, 'tried');

  const _Category(this.label, this.icon, this.verb);

  final String label;
  final IconData icon;
  final String verb;

  static _Category fromFields(Map<String, String> fields) =>
      values
          .where((category) => category.name == fields['category'])
          .firstOrNull ??
      other;
}

typedef _Recommendations = ({
  List<HouseholdRecord> records,
  ListSort sort,

  /// The order they were dragged into, for My own order.
  List<String> order,
});

class RecommendationsPage extends StatefulWidget {
  const RecommendationsPage({
    super.key,
    required this.database,
    this.addOnOpen = false,
  });

  final AppDatabase database;
  final bool addOnOpen;

  @override
  State<RecommendationsPage> createState() => _RecommendationsPageState();
}

class _RecommendationsPageState extends State<RecommendationsPage> {
  late var _loaded = _load();
  _Category? _categoryFilter;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.addOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _edit();
      });
    }
  }

  Future<_Recommendations> _load() async {
    final db = widget.database;
    return (
      records: await db.loadRecords(RecordKind.recommendations),
      sort: await db.readListSort(AppList.recommendations),
      order: await db.readListOrder(AppList.recommendations),
    );
  }

  void _reload() {
    _loaded = _load();
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<bool> _save(Future<void> Function() change) async {
    if (_saving) return false;
    setState(() => _saving = true);
    try {
      await change();
      return true;
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) _message('Could not save the change. Try again.');
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _reload();
        });
      }
    }
  }

  Future<void> _edit([HouseholdRecord? record]) async {
    final fields = await showEditSheet<Map<String, String>>(
      context,
      builder: (_) => _RecommendationEditor(
        fields: record?.fields,
        people: widget.database.loadRecords(RecordKind.people),
      ),
    );
    if (fields == null || !mounted) return;
    await _save(
      () => widget.database.saveRecord(
        RecordKind.recommendations,
        fields,
        id: record?.id,
        expected: record?.fields,
      ),
    );
  }

  /// The note that goes with a thank-you, ready to copy and send.
  String _thanks(Map<String, String> fields) =>
      'Hi ${fields['recommendedBy']}, I ${_Category.fromFields(fields).verb} '
      '${fields['title']}. Thanks for recommending it!';

  /// Ticking a recommendation off turns it into a task to thank whoever
  /// recommended it. Unticking it takes the task away again if it's not done.
  Future<void> _toggle(HouseholdRecord record, bool finished) async {
    final fields = record.fields;
    final friend = (fields['recommendedBy'] ?? '').trim();
    var addedTask = false;
    var tasksOn = false;
    final saved = await _save(() async {
      final next = {...fields, 'finished': finished ? 'yes' : 'no'};
      final taskId = int.tryParse(fields['thankTaskId'] ?? '');
      if (finished && friend.isNotEmpty && !fields.containsKey('thankTaskId')) {
        tasksOn = (await widget.database.readEnabledLists()).contains(
          AppList.tasks,
        );
        if (tasksOn) {
          await widget.database.saveRecord(RecordKind.tasks, {
            'title': 'Thank $friend for recommending ${fields['title']}',
            'notes': _thanks(fields),
            'date': dateValue(DateTime.now()),
            'assignedTo': '',
            'personId': fields['recommendedById'] ?? '',
            'person': (fields['recommendedById'] ?? '').isEmpty ? '' : friend,
            'repeat': '',
            'fromRecommendation': '${record.id}',
          });
          final task = (await widget.database.loadRecords(RecordKind.tasks))
              .where(
                (task) => task.fields['fromRecommendation'] == '${record.id}',
              )
              .lastOrNull;
          next['thankTaskId'] = '${task?.id ?? ''}';
          addedTask = true;
        }
      } else if (!finished && taskId != null) {
        final task = (await widget.database.loadRecords(
          RecordKind.tasks,
        )).where((task) => task.id == taskId).firstOrNull;
        if (task != null && task.fields['complete'] != 'yes') {
          await widget.database.deleteRecord(
            RecordKind.tasks,
            task.id,
            expected: task.fields,
          );
        }
        next.remove('thankTaskId');
      }
      await widget.database.saveRecord(
        RecordKind.recommendations,
        next,
        id: record.id,
        expected: fields,
      );
    });
    if (!mounted || !saved || !finished || friend.isEmpty) return;
    if (addedTask) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Added a task to thank $friend.'),
            action: SnackBarAction(
              label: 'Copy note',
              onPressed: () => _copy(_thanks(fields)),
            ),
          ),
        );
      return;
    }
    if (tasksOn || fields.containsKey('thankTaskId')) return;
    final message = _thanks(fields);
    final copy = await showSheet<bool>(
      context,
      builder: (context) => ListSheet(
        title: 'Let $friend know?',
        detail: message,
        footer: SheetButtons(
          quiet: 'Not now',
          onQuiet: () => Navigator.pop(context, false),
          main: 'Copy message',
          onMain: () => Navigator.pop(context, true),
        ),
      ),
    );
    if (copy == true && mounted) await _copy(message);
  }

  Future<void> _copy(String message) async {
    try {
      await Clipboard.setData(ClipboardData(text: message));
      if (mounted) _message('Message copied.');
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) _message('Could not copy the message.');
    }
  }

  Future<void> _delete(HouseholdRecord record) async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete this recommendation?',
      detail: record.fields['title']!,
    );
    if (!confirmed || !mounted) return;
    await _save(
      () => widget.database.deleteRecord(
        RecordKind.recommendations,
        record.id,
        expected: record.fields,
      ),
    );
  }

  /// Opens a recommendation, with everything that can be done to it.
  Future<void> _open(HouseholdRecord record) {
    final fields = record.fields;
    final category = _Category.fromFields(fields);
    final friend = _friend(record);
    final finished = fields['finished'] == 'yes';
    final added = DateTime.tryParse(fields['addedAt'] ?? '')?.toLocal();
    return showItemSheet(
      context,
      title: fields['title']!,
      detail: finished ? 'Finished' : 'Recommendations',
      facts: [
        (label: 'Type', value: category.label, run: null),
        (label: 'Recommended by', value: friend, run: null),
        (
          label: 'Added',
          value: added == null
              ? ''
              : MaterialLocalizations.of(context).formatMediumDate(added),
          run: null,
        ),
        (
          label: 'Thank-you',
          value: fields['thankTaskId'] != null && friend.isNotEmpty
              ? 'Thank $friend is on your Task List'
              : '',
          run: null,
        ),
      ],
      menu: ItemMenu(
        edit: () => _edit(record),
        more: [
          if (friend.isNotEmpty)
            (
              art: 'menu-send',
              label: 'Copy a thank-you',
              detail: 'To send to $friend',
              run: () => _copy(_thanks(fields)),
            ),
        ],
        delete: () => _delete(record),
      ),
      main: (
        label: finished ? 'Put it back on the list' : 'Tick off',
        icon: finished ? Icons.undo_rounded : Icons.check_rounded,
        run: () => _toggle(record, !finished),
      ),
    );
  }

  Widget _item(HouseholdRecord record) {
    final fields = record.fields;
    final category = _Category.fromFields(fields);
    final friend = fields['recommendedBy'] ?? '';
    final added = DateTime.tryParse(fields['addedAt'] ?? '')?.toLocal();
    final dates = MaterialLocalizations.of(context);
    // Laid out like a task: tick on the left, tap the row to open it.
    return Card(
      key: ValueKey(record.id),
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 4, right: 16),
        leading: Checkbox(
          value: fields['finished'] == 'yes',
          onChanged: _saving ? null : (value) => _toggle(record, value == true),
        ),
        title: Text(
          fields['title']!,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              friend.isEmpty
                  ? category.label
                  : '${category.label} · From $friend',
            ),
            if (fields['thankTaskId'] != null && friend.isNotEmpty)
              Row(
                children: [
                  Icon(Icons.favorite_border_rounded, size: 14, color: accent),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Thank $friend is on your Task List',
                      style: TextStyle(color: accent),
                    ),
                  ),
                ],
              )
            else if (added != null)
              Text('Added ${dates.formatMediumDate(added)}'),
          ],
        ),
        onTap: _saving ? null : () => _open(record),
      ),
    );
  }

  Widget _section(String label) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 8),
    child: Text(label, style: pageHeading.copyWith(fontSize: 22)),
  );

  static String _friend(HouseholdRecord record) =>
      (record.fields['recommendedBy'] ?? '').trim();

  /// [records] as they're sorted. They come in the order they were added.
  List<HouseholdRecord> _sorted(
    Iterable<HouseholdRecord> records,
    _Recommendations data,
  ) {
    final newest = records.toList().reversed.toList();
    if (data.sort == ListSort.own) {
      return inOwnOrder(newest, data.order, (record) => ['${record.id}']);
    }
    String key(HouseholdRecord record) => switch (data.sort) {
      ListSort.name => record.fields['title']!.toLowerCase(),
      // Anything without a name goes last.
      ListSort.who when _friend(record).isEmpty => '\u{10ffff}',
      ListSort.who => _friend(record).toLowerCase(),
      _ => '',
    };
    return newest..sort((a, b) {
      final first = key(a).compareTo(key(b));
      return first == 0 ? b.id.compareTo(a.id) : first;
    });
  }

  /// Everything to do with the whole list, from its ⋯ button.
  Future<void> _openOptions(
    _Recommendations data, {
    required List<HouseholdRecord> pending,
    required List<HouseholdRecord> finished,
  }) async {
    await showListOptions(
      context,
      database: widget.database,
      list: AppList.recommendations,
      sort: data.sort,
      copy: ListCopy(
        title: 'Recommendations',
        detailsLabel: 'What each one is',
        whoLabel: 'Who recommended it',
        left: 'to try',
        sections: [
          (
            heading: '',
            items: [
              for (final record in [...pending, ...finished])
                CopyItem(
                  record.fields['title']!,
                  about: _Category.fromFields(record.fields).label,
                  who: _friend(record).isEmpty ? '' : 'from ${_friend(record)}',
                  done: record.fields['finished'] == 'yes',
                ),
            ],
          ),
        ],
      ),
      order: [
        for (final record in pending)
          (
            keys: ['${record.id}'],
            title: record.fields['title']!,
            detail: _Category.fromFields(record.fields).label,
          ),
      ],
      known: {for (final record in data.records) '${record.id}'},
      show: data.records.isEmpty
          ? null
          : (
              detail: _categoryFilter?.label ?? 'All categories',
              pick: () async {
                final picked = await pickFromList<_Category?>(
                  context,
                  title: 'Show',
                  selected: _categoryFilter,
                  choices: [
                    (value: null, label: 'All categories', detail: ''),
                    for (final category in _Category.values)
                      (value: category, label: category.label, detail: ''),
                  ],
                );
                if (picked == null || !mounted) return;
                setState(() => _categoryFilter = picked.value);
              },
            ),
    );
    if (mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ColoredBox(
      color: paper,
      child: SafeArea(
        bottom: false,
        child: SizedBox.expand(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: FutureBuilder(
                future: _loaded,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: OutlinedButton(
                        onPressed: () => setState(_reload),
                        child: const Text(
                          'Could not load recommendations. Retry',
                        ),
                      ),
                    );
                  }
                  final data = snapshot.data;
                  if (data == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final records = data.records;
                  final byFriend = data.sort == ListSort.who;
                  final matching = records
                      .where(
                        (record) =>
                            _categoryFilter == null ||
                            _Category.fromFields(record.fields) ==
                                _categoryFilter,
                      )
                      .toList();
                  final pending = _sorted(
                    matching.where(
                      (record) => record.fields['finished'] != 'yes',
                    ),
                    data,
                  );
                  final finished = matching.reversed
                      .where((record) => record.fields['finished'] == 'yes')
                      .toList();
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 104),
                    children: [
                      SectionBanner(
                        title: 'Recommendations',
                        subtitle: records.isEmpty
                            ? 'What friends say to try'
                            : matching.isEmpty
                            ? ''
                            : pending.isEmpty
                            ? 'All caught up'
                            : '${pending.length} to try',
                        actions: [
                          ListMenuButton(
                            label: listOptionsLabel(AppList.recommendations),
                            narrowed: _categoryFilter != null,
                            onPressed: _saving
                                ? null
                                : () => _openOptions(
                                    data,
                                    pending: pending,
                                    finished: finished,
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (records.isNotEmpty) ...[
                        if (matching.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text('No recommendations in this category.'),
                          ),
                      ],
                      if (records.isEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Tap + to save your first recommendation.',
                            style: TextStyle(color: muted),
                          ),
                        ),
                      for (final (index, record) in pending.indexed) ...[
                        if (byFriend &&
                            (index == 0 ||
                                _friend(record).toLowerCase() !=
                                    _friend(pending[index - 1]).toLowerCase()))
                          _section(
                            _friend(record).isEmpty
                                ? 'Nobody named'
                                : 'From ${_friend(record)}',
                          ),
                        _item(record),
                      ],
                      if (finished.isNotEmpty) ...[
                        _section('Finished'),
                        for (final record in finished) _item(record),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _RecommendationEditor extends StatefulWidget {
  const _RecommendationEditor({this.fields, required this.people});

  final Map<String, String>? fields;

  /// People already in the app, offered as you type who recommended it.
  final Future<List<HouseholdRecord>> people;

  @override
  State<_RecommendationEditor> createState() => _RecommendationEditorState();
}

class _RecommendationEditorState extends State<_RecommendationEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.fields?['title']);
  late final _friend = TextEditingController(
    text: widget.fields?['recommendedBy'],
  );
  late String? _friendId = widget.fields?['recommendedById'];
  List<HouseholdRecord> _people = const [];
  late var _category = widget.fields == null
      ? _Category.movie
      : _Category.fromFields(widget.fields!);

  @override
  void initState() {
    super.initState();
    widget.people.then((people) {
      if (mounted) setState(() => _people = people);
    }, onError: (_) {});
    _friend.addListener(() {
      final match = _people
          .where((p) => p.fields['title']?.trim() == _friend.text.trim())
          .firstOrNull;
      final id = match == null ? null : '${match.id}';
      if (id != _friendId) setState(() => _friendId = id);
      setState(() {});
    });
  }

  /// Up to five people whose names match what's typed so far.
  List<HouseholdRecord> get _suggestions {
    final typed = _friend.text.trim().toLowerCase();
    return _people
        .where((person) {
          final name = (person.fields['title'] ?? '').toLowerCase();
          if (name.isEmpty || name == typed) return false;
          return typed.isEmpty ||
              name.startsWith(typed) ||
              name.contains(' $typed');
        })
        .take(5)
        .toList();
  }

  @override
  void dispose() {
    _title.dispose();
    _friend.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, {
      ...?widget.fields,
      'title': _title.text.trim(),
      'category': _category.name,
      'recommendedBy': _friend.text.trim(),
      'recommendedById': _friendId ?? '',
      'addedAt':
          widget.fields?['addedAt'] ?? DateTime.now().toUtc().toIso8601String(),
    });
  }

  @override
  Widget build(BuildContext context) => EditSheet(
    title: widget.fields == null ? 'Add recommendation' : 'Edit recommendation',
    onSave: _submit,
    child: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _title,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Title'),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Enter a title.' : null,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<_Category>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Type'),
            items: [
              for (final category in _Category.values)
                DropdownMenuItem(value: category, child: Text(category.label)),
            ],
            onChanged: (category) {
              if (category != null) setState(() => _category = category);
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _friend,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Recommended by',
              helperText: _people.isEmpty
                  ? null
                  : 'Pick someone below or type any name',
              suffixIcon: _friendId == null
                  ? null
                  : Icon(Icons.person_rounded, color: accent),
            ),
            onFieldSubmitted: (_) => _submit(),
          ),
          if (_suggestions case final people when people.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final person in people)
                    ActionChip(
                      key: ValueKey('recommender-${person.id}'),
                      avatar: Icon(
                        Icons.person_outline_rounded,
                        size: 16,
                        color: accent,
                      ),
                      label: Text(person.fields['title'] ?? ''),
                      onPressed: () {
                        _friend.text = person.fields['title'] ?? '';
                        _friend.selection = TextSelection.collapsed(
                          offset: _friend.text.length,
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
