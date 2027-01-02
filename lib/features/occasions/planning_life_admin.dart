part of 'planning_page.dart';

/// Life Admin: renewal rows, the renewal details page, steps and history.
extension _LifeAdminPlanning on _PlanningPageState {
  /// Records a renewal, or ticks off a one-off reminder.
  Future<void> _complete(HouseholdRecord record) async {
    final fields = record.fields;
    final due = DateTime.parse(fields['date']!);
    final recurrence = fields['recurrence']!;
    final repeats = recurrence != 'One-off';
    final today = DateUtils.dateOnly(DateTime.now());
    final custom = TaskRepeat.parse(recurrence);
    final fromDone = custom?.fromDone ?? false;
    final nextAfter = due.isBefore(today) || fromDone ? today : due;
    var next = '';
    if (custom != null) {
      var nextDue = fromDone
          ? custom.nextAfterDone(due, today)
          : custom.next(due);
      while (!nextDue.isAfter(today)) {
        nextDue = custom.next(nextDue);
      }
      next = dateValue(nextDue);
    } else if (repeats && recurrence != 'Custom') {
      var nextDue = advanceDate(due, recurrence);
      for (var periods = 2; !nextDue.isAfter(today); periods++) {
        nextDue = advanceDate(due, recurrence, periods: periods);
      }
      next = dateValue(nextDue);
    }
    final values = await _showEditor(
      context,
      widget.database,
      repeats ? 'Record renewal' : 'Complete reminder',
      [
        if (repeats)
          field(
            'date',
            'Next due date',
            date: true,
            required: true,
            after: nextAfter,
          ),
        for (final (key, label) in _renewalTerms) field(key, label),
      ],
      {...fields, 'date': next},
    );
    if (values == null || !mounted) return;
    final history = _history(fields);
    final previous = _renewalSnapshot(fields);
    final current = _renewalSnapshot(values);
    final last = history.firstOrNull;
    final priorPolicyRecorded =
        last != null &&
        (last['nextDue'] ?? last['due']) == fields['date'] &&
        _renewalTerms.every(
          (term) => (last[term.$1] ?? '') == (previous[term.$1] ?? ''),
        );
    if (!priorPolicyRecorded &&
        previous.isNotEmpty &&
        _renewalTerms.any((term) => previous[term.$1] != current[term.$1])) {
      history.insert(0, {
        'date': 'Previous policy',
        'due': fields['date'],
        ...previous,
      });
    }
    history.insert(0, {
      'date': dateValue(today),
      'due': fields['date'],
      if (repeats) 'nextDue': values['date'],
      ...current,
    });
    await _change(
      () => widget.database.saveRecord(
        widget.kind,
        {
          ...values,
          'date': repeats ? values['date']! : fields['date']!,
          'complete': repeats ? '' : 'yes',
          'history': jsonEncode(history),
          if (repeats)
            'tasks': writeOccasionTasks(
              (_steps[record.id] ?? readOccasionTasks(fields['tasks'])).map(
                (task) => task.copyWith(done: false),
              ),
            ),
        },
        id: record.id,
        expected: record.fields,
      ),
    );
  }

  List<Map<String, dynamic>> _history(Map<String, String> fields) => [
    for (final entry in jsonDecode(fields['history'] ?? '[]') as List)
      Map<String, dynamic>.from(entry as Map),
  ];

