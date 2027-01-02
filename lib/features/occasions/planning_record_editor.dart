part of 'planning_page.dart';

List<Field> _fieldsFor(RecordKind kind) => [
  field('title', kind == RecordKind.people ? 'Name' : 'Title', required: true),
  ...switch (kind) {
    RecordKind.people => [
      field('date', 'Birthday', date: true),
      field('relationship', 'Relationship'),
      field('interests', 'Interests'),
    ],
    RecordKind.occasions => [
      field('person', 'Person', relation: RecordKind.people),
      field('date', 'Next occurrence', date: true, required: true),
      field(
        'recurrence',
        'Repeats',
        choices: ['Yearly', 'One-off', ...OccasionPreset.calendarRules.keys],
      ),
      field(
        'lead',
        'Remind me',
        choices: [
          '7 days before',
          '14 days before',
          '30 days before',
          'On the day',
        ],
      ),
    ],
    RecordKind.gifts => [
      field('person', 'Recipient', relation: RecordKind.people),
      field('occasion', 'Occasion', relation: RecordKind.occasions),
      field('cost', 'Budget or price'),
      field('shop', 'Shop'),
      field('status', 'Status', choices: ['Idea', 'To buy', 'Bought', 'Given']),
      field(
        'visibility',
        'Visibility',
        choices: ['Private surprise', 'Household'],
      ),
      field('link', 'Link'),
    ],
    RecordKind.renewals => [
      field('date', 'Next due date', date: true, required: true),
      field(
        'recurrence',
        'Repeats',
        choices: [
          'Yearly',
          'Monthly',
          'Quarterly',
          'Every six months',
          'Custom',
          'One-off',
        ],
      ),
      field(
        'lead',
        'Remind me',
        choices: [
          '30 days before',
          '14 days before',
          '7 days before',
          'On the day',
        ],
      ),
      field('provider', 'Provider'),
      field('cost', 'Amount paid'),
      field('reference', 'Reference'),
      field('link', 'Link'),
      field('person', 'Assigned to', relation: RecordKind.people),
      field('visibility', 'Visibility', choices: ['Private', 'Household']),
    ],
    RecordKind.recommendations ||
    RecordKind.tasks ||
    RecordKind.catchUp ||
    RecordKind.wishes => throw StateError('This kind does not use the planner'),
  },
  field('notes', 'Notes'),
];

/// Asks for the details of a record in a panel. Null when it's cancelled.
Future<Map<String, String>?> _showEditor(
  BuildContext context,
  AppDatabase database,
  String title,
  List<Field> fields,
  Map<String, String> values, {
  Future<List<int>> Function(Map<String, String>)? schedule,
  bool gift = false,
}) async {
  final kinds = fields.map((field) => field.relation).nonNulls.toSet();
  final linked = <RecordKind, List<HouseholdRecord>>{};
  try {
    for (final kind in kinds) {
      linked[kind] = gift && kind == RecordKind.people
          ? await database.loadPeopleToBuyFor()
          : await database.loadRecords(kind);
    }
  } catch (error, stack) {
    logError(error, stack);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not load linked records. Try again.'),
        ),
      );
    }
    return null;
  }
  if (!context.mounted) return null;
  return showEditSheet<Map<String, String>>(
    context,
    builder: (_) => _RecordEditor(
      title: title,
      fields: fields,
      initial: values,
      linked: linked,
      household: database.isHousehold,
      schedule: schedule,
    ),
  );
}

class _RecordEditor extends StatefulWidget {
  const _RecordEditor({
    required this.title,
    required this.fields,
    required this.initial,
    required this.linked,
    required this.household,
    this.schedule,
  });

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
    if (chosen != null && mounted) {
      setState(() => controller.text = dateValue(chosen));
    }
  }

  /// How often it comes round. The usual choices are all in the list, and
  /// Custom… opens the rest.
  Widget _repeatField(Field field) {
    final value = _values[field.key] ?? field.choices.first;
    final custom = TaskRepeat.parse(value);
    final date = DateTime.tryParse(_controllers['date']!.text);
    final selected = custom == null ? value : _customRepeat;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          // Shows what's saved again when Custom… is opened and cancelled.
          key: ValueKey('repeat-$selected-$_customTries'),
          initialValue: selected,
          isExpanded: true,
          decoration: InputDecoration(labelText: field.label),
          items: [
            for (final choice in {
              ...field.choices,
              if (custom == null) value,
              _customRepeat,
            })
              DropdownMenuItem(
                value: choice,
                child: Text(
                  choice == 'Custom' ? 'I’ll pick each date' : choice,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (choice) {
            if (choice == _customRepeat) {
              _pickRepeat(field);
            } else if (choice != null) {
              setState(() => _values[field.key] = choice);
            }
          },
        ),
        if ((custom, date) case (final repeat?, final date?)) ...[
          const SizedBox(height: 8),
          SettingsGroup(
            children: [
              RepeatSummary(
                repeat: repeat,
                first: date,
                done: 'do it',
                onTap: () => _pickRepeat(field),
              ),
            ],
          ),
        ],
      ],
    );
  }

  static const _customRepeat = 'Custom…';
  int _customTries = 0;

  Future<void> _pickRepeat(Field field) async {
    final value = _values[field.key] ?? field.choices.first;
    final today = DateUtils.dateOnly(DateTime.now());
    final date = _controllers['date']!;
    final due = DateTime.tryParse(date.text) ?? today;
    // Occasions happen whether or not anyone ticks them off.
    final occasion = field.choices.contains(easterRecurrence);
    final repeat = await showCustomRepeat(
      context,
      repeat:
          TaskRepeat.parse(value) ??
          switch (value) {
            'Monthly' => const Monthly(fromDone: false),
            'Quarterly' => const Monthly(months: 3, fromDone: false),
            'Every six months' => const Monthly(months: 6, fromDone: false),
            _ => const Yearly(fromDone: false),
          },
      date: due,
      today: today,
      done: occasion ? null : 'do it',
      units: occasion ? const ['week', 'month', 'year'] : repeatUnits,
    );
    if (!mounted) return;
    setState(() {
      _customTries++;
      if (repeat == null) return;
      _values[field.key] = repeat.value;
      date.text = dateValue(repeat.fit(due, today));
    });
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

  void _save() {
    if (!_form.currentState!.validate()) return;
    final values = {
      ..._values,
      for (final field in widget.fields)
        if (field.relation == null)
          field.key: field.choices.isEmpty
              ? _controllers[field.key]!.text.trim()
              : _values[field.key] ?? field.choices.first,
    };
    final date = DateTime.tryParse(values['date'] ?? '');
    if ((TaskRepeat.parse(values['recurrence']), date) case (
      final repeat?,
      final date?,
    )) {
      values['recurrence'] = repeat.withDayOf(date).value;
    }
    Navigator.pop(context, values);
  }

  @override
  Widget build(BuildContext context) => EditSheet(
    title: widget.title,
    onSave: _save,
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
                  : field.key == 'recurrence'
                  ? _repeatField(field)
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
                          ? () =>
                                _pickDate(_controllers[field.key]!, field.after)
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
  );
}
