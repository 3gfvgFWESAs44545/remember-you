part of 'planning_page.dart';

class _RecordEditor extends StatefulWidget {
  const _RecordEditor({
    required this.title,
    required this.fields,
    required this.initial,
    required this.linked,
    required this.household,
    this.schedule,
    this.canDelete = false,
  });

  /// Shows Delete, which closes the editor with [deleteRequest].
  final bool canDelete;
  final String title;
  final List<Field> fields;
  final Map<String, String> initial;
  final Map<RecordKind, List<HouseholdRecord>> linked;
  final bool household;
  final Future<List<int>> Function(Map<String, String>)? schedule;

  @override
  State<_RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<_RecordEditor> {
  final _form = GlobalKey<FormState>();
  late final _values = {...widget.initial};

  Future<void> _editReminderSchedule() async {
    final load = widget.schedule!;
    final initial = await load({
      ..._values,
      'title': _controllers['title']!.text,
    });
    if (!mounted) return;
    final selection = await showReminderStagesEditor(
      context,
      title: 'Reminder schedule',
      initial: initial,
      inheritLabel: 'Use global schedule',
    );
    if (selection != null && mounted) {
      setState(() => _values['reminderStages'] = selection);
    }
  }

  String get _scheduleSummary {
    final value = _values['reminderStages'];
    final stages = parseReminderStages(value);
    if (stages == null) {
      return value == null && _values['lead'] != null
          ? 'Previous reminder · ${_values['lead']}'
          : 'Uses global schedule';
    }
    if (stages.isEmpty) return 'Off';
    return stages
        .map((days) => days == 0 ? 'On the day' : '$days days before')
        .join(' · ');
  }

  String? _visibilityHint(Field field) {
    if (!widget.household || field.key != 'visibility') return null;
    // Only gifts have a private surprise to keep.
    final member = field.choices.contains('Private surprise')
        ? widget.linked[RecordKind.people]
              ?.where(
                (person) =>
                    '${person.id}' == _values['personId'] &&
                    isHouseholdMember(person),
              )
              .firstOrNull
        : null;
    if (member != null) {
      final name = member.fields['title'];
      return widget.initial['visibility'] == 'Household' &&
              widget.initial['personId'] == _values['personId']
          ? 'Shared before $name joined. It’s hidden on their phone.'
          : '$name is in your household, so this stays private to you.';
    }
    if ((_values[field.key] ?? field.choices.first) == 'Household') {
      return 'Included in the next household sync.';
    }
    if (widget.initial['visibility'] == 'Household') {
      return 'Removed from the active household on the next sync. Earlier copies may remain in GitHub’s history.';
    }
    return 'Stays on this device.';
  }

  late final _controllers = {
    for (final field in widget.fields)
      if (field.choices.isEmpty && field.relation == null)
        field.key: TextEditingController(text: _values[field.key] ?? ''),
  };

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(
    TextEditingController controller,
    DateTime? after,
  ) async {
    final first = after == null
        ? DateTime(1900)
        : DateTime(after.year, after.month, after.day + 1);
    final current = DateTime.tryParse(controller.text) ?? DateTime.now();
    final last = DateTime(
      [2200, first.year + 1, current.year].reduce((a, b) => a > b ? a : b),
      12,
      31,
    );
    final chosen = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: current.isBefore(first) ? first : current,
    );
    if (chosen != null && mounted) controller.text = dateValue(chosen);
  }

  Widget _relationField(Field field) {
    final idKey = '${field.key}Id';
    final previous = _values[idKey] ?? '';
    final label = _values[field.key] ?? '';
    final options = {
      '': 'None',
      for (final record in widget.linked[field.relation]!)
        record.id.toString(): record.fields['title']!,
    };
    final selected = label.isNotEmpty && !options.containsKey(previous)
        ? 'previous'
        : previous.isEmpty && label.isNotEmpty
        ? 'previous'
        : previous;
    if (selected == 'previous') options[selected] = label;
    return DropdownButtonFormField<String>(
      initialValue: options.containsKey(selected) ? selected : '',
      isExpanded: true,
      decoration: InputDecoration(labelText: field.label),
      items: [
        for (final option in options.entries)
          DropdownMenuItem(value: option.key, child: Text(option.value)),
      ],
      onChanged: (value) {
        if (value == null || value == 'previous') return;
        setState(() {
          _values[idKey] = value;
          _values[field.key] = value.isEmpty ? '' : options[value]!;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: SizedBox(
      width: 400,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.fields.isEmpty)
              const Text('Mark this one-off occasion complete?'),
            for (final field in widget.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: field.relation != null
                    ? _relationField(field)
                    : field.choices.isNotEmpty
                    ? DropdownButtonFormField<String>(
                        initialValue: _values[field.key] ?? field.choices.first,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: field.label,
                          helperText: _visibilityHint(field),
                          helperMaxLines: 4,
                        ),
                        items: [
                          for (final choice in field.choices)
                            DropdownMenuItem(
                              value: choice,
                              child: Text(
                                choice,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          if (field.key == 'visibility') {
                            setState(() {
                              _values[field.key] = value;
                            });
                          } else {
                            _values[field.key] = value;
                          }
                        },
                      )
                    : TextFormField(
                        controller: _controllers[field.key],
                        textCapitalization: switch (field.key) {
                          'title' when field.label == 'Name' =>
                            TextCapitalization.words,
                          'title' ||
                          'notes' ||
                          'interests' ||
                          'relationship' ||
                          'provider' ||
                          'shop' => TextCapitalization.sentences,
                          _ => TextCapitalization.none,
                        },
                        keyboardType: field.key == 'link'
                            ? TextInputType.url
                            : null,
                        decoration: InputDecoration(
                          labelText: field.label,
                          suffixIcon: field.date
                              ? const Icon(Icons.calendar_today)
                              : null,
                        ),
                        readOnly: field.date,
                        onTap: field.date
                            ? () => _pickDate(
                                _controllers[field.key]!,
                                field.after,
                              )
                            : null,
                        maxLines: field.key == 'notes' ? 3 : 1,
                        validator: (value) {
                          if (field.required && (value ?? '').trim().isEmpty) {
                            return 'Enter ${field.label.toLowerCase()}';
                          }
                          final after = field.after;
                          if (after != null &&
                              DateTime.tryParse(value ?? '')?.isAfter(after) !=
                                  true) {
                            return 'Choose a date after ${MaterialLocalizations.of(context).formatMediumDate(after)}';
                          }
                          return null;
                        },
                      ),
              ),
            if (widget.schedule != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.notifications_outlined),
                title: const Text('Reminder schedule'),
                subtitle: Text(_scheduleSummary),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _editReminderSchedule,
              ),
          ],
        ),
      ),
    ),
    actions: [
      if (widget.canDelete)
        TextButton(
          onPressed: () => Navigator.pop(context, deleteRequest),
          style: TextButton.styleFrom(
            foregroundColor: inkFor(const Color(0xffb42318)),
          ),
          child: const Text('Delete'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(context, {
            ..._values,
            for (final field in widget.fields)
              if (field.relation == null)
                field.key: field.choices.isEmpty
                    ? _controllers[field.key]!.text.trim()
                    : _values[field.key] ?? field.choices.first,
          });
        },
        child: const Text('Save'),
      ),
    ],
  );
}
