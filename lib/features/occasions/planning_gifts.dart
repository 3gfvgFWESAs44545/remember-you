part of 'planning_page.dart';

/// Edits a gift in a panel. [onPlan] is for one opened from its occasion or
/// birthday plan, where it stays.
Future<void> editGift(
  BuildContext context,
  AppDatabase database,
  HouseholdRecord gift, {
  bool onPlan = false,
}) async {
  final values = await _showEditor(
    context,
    database,
    'Edit gift idea',
    [
      for (final field in _fieldsFor(RecordKind.gifts))
        if (!onPlan || field.key != 'occasion') field,
    ],
    gift.fields,
    gift: true,
  );
  if (values == null) return;
  await database.transaction(() async {
    // A birthday gift that's now for someone or something else isn't on that
    // birthday's plan any more.
    if (!onPlan &&
        values.containsKey('birthdayGiftYear') &&
        (values['personId'] != gift.fields['personId'] ||
            values['occasion'] != gift.fields['occasion'] ||
            (values['occasionId'] ?? '').isNotEmpty)) {
      values.remove('birthdayGiftYear');
      values.remove('occasionDate');
      if (values['occasion'] == gift.fields['occasion'] &&
          (values['occasionId'] ?? '').isEmpty) {
        values.remove('occasion');
      }
    }
    await _linkGift(database, values, gift: gift);
    await database.saveRecord(
      RecordKind.gifts,
      values,
      id: gift.id,
      expected: gift.fields,
    );
  });
}

/// Fills in what a gift keeps about its occasion and who it's for, when
/// they've been chosen. [gift] is what it was before, unless it's new.
Future<void> _linkGift(
  AppDatabase database,
  Map<String, String> values, {
  HouseholdRecord? gift,
}) async {
  if (values['occasionId'] != gift?.fields['occasionId']) {
    values.remove('occasionOccurrence');
    values.remove('occasionDate');
    final id = int.tryParse(values['occasionId'] ?? '');
    if (id != null) {
      final occasion = (await database.loadRecords(
        RecordKind.occasions,
      )).where((record) => record.id == id).firstOrNull;
      if (occasion == null) throw const StaleRecordException();
      values.addAll(giftOccasionFields(occasion));
    }
  }
  if (int.tryParse(values['personId'] ?? '') case final int id
      when values['personId'] != gift?.fields['personId']) {
    final person = (await database.loadRecords(
      RecordKind.people,
    )).where((record) => record.id == id).firstOrNull;
    if (person == null) throw const StaleRecordException();
    values['person'] = person.fields['title']!;
    if (gift == null && values.containsKey('birthdayGiftYear')) {
      final birthday = birthdayPlanDate(person, DateTime.now());
      if (birthday == null || dateValue(birthday) != values['occasionDate']) {
        throw const StaleRecordException();
      }
    }
  }
}

