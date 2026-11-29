import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design.dart';
import '../../data/shopping_database.dart';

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

class RecommendationsPage extends StatefulWidget {
  const RecommendationsPage({
    super.key,
    required this.database,
    this.addOnOpen = false,
  });

  final ShoppingDatabase database;
  final bool addOnOpen;

  @override
  State<RecommendationsPage> createState() => _RecommendationsPageState();
}

class _RecommendationsPageState extends State<RecommendationsPage> {
  late var _records = widget.database.loadRecords(RecordKind.recommendations);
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

  void _reload() {
    _records = widget.database.loadRecords(RecordKind.recommendations);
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
    } catch (_) {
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
    final fields = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _RecommendationEditor(fields: record?.fields),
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

  Future<void> _toggle(HouseholdRecord record, bool finished) async {
    final fields = record.fields;
    final saved = await _save(
      () => widget.database.saveRecord(
        RecordKind.recommendations,
        {...fields, 'finished': finished ? 'yes' : 'no'},
        id: record.id,
        expected: fields,
      ),
    );
    final friend = fields['recommendedBy'] ?? '';
    if (!mounted || !saved || !finished || friend.isEmpty) return;

    final title = fields['title']!;
    final message =
        'Hi $friend, I ${_Category.fromFields(fields).verb} $title. Thanks for recommending it!';
    final copy = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Let $friend know?'),
        scrollable: true,
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Done'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Copy message'),
          ),
        ],
      ),
    );
    if (copy != true || !mounted) return;
    try {
      await Clipboard.setData(ClipboardData(text: message));
      if (mounted) _message('Message copied.');
    } catch (_) {
      if (mounted) _message('Could not copy the message.');
    }
  }

  Future<void> _delete(HouseholdRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete recommendation?'),
        content: Text(record.fields['title']!),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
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
        RecordKind.recommendations,
        record.id,
        expected: record.fields,
      ),
    );
  }

  Widget _item(HouseholdRecord record) {
    final fields = record.fields;
    final category = _Category.fromFields(fields);
    final friend = fields['recommendedBy'] ?? '';
    final added = DateTime.tryParse(fields['addedAt'] ?? '')?.toLocal();
    final dates = MaterialLocalizations.of(context);
    return Card(
      key: ValueKey(record.id),
      margin: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: CheckboxListTile(
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: const EdgeInsets.only(left: 4, right: 8),
              value: fields['finished'] == 'yes',
              onChanged: _saving
                  ? null
                  : (value) => _toggle(record, value == true),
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
                  if (added != null)
                    Text('Added ${dates.formatMediumDate(added)}'),
                ],
              ),
            ),
          ),
          PopupMenuButton<String>(
            enabled: !_saving,
            tooltip: 'Options for ${fields['title']}',
            icon: Icon(category.icon, color: sage, size: 21),
            onSelected: (action) {
              if (action == 'edit') {
                _edit(record);
              } else {
                _delete(record);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _categoryPicker() => Align(
    alignment: Alignment.centerLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 240),
      child: DropdownButtonFormField<_Category>(
        initialValue: _categoryFilter,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Category'),
        items: [
          const DropdownMenuItem(child: Text('All categories')),
          for (final category in _Category.values)
            DropdownMenuItem(value: category, child: Text(category.label)),
        ],
        onChanged: (category) => setState(() => _categoryFilter = category),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: DecoratedBox(
      decoration: const BoxDecoration(gradient: blushWash),
      child: SafeArea(
        bottom: false,
        child: SizedBox.expand(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: FutureBuilder(
                future: _records,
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
                  final records = snapshot.data;
                  if (records == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final matching = records
                      .where(
                        (record) =>
                            _categoryFilter == null ||
                            _Category.fromFields(record.fields) ==
                                _categoryFilter,
                      )
                      .toList();
                  final pending = matching
                      .where((record) => record.fields['finished'] != 'yes')
                      .toList();
                  final finished = matching
                      .where((record) => record.fields['finished'] == 'yes')
                      .toList();
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 104),
                    children: [
                      SectionBanner(
                        title: 'Recommendations',
                        subtitle: records.isEmpty
                            ? 'Save what friends suggest watching, playing or reading.'
                            : matching.isEmpty
                            ? ''
                            : pending.isEmpty
                            ? 'All caught up'
                            : '${pending.length} to try',
                        art: SectionArtwork.recommendations,
                      ),
                      const SizedBox(height: 12),
                      if (records.isNotEmpty) ...[
                        _categoryPicker(),
                        const SizedBox(height: 12),
                        if (matching.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text('No recommendations in this category.'),
                          ),
                      ],
                      if (records.isEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilledButton.icon(
                            onPressed: _saving ? null : () => _edit(),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Add a recommendation'),
                          ),
                        ),
                      for (final record in pending.reversed) _item(record),
                      if (finished.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Finished',
                            style: pageHeading.copyWith(fontSize: 22),
                          ),
                        ),
                        for (final record in finished.reversed) _item(record),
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
  const _RecommendationEditor({this.fields});

  final Map<String, String>? fields;

  @override
  State<_RecommendationEditor> createState() => _RecommendationEditorState();
}

class _RecommendationEditorState extends State<_RecommendationEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.fields?['title']);
  late final _friend = TextEditingController(
    text: widget.fields?['recommendedBy'],
  );
  late var _category = widget.fields == null
      ? _Category.movie
      : _Category.fromFields(widget.fields!);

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
      'addedAt':
          widget.fields?['addedAt'] ?? DateTime.now().toUtc().toIso8601String(),
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.fields == null ? 'Add recommendation' : 'Edit recommendation',
    ),
    scrollable: true,
    content: Form(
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
            decoration: const InputDecoration(labelText: 'Recommended by'),
            onFieldSubmitted: (_) => _submit(),
          ),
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
