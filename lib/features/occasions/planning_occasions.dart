part of 'planning_page.dart';

/// Occasions: loading, choosing and opening occasions and their rows.
extension _OccasionPlanning on _PlanningPageState {
  Future<List<_OccasionEntry>> _loadOccasions() async {
    try {
      await moveOccasionsOn(widget.database);
    } catch (error, stack) {
      logError(error, stack);
    }
    final [occasions, people, gifts, tasks] = await Future.wait([
      widget.database.loadRecords(RecordKind.occasions),
      widget.database.loadPeopleToBuyFor(),
      widget.database.loadRecords(RecordKind.gifts),
      widget.database.loadRecords(RecordKind.tasks),
    ]);
    final giftsByOccasion = <int, List<HouseholdRecord>>{};
    final giftsByPerson = <int, List<HouseholdRecord>>{};
    for (final gift in gifts) {
      if (int.tryParse(gift.fields['occasionId'] ?? '') case final int id) {
        (giftsByOccasion[id] ??= []).add(gift);
      }
      if (int.tryParse(gift.fields['personId'] ?? '') case final int id) {
        (giftsByPerson[id] ??= []).add(gift);
      }
    }

    OccasionProgress progressFor(
      List<OccasionTask> tasks,
      Iterable<HouseholdRecord> linkedGifts,
    ) {
      final currentGifts = linkedGifts.toList();
      return occasionProgress(
        tasks,
        gifts: currentGifts.length,
        bought: currentGifts.where((gift) => !isGiftOutstanding(gift)).length,
      );
    }

    final today = DateUtils.dateOnly(DateTime.now());
    final entries = [
      for (final record in occasions)
        (
          record: record,
          date: DateTime.tryParse(record.fields['date'] ?? ''),
          art: OccasionArt.forRecord(record.fields),
          progress: occasionPlanProgress(
            record,
            people: people,
            gifts: giftsByOccasion[record.id] ?? const [],
            tasks: tasks,
          ),
          personBirthday: false,
        ),
      for (final person in people)
        if (birthdayPlanDate(person, today) case final DateTime date)
          (
            record: person,
            date: date,
            art: OccasionArt.birthday,
            progress: progressFor(
              readBirthdayTasks(person, date.year),
              (giftsByPerson[person.id] ?? const []).where(
                (gift) => plannedBirthdayGiftYear(gift, person.id) == date.year,
              ),
            ),
            personBirthday: true,
          ),
    ];
    final earliest = DateTime(0);
    entries.sort((left, right) {
      final byDone = (left.record.fields['complete'] ?? '').compareTo(
        right.record.fields['complete'] ?? '',
      );
      if (byDone != 0) return byDone;
      return (left.date ?? earliest).compareTo(right.date ?? earliest);
    });
    return entries;
  }

  Future<void> _pickOccasion() async {
    final template = await showSheet<String>(
      context,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  'Add an occasion',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              Expanded(
                child: ListView(
                  key: const ValueKey('occasion-presets'),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.add_circle_outline),
                      title: const Text('Custom occasion'),
                      onTap: () => Navigator.pop(context, ''),
                    ),
                    for (final title in _templates)
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: OccasionArtwork(
                            art: OccasionArt.forTitle(title),
                            size: 44,
                          ),
                          title: Text(title),
                          subtitle: Text(
                            OccasionPreset.values
                                    .where((preset) => preset.title == title)
                                    .firstOrNull
                                    ?.description ??
                                'Choose a date',
                          ),
                          onTap: () => Navigator.pop(context, title),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && template != null) {
      await _edit(null, template.isEmpty ? null : template);
    }
  }