  Widget _policyTerms(String? provider, String? cost, {required bool current}) {
    final terms = [
      if (provider != null && provider.isNotEmpty)
        (current ? 'Current provider' : 'Provider', provider, ink),
      if (cost != null && cost.isNotEmpty) ('Amount paid', cost, pine),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < terms.length; index++) ...[
          if (index > 0) const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(terms[index].$1, style: TextStyle(color: accent)),
                const SizedBox(height: 3),
                Text(
                  terms[index].$2,
                  style: TextStyle(
                    color: terms[index].$3,
                    fontWeight: FontWeight.w800,
                    fontSize: current ? 20 : 16,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _renewalHistory(
    BuildContext context,
    List<Map<String, dynamic>> entries,
  ) {
    final dates = MaterialLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        Text('Renewal history', style: pageHeading.copyWith(fontSize: 22)),
        const SizedBox(height: 8),
        for (final entry in entries)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.history_rounded, size: 18, color: accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          switch (DateTime.tryParse(
                            entry['date']?.toString() ?? '',
                          )) {
                            final DateTime date =>
                              'Recorded ${dates.formatShortDate(date)}',
                            null =>
                              entry['date']?.toString() ?? 'Earlier renewal',
                          },
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if ((entry['provider']?.toString() ?? '').isNotEmpty ||
                      (entry['cost']?.toString() ?? '').isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _policyTerms(
                      entry['provider']?.toString(),
                      entry['cost']?.toString(),
                      current: false,
                    ),
                    const SizedBox(height: 5),
                  ],
                  if (DateTime.tryParse(entry['due']?.toString() ?? '')
                      case final DateTime due)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        '${entry.containsKey('nextDue') ? 'Was due' : 'Due'} ${dates.formatShortDate(due)}',
                      ),
                    ),
                  if (DateTime.tryParse(entry['nextDue']?.toString() ?? '')
                      case final DateTime nextDue)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text('Next due ${dates.formatShortDate(nextDue)}'),
                    ),
                  if (entry['reference'] case final String reference
                      when reference.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text('Reference: $reference'),
                    ),
                  if (entry['notes'] case final String notes
                      when notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(notes),
                    ),
                  if (entry['link'] case final String link when link.isNotEmpty)
                    _recordDetail(field('link', 'Link'), link),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _openRenewal(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlanningPage(
          database: widget.database,
          kind: widget.kind,
          title: widget.title,
          icon: widget.icon,
          tint: widget.tint,
          openRenewalId: id,
          onRecordsChanged: widget.onRecordsChanged,
          reminderPreferences: widget.reminderPreferences,
        ),
      ),
    );
    if (mounted) {
      _update(() {
        _records = _loadList();
      });
    }
  }

  /// Everything to do with the whole list, from its ⋯ button. [visible] is
  /// what's showing, to send or print.
  Future<void> _openLifeAdminOptions(
    Iterable<HouseholdRecord> visible, {
    required bool any,
    required int upcoming,
    required int overdue,
  }) async {
    final filters = {
      _RenewalFilter.all: 'All',
      _RenewalFilter.upcoming: 'Due soon ($upcoming)',
      _RenewalFilter.overdue: 'Overdue ($overdue)',
    };
    await showListOptions(
      context,
      database: widget.database,
      list: AppList.lifeAdmin,
      sort: _renewalSort,
      copy: ListCopy(
        title: 'Life Admin',
        detailsLabel: _showCosts
            ? 'Dates, providers and costs'
            : 'Dates and providers',
        sections: [
          (
            heading: '',
            items: [
              for (final record in visible)
                CopyItem(
                  record.fields['title']!,
                  date: switch (DateTime.tryParse(
                    record.fields['date'] ?? '',
                  )) {
                    final date? => datedFrom(date, DateTime.now()),
                    null => '',
                  },
                  // A reference stays out, since it can open an account.
                  about: [
                    record.fields['provider'] ?? '',
                    if (_showCosts) record.fields['cost'] ?? '',
                  ].where((part) => part.isNotEmpty).join(', '),
                  done: record.fields['complete'] == 'yes',
                ),
            ],
          ),
        ],
      ),
      show: !any
          ? null
          : (
              detail: filters[_renewalFilter]!,
              pick: () => pickWhatShows(
                context,
                selected: _renewalFilter,
                options: filters,
                onPicked: (filter) => _update(() => _renewalFilter = filter),
              ),
            ),
      settings: (
        detail: 'Types, reminders, costs',
        open: _openLifeAdminSettings,
      ),
    );
    if (mounted) {
      _update(() {
        _records = _loadList();
      });
    }
  }