/// Gifts and people: gift ideas, choosing a gift for an occasion or
/// birthday, and the person and gift cards.
extension _GiftPlanning on _PlanningPageState {
  Future<Map<String, String>?> _showGiftIdea({
    HouseholdRecord? recipient,
    String? occasionLabel,
  }) async {
    final List<HouseholdRecord> people;
    final List<HouseholdRecord> occasions;
    try {
      people = recipient == null
          ? await widget.database.loadPeopleToBuyFor()
          : const [];
      occasions = occasionLabel == null
          ? await widget.database.loadRecords(RecordKind.occasions)
          : const [];
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load gift choices. Try again.'),
          ),
        );
      }
      return null;
    }
    if (!mounted) return null;
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<Map<String, String>>(
        fullscreenDialog: true,
        builder: (_) => GiftIdeaFlow(
          people: people,
          occasions: occasions,
          household: widget.database.isHousehold,
          recipient: recipient,
          occasionLabel: occasionLabel,
        ),
      ),
    );
  }

  Future<void> _openGiftIdeas(HouseholdRecord person) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PlanningPage(
            database: widget.database,
            kind: RecordKind.gifts,
            title: 'Gift ideas',
            icon: Icons.card_giftcard_rounded,
            tint: washFor(const Color(0xffeae2f5)),
            giftRecipient: person,
          ),
        ),
      );

  Widget _giftMenuButton() => ListMenuButton(
    label: 'Gift options',
    narrowed: _giftFilter != _GiftFilter.all,
    onPressed: () => showListMenu(
      context,
      title: 'Gift options',
      actions: [
        (
          art: 'menu-show',
          label: 'Show',
          detail: _giftFilter.label,
          run: () => pickWhatShows(
            context,
            selected: _giftFilter,
            options: {
              for (final filter in _GiftFilter.values) filter: filter.label,
            },
            onPicked: (filter) => _update(() => _giftFilter = filter),
          ),
        ),
        (
          art: 'menu-sort',
          label: 'Sort by',
          detail: _shownGiftSort.label,
          run: _pickGiftSort,
        ),
      ],
    ),
  );

  /// One person's gifts can't be sorted by who they're for.
  _GiftSort get _shownGiftSort =>
      widget.giftRecipient != null && _giftSort == _GiftSort.person
      ? _GiftSort.newest
      : _giftSort;

  Future<void> _pickGiftSort() async {
    final picked = await pickFromList<_GiftSort>(
      context,
      title: 'Sort by',
      detail: widget.database.isHousehold
          ? 'Only changes it on your phone'
          : '',
      selected: _shownGiftSort,
      choices: [
        for (final sort in _GiftSort.values)
          if (sort != _GiftSort.person || widget.giftRecipient == null)
            (value: sort, label: sort.label, detail: sort.detail),
      ],
    );
    if (picked == null || !mounted) return;
    await _change(
      () => widget.database.writeSetting(_giftSortKey, picked.value.name),
    );
  }

  /// [gifts] as they're sorted, in groups with a heading each when that's by
  /// person or occasion. Whatever has neither goes last.
  List<({String? heading, List<HouseholdRecord> gifts})> _sortedGifts(
    Iterable<HouseholdRecord> gifts,
    Map<int, HouseholdRecord> people,
  ) {
    // Record numbers go up, so the last added has the highest.
    final newest = gifts.toList()..sort((a, b) => b.id.compareTo(a.id));
    String name(HouseholdRecord gift) => gift.fields['title']!.toLowerCase();
    final today = dateValue(DateTime.now());
    // Dates that have been, or that aren't known, go after what's coming up.
    String date(HouseholdRecord gift) {
      final date = gift.fields['occasionDate'] ?? '';
      return date.compareTo(today) < 0 ? '9999' : date;
    }

    switch (_shownGiftSort) {
      case _GiftSort.newest:
        return [(heading: null, gifts: newest)];
      case _GiftSort.name:
        return [
          (
            heading: null,
            gifts: newest..sort((a, b) => name(a).compareTo(name(b))),
          ),
        ];
      case _GiftSort.person || _GiftSort.occasion:
        final byPerson = _shownGiftSort == _GiftSort.person;
        final groups = <String, List<HouseholdRecord>>{};
        final headings = <String, String>{};
        for (final gift in newest) {
          final heading =
              ((byPerson
                          ? _giftRecipientName(gift, people)
                          : gift.fields['occasion']) ??
                      '')
                  .trim();
          final key = heading.toLowerCase();
          headings.putIfAbsent(key, () => heading);
          (groups[key] ??= []).add(gift);
        }
        String soonest(String key) => groups[key]!
            .map(date)
            .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
        final keys = groups.keys.toList()
          ..sort((a, b) {
            if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
            final first = byPerson ? 0 : soonest(a).compareTo(soonest(b));
            return first == 0 ? a.compareTo(b) : first;
          });
        return [
          for (final key in keys)
            (
              heading: key.isNotEmpty
                  ? headings[key]
                  : byPerson
                  ? 'No one chosen yet'
                  : 'No occasion yet',
              gifts: groups[key]!,
            ),
        ];
    }
  }

  /// Ideas still to get, with what's been bought folded away underneath, the
  /// way Shopping keeps what's been collected. Searching for something or
  /// choosing to see only what's bought opens it out.
  List<Widget> _giftRows(
    Iterable<HouseholdRecord> gifts,
    Map<int, HouseholdRecord> people,
  ) {
    final ideas = gifts.where(isGiftOutstanding).toList();
    final bought = [
      for (final group in _sortedGifts(
        gifts.where((gift) => !isGiftOutstanding(gift)),
        people,
      ))
        ...group.gifts,
    ];
    Widget card(HouseholdRecord gift) => Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: _giftTile(gift, _giftRecipientName(gift, people)),
    );
    final searching = _giftSearch.text.trim().isNotEmpty;
    return [
      for (final group in _sortedGifts(ideas, people)) ...[
        if (group.heading case final heading?) SettingsLabel(heading),
        for (final gift in group.gifts) card(gift),
      ],
      if (bought.isNotEmpty)
        if (searching || _giftFilter == _GiftFilter.bought) ...[
          if (searching) SettingsLabel('Bought (${bought.length})'),
          for (final gift in bought) card(gift),
        ] else ...[
          if (ideas.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
              child: Text(
                'Everything’s bought. New ideas will show here.',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted),
              ),
            ),
          _boughtCard(bought, people),
        ],
    ];
  }

  Widget _boughtCard(
    List<HouseholdRecord> bought,
    Map<int, HouseholdRecord> people,
  ) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      key: const ValueKey('bought-gifts'),
      initiallyExpanded: _boughtExpanded,
      onExpansionChanged: (expanded) => _boughtExpanded = expanded,
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      leading: const PaintedTile('present-green', size: 44),
      title: Text(
        'Bought (${bought.length})',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text('Your previous ideas', style: TextStyle(color: muted)),
      children: [
        for (final gift in bought) ...[
          const Divider(height: 1, indent: 18, endIndent: 18),
          _giftTile(gift, _giftRecipientName(gift, people)),
        ],
      ],
    ),
  );

  Widget _birthdayPlan(int id) => OccasionPlanPage.birthday(
    database: widget.database,
    personId: id,
    onRecordsChanged: widget.onRecordsChanged,
    onOpenPerson: (person) => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PersonPage(
          database: widget.database,
          personId: person.id,
          reminderPreferences: widget.reminderPreferences,
          onRecordsChanged: widget.onRecordsChanged,
        ),
      ),
    ),
    onEdit: (person) => setUpPerson(context, widget.database, person: person),
    onAddGift: (person, date) => _addGiftToBirthday(person, date!),
    onEditGift: _editGift,
    onAddPastGift: (person, year) => _addPastGift(person, year, birthday: true),
  );

  /// Edits a gift from an occasion or birthday plan, keeping it on there.
  Future<void> _editGift(HouseholdRecord gift) =>
      editGift(context, widget.database, gift, onPlan: true);

  /// Gift ideas not yet planned for any occasion or birthday, for [person]
  /// or for everyone.
  Future<List<HouseholdRecord>> _looseIdeas({HouseholdRecord? person}) async =>
      (await widget.database.loadRecords(RecordKind.gifts))
          .where(
            (gift) =>
                isGiftOutstanding(gift) &&
                (gift.fields['occasionId'] ?? '').isEmpty &&
                (gift.fields['birthdayGiftYear'] ?? '').isEmpty &&
                (person == null || gift.fields['personId'] == '${person.id}'),
          )
          .toList();

  /// Offers saved ideas before a new one. Returns the idea picked, or null
  /// with [newIdea] true for a new one. Both null means the sheet closed.
  Future<({HouseholdRecord? idea, bool newIdea})> _pickIdea(
    List<HouseholdRecord> ideas, {
    String? name,
  }) async {
    if (ideas.isEmpty) return (idea: null, newIdea: true);
    final picked = await showSheet<Object>(
      context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                name == null ? 'Use a saved idea?' : 'Ideas for $name',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Pick one you’ve already saved, or add a new idea.',
                style: TextStyle(color: muted),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final MapEntry(key: person, value: group)
                          in giftsByPerson(ideas).entries) ...[
                        if (name == null) SettingsLabel(person),
                        SettingsGroup(
                          children: [
                            for (final idea in group)
                              ListTile(
                                leading: PaintedTile(giftArt(idea), size: 40),
                                title: Text(idea.fields['title'] ?? ''),
                                subtitle: (idea.fields['cost'] ?? '').isEmpty
                                    ? null
                                    : Text(idea.fields['cost']!),
                                onTap: () => Navigator.pop(sheetContext, idea),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => Navigator.pop(sheetContext, 'new'),
                icon: const Icon(Icons.add_rounded),
                label: const Text('A new gift idea'),
              ),
            ],
          ),
        ),
      ),
    );
    return switch (picked) {
      final HouseholdRecord idea => (idea: idea, newIdea: false),
      'new' => (idea: null, newIdea: true),
      _ => (idea: null, newIdea: false),
    };
  }

  Future<void> _addGiftToBirthday(HouseholdRecord person, DateTime date) async {
    final choice = await _pickIdea(
      await _looseIdeas(person: person),
      name: person.fields['title'],
    );
    if (!mounted) return;
    if (choice.idea case final idea?) {
      await widget.database.saveRecord(
        RecordKind.gifts,
        {
          ...idea.fields,
          'occasion': 'Birthday',
          'occasionDate': dateValue(date),
          'birthdayGiftYear': '${date.year}',
        },
        id: idea.id,
        expected: idea.fields,
      );
      return;
    }
    if (!choice.newIdea) return;
    final gift = await _showGiftIdea(
      recipient: person,
      occasionLabel: 'Birthday',
    );
    if (gift == null || !mounted) return;
    await widget.database.transaction(() async {
      final current = (await widget.database.loadRecords(
        RecordKind.people,
      )).where((record) => record.id == person.id).firstOrNull;
      if (current == null ||
          birthdayPlanDate(current, DateTime.now()) != date) {
        throw const StaleRecordException();
      }
      await widget.database.saveRecord(RecordKind.gifts, {
        ...gift,
        'person': current.fields['title']!,
        'personId': '${current.id}',
        'occasion': 'Birthday',
        'occasionDate': dateValue(date),
        'birthdayGiftYear': '${date.year}',
      });
    });
  }

  /// Adds a gift to [occasion], for [recipient] when it's given, such as
  /// someone on the occasion's list who has nothing yet.
  Future<void> _addGiftToOccasion(
    HouseholdRecord occasion, {
    HouseholdRecord? recipient,
  }) async {
    final choice = await _pickIdea(
      await _looseIdeas(person: recipient),
      name: recipient?.fields['title'],
    );
    if (!mounted) return;
    if (choice.idea case final idea?) {
      await widget.database.saveRecord(
        RecordKind.gifts,
        {...idea.fields, ...giftOccasionFields(occasion)},
        id: idea.id,
        expected: idea.fields,
      );
      return;
    }
    if (!choice.newIdea) return;
    final gift = await _showGiftIdea(
      recipient: recipient,
      occasionLabel: occasion.fields['title']!,
    );
    if (gift == null || !mounted) return;
    await widget.database.transaction(() async {
      final current = (await widget.database.loadRecords(
        RecordKind.occasions,
      )).where((record) => record.id == occasion.id).firstOrNull;
      if (current == null ||
          occasionOccurrence(current.fields) !=
              occasionOccurrence(occasion.fields)) {
        throw const StaleRecordException();
      }
      if (int.tryParse(gift['personId'] ?? '') case final int personId) {
        final people = await widget.database.loadRecords(RecordKind.people);
        final person = people.where((item) => item.id == personId).firstOrNull;
        if (person == null) throw const StaleRecordException();
        gift['person'] = person.fields['title']!;
      }
      await widget.database.saveRecord(RecordKind.gifts, {
        ...gift,
        ...giftOccasionFields(current),
      });
    });
  }

  /// Adds a gift you'd already bought to a year that's gone, from History.
  /// [record] is the occasion, or the person whose birthday it was.
  Future<void> _addPastGift(
    HouseholdRecord record,
    PlanHistoryEntry year, {
    bool birthday = false,
  }) async {
    final title = record.fields['title']!;
    final gift = await _showGiftIdea(
      recipient: birthday ? record : null,
      occasionLabel: birthday ? 'Birthday' : title,
    );
    if (gift == null || !mounted) return;
    await widget.database.saveRecord(RecordKind.gifts, {
      ...gift,
      'status': 'Bought',
      if (birthday) ...{
        'person': title,
        'personId': '${record.id}',
        'occasion': 'Birthday',
        'birthdayGiftYear': '${year.order}',
      } else ...{
        ...giftOccasionFields(record),
        'occasionOccurrence': '${year.order}',
        'occasionDate': year.date,
      },
    });
  }

  Future<void> _openGift(HouseholdRecord gift, String? recipient) => openGift(
    context,
    gift,
    recipient: recipient,
    onTick: () => _change(() => tickGift(widget.database, gift)),
    onEdit: () => _edit(gift),
    onDelete: () => _deleteRecord(gift),
  );

  Widget _giftTile(HouseholdRecord record, String? recipientName) {
    final values = record.fields;
    final subtitle = [
      if (widget.giftRecipient == null) recipientName,
      values['occasion'],
      values['cost'],
    ].nonNulls.where((value) => value.isNotEmpty).join(' · ');
    return ListTile(
      key: ValueKey('gift-${record.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      leading: PaintedTile(giftArt(record), size: 44),
      title: Text(
        values['title']!,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        [
          if (subtitle.isNotEmpty) subtitle,
          values['visibility'] == 'Household'
              ? 'Household'
              : 'Private surprise',
        ].join('\n'),
      ),
      trailing: GiftStatusLabel(record),
      onTap: _saving ? null : () => _openGift(record, recipientName),
    );
  }

  Widget _personCard(BuildContext context, HouseholdRecord record) {
    final values = record.fields;
    final title = values['title']!;
    final subtitle = widget.kind == RecordKind.people
        ? _birthdayLine(values)
        : _subtitle(context, values);
    // Tapping someone opens their birthday page, full screen like an
    // occasion. Its person button has their details, gift ideas and Edit.
    if (widget.kind == RecordKind.people &&
        widget.openPersonId == null &&
        birthdayPlanDate(record, DateTime.now()) != null) {
      return ListTile(
        key: ValueKey('birthday-${record.id}'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: washFor(const Color(0xffffdfe7)),
          foregroundColor: coral,
          child: Text(
            title.trim().characters.firstOrNull?.toUpperCase() ?? '•',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: subtitle.isEmpty ? null : Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _saving
            ? null
            : () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => _birthdayPlan(record.id)),
                );
                if (mounted) {
                  _update(() {
                    _records = _loadList();
                  });
                }
              },
      );
    }
    return ExpansionTile(
      key: PageStorageKey(record.id),
      initiallyExpanded: widget.openPersonId == record.id,
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      leading: CircleAvatar(
        backgroundColor: washFor(const Color(0xffffdfe7)),
        foregroundColor: coral,
        child: Text(
          title.trim().characters.firstOrNull?.toUpperCase() ?? '•',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final field in _fields.skip(1))
          if (field.key != 'visibility' && (values[field.key] ?? '').isNotEmpty)
            _recordDetail(field, values[field.key]!),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (widget.openPersonId == null &&
                birthdayPlanDate(record, DateTime.now()) != null)
              FilledButton.tonalIcon(
                onPressed: _saving
                    ? null
                    : () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => _birthdayPlan(record.id),
                          ),
                        );
                        if (mounted) {
                          _update(() {
                            _records = _loadList();
                          });
                        }
                      },
                icon: const Icon(Icons.cake_outlined, size: 18),
                label: const Text('Birthday plan'),
              ),
            FilledButton.tonalIcon(
              onPressed: _saving ? null : () => _openGiftIdeas(record),
              icon: const Icon(Icons.card_giftcard_rounded, size: 18),
              label: const Text('Gift ideas'),
            ),
            OutlinedButton(
              onPressed: _saving ? null : () => _edit(record),
              child: const Text('Edit'),
            ),
            TextButton(
              onPressed: _saving ? null : () => _delete(record),
              child: const Text('Delete'),
            ),
          ],
        ),
      ],
    );
  }

  DateTime? _nextBirthday(HouseholdRecord person, DateTime now) {
    final birthday = DateTime.tryParse(person.fields['date'] ?? '');
    return birthday == null ? null : nextBirthday(birthday, now);
  }

  String? _monthLabel(HouseholdRecord record, HouseholdRecord? previous) {
    final now = DateTime.now();
    final next = _nextBirthday(record, now);
    final before = previous == null ? null : _nextBirthday(previous, now);
    if (next == null) {
      return previous == null || before != null ? 'No birthday saved' : null;
    }
    if (before != null &&
        before.year == next.year &&
        before.month == next.month) {
      return null;
    }
    final month = MaterialLocalizations.of(context).formatMonthYear(next);
    return next.year == now.year ? month.split(' ').first : month;
  }

  String _birthdayLine(Map<String, String> values) {
    final birthday = DateTime.tryParse(values['date'] ?? '');
    if (birthday == null) return values['relationship'] ?? '';
    final now = DateUtils.dateOnly(DateTime.now());
    final next = nextBirthday(birthday, now);
    final days = next.difference(now).inDays;
    final when = switch (days) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => MaterialLocalizations.of(context).formatShortMonthDay(next),
    };
    final age = next.year - birthday.year;
    return [
      when,
      if (_showAges && birthday.year > 1900 && age > 0) 'turns $age',
      if ((values['relationship'] ?? '').isNotEmpty) values['relationship']!,
    ].join(' · ');
  }

  String? _giftRecipientName(
    HouseholdRecord gift,
    Map<int, HouseholdRecord> people,
  ) =>
      people[int.tryParse(gift.fields['personId'] ?? '')]?.fields['title'] ??
      gift.fields['person'];

  Widget _giftSearchField() => TextField(
    controller: _giftSearch,
    textInputAction: TextInputAction.search,
    onChanged: (_) => _update(() {}),
    decoration: InputDecoration(
      labelText: 'Search gifts',
      hintText: 'Gift, recipient or occasion',
      prefixIcon: const Icon(Icons.search_rounded),
      suffixIcon: _giftSearch.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear gift search',
              onPressed: () => _update(_giftSearch.clear),
              icon: const Icon(Icons.close_rounded),
            ),
    ),
  );
}

const _giftSortKey = 'giftIdeasSort';

/// How gift ideas are sorted, kept on this phone like the lists' own orders.
enum _GiftSort {
  newest('Newest first', 'Last added at the top'),
  person('Who it’s for', 'Grouped by person'),
  occasion('Occasion', 'Soonest first'),
  name('A to Z', 'By name');

  const _GiftSort(this.label, this.detail);

  final String label;
  final String detail;
}