  Future<void> _openOccasion(_OccasionEntry entry) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => entry.personBirthday
            ? _birthdayPlan(entry.record.id)
            : _occasionPlan(entry.record.id),
      ),
    );
    if (mounted) {
      _update(() {
        _records = _loadList();
      });
    }
  }

  /// [any] is whether there are occasions to narrow down.
  Widget _occasionMenuButton({required bool any}) => ListMenuButton(
    label: 'Occasion options',
    narrowed: _occasionFilter != _OccasionFilter.all,
    onPressed: _saving
        ? null
        : () => showListMenu(
            context,
            title: 'Occasion options',
            actions: [
              if (any)
                (
                  art: 'menu-show',
                  label: 'Show',
                  detail: _occasionFilter.label,
                  run: () => pickWhatShows(
                    context,
                    selected: _occasionFilter,
                    options: {
                      for (final filter in _OccasionFilter.values)
                        filter: filter.label,
                    },
                    onPicked: (filter) =>
                        _update(() => _occasionFilter = filter),
                  ),
                ),
              (
                art: 'menu-settings',
                label: 'Occasion settings',
                detail: 'When you’re reminded',
                run: _openOccasionSettings,
              ),
            ],
          ),
  );

  List<Widget> _occasionRows(
    BuildContext context,
    List<_OccasionEntry> entries,
  ) {
    final visible = entries.where(
      (entry) => _occasionFilter.includes(entry.art),
    );
    return [
      if (visible.isEmpty)
        Padding(
          padding: const EdgeInsets.all(18),
          child: Text(_occasionFilter.emptyMessage),
        ),
      for (final entry in visible)
        Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: _occasionRow(context, entry),
        ),
    ];
  }

  Widget _occasionPlan(int id) => OccasionPlanPage(
    database: widget.database,
    occasionId: id,
    onRecordsChanged: widget.onRecordsChanged,
    onEdit: _edit,
    onDelete: _delete,
    onAddGift: (occasion, _) => _addGiftToOccasion(occasion),
    onAddGiftFor: (occasion, person) =>
        _addGiftToOccasion(occasion, recipient: person),
    onEditGift: _editGift,
    onAddPastGift: _addPastGift,
  );

  Widget _occasionRow(BuildContext context, _OccasionEntry entry) =>
      ValueListenableBuilder(
        valueListenable: festiveCards,
        builder: (context, _, _) => _occasionTile(context, entry),
      );

  Widget _occasionTile(BuildContext context, _OccasionEntry entry) {
    final record = entry.record;
    final progress = entry.progress;
    final left = progress.left;
    final total = progress.total;
    final art = entry.art;
    final gentle =
        !entry.personBirthday &&
        isMilestone(record.fields) &&
        milestoneGentle(record.fields);
    final look = FestiveLook.of(art.iconKey);
    final colour = festiveCards.value && !gentle && look.icon != null
        ? look.ink
        : pine;
    final showSummary = record.fields['complete'] != 'yes' && total > 0;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: OccasionArtwork(art: art, size: 44, plain: gentle),
      title: Text(
        entry.personBirthday
            ? "${record.fields['title']}'s birthday"
            : isMilestone(record.fields) && entry.date != null
            ? milestoneHeadline(record.fields, entry.date!)
            : record.fields['title']!,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.personBirthday
                ? MaterialLocalizations.of(
                    context,
                  ).formatMediumDate(entry.date!)
                : isMilestone(record.fields) && entry.date != null
                ? '${MaterialLocalizations.of(context).formatMediumDate(entry.date!)} · Milestone'
                : _subtitle(context, record.fields),
          ),
          if (showSummary) ...[
            const SizedBox(height: 6),
            Text(
              left == 0 ? 'All caught up' : occasionRemainingLabel(left),
              style: TextStyle(color: colour, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 5),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: progress.completedFraction,
                minHeight: 4,
                borderRadius: BorderRadius.circular(4),
                color: colour,
              ),
            ),
          ],
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openOccasion(entry),
    );
  }

  Future<void> _openOccasionSettings() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => OccasionSettingsPage(
        reminderPreferences: widget.reminderPreferences ?? widget.database,
        onChanged: widget.onRecordsChanged,
      ),
    ),
  );
}