  Widget _lifeAdminSummary(
    List<HouseholdRecord> all,
    List<HouseholdRecord> upcoming,
    List<HouseholdRecord> overdue,
  ) {
    final year = DateTime.now().year;
    var total = 0.0;
    for (final record in all) {
      final date = DateTime.tryParse(record.fields['date'] ?? '');
      final cost = parseCost(record.fields['cost']);
      if (cost == null || date == null || date.year != year) continue;
      total += cost;
    }
    Widget card(String label, String value, {Color? colour}) => Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: porcelain,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: rule),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SettingsLabel(label),
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: colour ?? ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        if (_showCosts) ...[
          card(
            'This year',
            '£${total.toStringAsFixed(total % 1 == 0 ? 0 : 2)}',
          ),
          const SizedBox(width: 10),
        ],
        card('Due soon', '${upcoming.length}'),
        if (overdue.isNotEmpty) ...[
          const SizedBox(width: 10),
          card('Overdue', '${overdue.length}', colour: coral),
        ],
      ],
    );
  }

  Widget _renewalRow(BuildContext context, HouseholdRecord record) {
    final values = record.fields;
    final date = DateTime.tryParse(values['date'] ?? '');
    final completed = values['complete'] == 'yes';
    final overdue =
        !completed &&
        date != null &&
        date.isBefore(DateUtils.dateOnly(DateTime.now()));
    final due = date == null
        ? null
        : MaterialLocalizations.of(context).formatMediumDate(date);
    final provider = values['provider'];
    final cost = _showCosts ? values['cost'] : null;
    final steps = _steps[record.id] ?? const <OccasionTask>[];
    final plan = completed ? null : lifeAdminStepPlan(steps, values);
    final nextStep = plan?.now;
    final doneSteps = steps.where((step) => step.done).length;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      leading: completed || overdue
          ? CircleAvatar(
              backgroundColor: overdue
                  ? washFor(const Color(0xffffe3e6))
                  : washFor(const Color(0xffefe2f5)),
              foregroundColor: overdue ? coral : accent,
              child: Icon(
                completed ? Icons.check_rounded : Icons.event_repeat_rounded,
              ),
            )
          : LifeAdminArtwork(title: values['title']!),
      title: Text(
        values['title']!,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (completed ||
              overdue ||
              due != null ||
              (provider != null && provider.isNotEmpty))
            Text(
              [
                if (completed) 'Completed' else if (overdue) 'Overdue',
                ?due,
                if (provider != null && provider.isNotEmpty) provider,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: overdue
                  ? TextStyle(color: coral, fontWeight: FontWeight.w600)
                  : null,
            ),
          if (nextStep != null) ...[
            Text(
              'Next: $nextStep',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: accent, fontWeight: FontWeight.w600),
            ),
            Text('$doneSteps of ${steps.length} steps done'),
          ] else if (plan?.upcoming != null)
            Text(
              'Nothing to do for now',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: pine, fontWeight: FontWeight.w600),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cost != null && cost.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 82),
              child: Text(
                cost,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(color: pine, fontWeight: FontWeight.w800),
              ),
            ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
      onTap: () => _openRenewal(record.id),
    );
  }

  Widget _renewalDetail(BuildContext context, HouseholdRecord record) {
    final values = record.fields;
    final date = DateTime.tryParse(values['date'] ?? '');
    final recurrence = switch (values['recurrence']) {
      'Yearly' => 'Renews annually',
      'Monthly' => 'Renews monthly',
      'Quarterly' => 'Renews quarterly',
      'Every six months' => 'Renews every six months',
      'Custom' => 'You pick each date',
      final other => TaskRepeat.parse(other)?.label ?? 'One-off reminder',
    };
    final complete = values['complete'] == 'yes';
    final fields = [
      (
        'Renewal date',
        date == null
            ? null
            : MaterialLocalizations.of(context).formatFullDate(date),
      ),
      ('Reminder', values['lead']),
      for (final field in _fields.where(
        (field) => const {
          'reference',
          'person',
          'visibility',
          'notes',
        }.contains(field.key),
      ))
        (field.label, values[field.key]),
    ];
    final history = _history(values);
    final steps = _steps[record.id] ?? const <OccasionTask>[];
    final plan = complete ? null : lifeAdminStepPlan(steps, values);
    final next = plan?.now;
    final dates = MaterialLocalizations.of(context);
    final daysLeft = date
        ?.difference(DateUtils.dateOnly(DateTime.now()))
        .inDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionBanner(
          title: values['title']!,
          subtitle: complete ? '$recurrence · Completed' : recurrence,
        ),
        if (next != null) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('renewal-do-now'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: washFor(const Color(0xfffde6d8)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text.rich(
              TextSpan(
                style: TextStyle(
                  color: inkFor(const Color(0xff7c2d12)),
                  height: 1.4,
                ),
                children: [
                  const TextSpan(
                    text: 'What to do now: ',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(
                    text: daysLeft == null
                        ? next
                        : daysLeft < 0
                        ? '$next. This is overdue.'
                        : '$next. ${daysLeft == 0 ? 'It renews today' : '$daysLeft ${daysLeft == 1 ? 'day' : 'days'} to go'}.',
                  ),
                ],
              ),
            ),
          ),
        ] else if (plan?.upcoming case final upcoming?) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('renewal-nothing-yet'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AreaColour.lists.background,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: AreaColour.lists.foreground,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(color: ink, height: 1.4),
                      children: [
                        TextSpan(
                          text: 'Nothing to do for now. ',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AreaColour.lists.foreground,
                          ),
                        ),
                        TextSpan(
                          text:
                              '$upcoming from ${dates.formatMediumDate(plan!.startsOn!)}.',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SettingsLabel('Before it renews'),
        SettingsGroup(
          children: [
            for (final (index, step) in steps.indexed)
              ListTile(
                contentPadding: const EdgeInsets.only(left: 6, right: 16),
                horizontalTitleGap: 8,
                leading: Checkbox(
                  semanticLabel: step.title,
                  value: step.done,
                  onChanged: _saving
                      ? null
                      : (_) => _tickStep(record, steps, index),
                ),
                title: Text(
                  step.title,
                  style: step.done
                      ? TextStyle(
                          color: muted,
                          decoration: TextDecoration.lineThrough,
                        )
                      : null,
                ),
                subtitle: _stepDetails(record, steps, index),
                onTap: _saving ? null : () => _openStep(record, steps, index),
              ),
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: const Text('Add a step'),
              onTap: _saving ? null : () => _addStep(record, steps),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            'These steps come back every time it renews. Change the usual steps in Life Admin settings.',
            style: TextStyle(fontSize: 13, color: muted),
          ),
        ),
        if (_roster.canAssign && !_sharedItem(record))
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
              'To share the steps out, tap the pencil and set Visibility to '
              'Household.',
              style: TextStyle(fontSize: 13, color: muted),
            ),
          ),
        const SizedBox(height: 14),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if ((values['provider'] ?? '').isNotEmpty ||
                  (values['cost'] ?? '').isNotEmpty)
                ColoredBox(
                  color: washFor(const Color(0xfff6edf8)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _policyTerms(
                      values['provider'],
                      values['cost'],
                      current: true,
                    ),
                  ),
                ),
              for (final (label, value) in fields)
                if (value != null && value.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(label, style: TextStyle(color: accent)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            value,
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
              if (values['link'] case final String link when link.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: _recordDetail(field('link', 'Link'), link),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (!complete)
          FilledButton.icon(
            onPressed: _saving ? null : () => _complete(record),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(Icons.check_rounded),
            label: Text(
              values['recurrence'] == 'One-off'
                  ? 'Mark complete'
                  : 'Mark as renewed',
            ),
          ),
        if (history.isNotEmpty) _renewalHistory(context, history),
      ],
    );
  }

  Future<void> _saveSteps(HouseholdRecord record, List<OccasionTask> steps) =>
      _change(
        () => widget.database.saveRecord(
          RecordKind.renewals,
          {...record.fields, 'tasks': writeOccasionTasks(steps)},
          id: record.id,
          expected: record.fields,
        ),
      );

  /// The pencil and ⋯ for the Life Admin item that's open.
  Widget _renewalButtons(int id) => FutureBuilder(
    future: _records,
    builder: (context, snapshot) {
      final record = snapshot.data?.records
          .where((record) => record.id == id)
          .firstOrNull;
      return record == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(right: 14),
              child: ItemButtons(
                title: record.fields['title']!,
                enabled: !_saving,
                menu: ItemMenu(
                  edit: () => _edit(record),
                  delete: () => _delete(record),
                ),
              ),
            );
    },
  );

  Future<void> _tickStep(
    HouseholdRecord record,
    List<OccasionTask> steps,
    int index,
  ) => _saveSteps(
    record,
    [...steps]..[index] = steps[index].copyWith(done: !steps[index].done),
  );

  /// Opens a step, with when to start it, who's doing it, and everything that
  /// can be done to it.
  Future<void> _openStep(
    HouseholdRecord record,
    List<OccasionTask> steps,
    int index,
  ) {
    final step = steps[index];
    return openPlanTask(
      context,
      step,
      plan: record.fields['title']!,
      facts: [
        (
          label: 'When to start',
          value: step.done
              ? ''
              : stepLeadLabel(stepLeadDays(record.fields, step.title)),
          run: () => _chooseLead(record, step.title),
        ),
        assigneeFact(
          _sharedItem(record) ? _roster : HouseholdRoster.none,
          assigned: step.assignedTo,
          done: step.done,
          run: () => _assignStep(record, steps, index),
        ),
      ],
      onTick: () => _tickStep(record, steps, index),
      onEdit: () => _renameStep(record, steps, index),
      onDelete: () => _saveSteps(record, [...steps]..removeAt(index)),
    );
  }

  /// Gives a step a new name. It keeps when it starts and who's doing it.
  Future<void> _renameStep(
    HouseholdRecord record,
    List<OccasionTask> steps,
    int index,
  ) async {
    final step = steps[index];
    final title = await editLine(
      context,
      title: 'Edit step',
      label: 'Step',
      initial: step.title,
    );
    if (title == null || !mounted) return;
    // Your own new wording isn't news to you.
    if (_roster.isMe(step.assignedTo)) {
      await notePlanTaskTaken(widget.database, record.id, title);
    }
    final days = stepLeadDays(record.fields, step.title);
    final leads = readStepLeads(record.fields['stepLeads'])..remove(step.title);
    if (days !=
        defaultStepLeadDays(title, item: record.fields['title'] ?? '')) {
      leads[title] = days;
    }
    await _change(
      () => widget.database.saveRecord(
        RecordKind.renewals,
        {
          ...record.fields,
          'tasks': writeOccasionTasks(
            [...steps]..[index] = step.copyWith(title: title),
          ),
          'stepLeads': jsonEncode(leads),
        },
        id: record.id,
        expected: record.fields,
      ),
    );
  }

  bool _sharedItem(HouseholdRecord record) =>
      record.fields['visibility'] == 'Household';

  /// Under a step: when it starts, and who's doing it once the item is
  /// shared with the household.
  Widget? _stepDetails(
    HouseholdRecord record,
    List<OccasionTask> steps,
    int index,
  ) {
    final step = steps[index];
    final assignee =
        _sharedItem(record) &&
            (step.done ? step.assignedTo.isNotEmpty : _roster.canAssign)
        ? AssigneeChip(
            key: ValueKey('step-assignee-$index'),
            roster: _roster,
            assigned: step.assignedTo,
            task: step.title,
          )
        : null;
    if (step.done && assignee == null) return null;
    return Wrap(
      spacing: 14,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!step.done)
          Row(
            key: ValueKey('step-lead-$index'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.schedule_rounded, size: 15, color: accent),
              const SizedBox(width: 4),
              Text(
                stepLeadLabel(stepLeadDays(record.fields, step.title)),
                style: TextStyle(
                  color: accent,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ?assignee,
      ],
    );
  }

  Future<void> _assignStep(
    HouseholdRecord record,
    List<OccasionTask> steps,
    int index,
  ) async {
    final step = steps[index];
    final member = await pickAssignee(
      context,
      _roster,
      task: step.title,
      assigned: step.assignedTo,
    );
    if (member == null || member == step.assignedTo || !mounted) return;
    if (_roster.isMe(member)) {
      await notePlanTaskTaken(widget.database, record.id, step.title);
    }
    await _saveSteps(
      record,
      [...steps]..[index] = step.copyWith(assignedTo: member),
    );
  }

  /// Lets someone choose how long before the renewal a step needs doing.
  Future<void> _chooseLead(HouseholdRecord record, String step) async {
    final current = stepLeadDays(record.fields, step);
    final picked = await showSheet<int>(
      context,
      isScrollControlled: false,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                'When should “$step” start?',
                style: pageHeading.copyWith(fontSize: 20),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Until then the renewal says there’s nothing to do.',
                style: TextStyle(color: muted, fontSize: 13.5),
              ),
            ),
            RadioGroup<int>(
              groupValue: current,
              onChanged: (value) => Navigator.pop(context, value),
              child: Column(
                children: [
                  for (final days in {
                    ...stepLeadChoices,
                    current,
                  }.toList()..sort())
                    RadioListTile<int>(
                      value: days,
                      title: Text(stepLeadLabel(days)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || picked == current || !mounted) return;
    final leads = readStepLeads(record.fields['stepLeads'])..[step] = picked;
    await _change(
      () => widget.database.saveRecord(
        RecordKind.renewals,
        {...record.fields, 'stepLeads': jsonEncode(leads)},
        id: record.id,
        expected: record.fields,
      ),
    );
  }

  Future<void> _addStep(
    HouseholdRecord record,
    List<OccasionTask> steps,
  ) async {
    final title = await editLine(context, title: 'Add a step', label: 'Step');
    if (title == null || !mounted) return;
    await _saveSteps(record, [...steps, planTask(title)]);
  }

  Future<void> _openLifeAdminSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => LifeAdminSettingsPage(
          database: widget.database,
          reminderPreferences: widget.reminderPreferences ?? widget.database,
          onChanged: widget.onRecordsChanged,
        ),
      ),
    );
    if (mounted) {
      _update(() {
        _records = _loadList();
      });
    }
  }
}
