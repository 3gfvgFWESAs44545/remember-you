part of 'app_database.dart';

/// Something in the personal lists the household doesn't have.
typedef PersonalLeftover = ({RecordKind kind, HouseholdRecord record});

/// What's still in the personal lists on this phone while a household is open.
typedef PersonalLeftovers = ({
  /// Not in the household, so clearing them would lose them.
  List<PersonalLeftover> missing,

  /// Shopping items the household's list doesn't have.
  List<ShoppingItem> shopping,

  /// How many things the household already has.
  int covered,
});

extension PersonalLeftoversCount on PersonalLeftovers {
  int get total => missing.length + shopping.length + covered;
  bool get isEmpty => total == 0;
}

/// Set on the personal workspace when someone chooses to keep its lists apart
/// from the household, so Home stops asking about them.
const _personalListsKeptKey = 'personalListsKeptApart';

/// Moves a personal workspace's lists into a household, so none are left
/// behind on the phone where you can't see them.
extension MoveIntoHousehold on AppDatabase {
  /// People and occasions come first, so the records that link to them know
  /// where they went.
  static const _movedKinds = [
    RecordKind.people,
    RecordKind.occasions,
    RecordKind.renewals,
    RecordKind.recommendations,
    RecordKind.gifts,
    RecordKind.tasks,
    RecordKind.catchUp,
    RecordKind.wishes,
  ];

  void _requirePersonalAnd(AppDatabase household) {
    if (isHousehold || !household.isHousehold) {
      throw StateError('Expected a personal and a household workspace.');
    }
  }

  static String _plain(String? text) =>
      (text ?? '').trim().toLowerCase().replaceAll('’', "'");

  /// The household's own copy of a personal [record], if it has one.
  static HouseholdRecord? _twin(
    RecordKind kind,
    HouseholdRecord record,
    List<HouseholdRecord> theirs,
  ) {
    final mine = record.fields;
    bool same(String key, Map<String, String> other) =>
        _plain(mine[key]) == _plain(other[key]);
    bool matches(Map<String, String> other) {
      if (!same('title', other)) return false;
      return switch (kind) {
        // Two people can share a name, but not with different birthdays.
        RecordKind.people =>
          same('date', other) ||
              (mine['date'] ?? '').isEmpty ||
              (other['date'] ?? '').isEmpty,
        // A yearly occasion moves on, so its date can be a year apart.
        RecordKind.occasions =>
          same('date', other) ||
              (!isMilestone(mine) &&
                  !isMilestone(other) &&
                  mine['recurrence'] != 'One-off' &&
                  mine['recurrence'] == other['recurrence'] &&
                  // One every few weeks or months can be anywhere in the year.
                  (TaskRepeat.parse(mine['recurrence']) != null ||
                      _sameTimeOfYear(mine['date'], other['date']))),
        RecordKind.gifts => same('person', other) && same('occasion', other),
        RecordKind.recommendations || RecordKind.wishes => true,
        _ => same('date', other),
      };
    }

    return theirs.where((other) => matches(other.fields)).firstOrNull;
  }

  /// Within a few weeks of the same day, which covers Easter and other dates
  /// that shift from year to year.
  static bool _sameTimeOfYear(String? mine, String? theirs) {
    final a = DateTime.tryParse(mine ?? '');
    final b = DateTime.tryParse(theirs ?? '');
    if (a == null || b == null) return false;
    final days = DateTime.utc(
      2000,
      a.month,
      a.day,
    ).difference(DateTime.utc(2000, b.month, b.day)).inDays.abs();
    return days <= 35 || days >= 366 - 35;
  }

  Future<Set<int>> _movedBefore(AppDatabase household) async => {
    for (final id
        in (await household.readSetting(_copiedPersonalRecordsKey) ?? '').split(
          ',',
        ))
      ?int.tryParse(id),
  };

  /// The numbers of this personal workspace's records that [household] looks
  /// after, so they don't remind you twice: everything copied into it, even if
  /// it was changed or deleted there later, and anything it has its own copy
  /// of. The second covers phones that joined before the numbers were kept.
  Future<Set<int>> recordsKeptBy(AppDatabase household) async {
    final kept = await _movedBefore(household);
    for (final kind in const [
      RecordKind.people,
      RecordKind.occasions,
      RecordKind.renewals,
      RecordKind.tasks,
    ]) {
      final theirs = await household.loadRecords(kind);
      for (final record in await loadRecords(kind)) {
        if (_twin(kind, record, theirs) != null) kept.add(record.id);
      }
    }
    return kept;
  }

  /// What's still in these personal lists while [household] is open.
  Future<PersonalLeftovers> leftoversBeside(AppDatabase household) async {
    _requirePersonalAnd(household);
    final before = await _movedBefore(household);
    final missing = <PersonalLeftover>[];
    var covered = 0;
    for (final kind in _movedKinds) {
      final theirs = await household.loadRecords(kind);
      for (final record in await loadRecords(kind)) {
        // Keep in touch and automatic gift tasks follow their person.
        if (kind == RecordKind.catchUp ||
            (record.fields['autoGift'] ?? '').isNotEmpty ||
            before.contains(record.id) ||
            _twin(kind, record, theirs) != null) {
          covered++;
        } else {
          missing.add((kind: kind, record: record));
        }
      }
    }
    final names = await household._shoppingNames();
    final shopping = <ShoppingItem>[];
    for (final item in await loadItems()) {
      if (names.contains((_plain(item.name), _plain(item.aisle)))) {
        covered++;
      } else {
        shopping.add(item);
      }
    }
    return (missing: missing, shopping: shopping, covered: covered);
  }

  Future<Set<(String, String)>> _shoppingNames() async => {
    for (final item in await loadItems())
      (_plain(item.name), _plain(item.aisle)),
  };

  /// Moves this personal workspace's lists into [household] and clears them
  /// from here. What the household already has isn't added twice, and links
  /// such as who a gift is for point at the household's own copy.
  ///
  /// [records] and [shopping] choose what to bring from [leftoversBeside].
  /// Anything else is deleted, so ask first. Leave them out to bring
  /// everything. Gifts marked Private surprise and anything else private stay
  /// on this phone, as usual.
  ///
  /// Nothing is cleared until the household has it all, so an interruption
  /// can leave a copy behind but never lose anything.
  Future<void> moveInto(
    AppDatabase household, {
    Set<int>? records,
    bool shopping = true,
  }) async {
    _requirePersonalAnd(household);
    final mine = {
      for (final kind in _movedKinds) kind: await loadRecords(kind),
    };
    final items = await loadItems();
    final settings = await readSettings();
    await household.transaction(
      () => _addTo(
        household,
        mine,
        shopping ? items : const [],
        settings,
        records,
      ),
    );
    await _clearLists(
      {
        for (final list in mine.values)
          for (final record in list) record.id,
      },
      {for (final item in items) item.id},
    );
  }

  Future<void> _addTo(
    AppDatabase household,
    Map<RecordKind, List<HouseholdRecord>> mine,
    List<ShoppingItem> items,
    Map<String, String> settings,
    Set<int>? chosen,
  ) async {
    final theirs = {
      for (final kind in _movedKinds) kind: await household.loadRecords(kind),
    };
    final fresh = theirs.values.every((list) => list.isEmpty);
    final before = await _movedBefore(household);
    // Each record's number in the household, whether it was added just now or
    // was already there.
    final ids = <int, int>{};
    final twins = <int, HouseholdRecord>{};
    final added = <(RecordKind, int, HouseholdRecord)>[];
    final linkFields = {for (final link in recordLinks) link.field};
    final keptInTouch = {
      for (final record in theirs[RecordKind.catchUp]!)
        record.fields['personId'],
    };
    // First every record without its links, so each one has its new number,
    // then the links, renumbered.
    for (final kind in _movedKinds) {
      for (final record in mine[kind]!) {
        final fields = record.fields;
        final person = ids[int.tryParse(fields['personId'] ?? '')];
        final autoGift = (fields['autoGift'] ?? '').isNotEmpty;
        if (kind == RecordKind.catchUp) {
          if (person == null || !keptInTouch.add('$person')) continue;
        } else {
          final twin = _twin(kind, record, theirs[kind]!);
          if (twin != null) {
            ids[record.id] = twin.id;
            twins[record.id] = twin;
            if (!before.contains(record.id)) {
              await _fillBlanks(household, kind, record, twin);
            }
            continue;
          }
          if (before.contains(record.id)) continue;
          if (autoGift) {
            // The household adds its own for people it already had.
            if (person == null ||
                twins.containsKey(int.parse(fields['personId']!))) {
              continue;
            }
          } else if (chosen != null && !chosen.contains(record.id)) {
            continue;
          }
        }
        final id = await household._storeRecord(kind, {
          for (final MapEntry(:key, :value) in fields.entries)
            if (!linkFields.contains(key) && key != 'autoGift') key: value,
        });
        ids[record.id] = id;
        added.add((kind, id, record));
      }
    }
    int renumber(int id) => ids[id] ?? id;
    final occasions = {
      for (final record in mine[RecordKind.occasions]!) record.id: record,
    };
    for (final (kind, id, record) in added) {
      final linked = {...record.fields};
      for (final link in recordLinks) {
        final old = int.tryParse(record.fields[link.field] ?? '');
        if (old == null) continue;
        if (ids[old] case final int now) {
          linked[link.field] = '$now';
        } else {
          linked.remove(link.field);
        }
      }
      if (kind == RecordKind.gifts) {
        // A gift for this year's Christmas joins the household's Christmas,
        // which counts its years separately.
        final old = int.tryParse(record.fields['occasionId'] ?? '');
        if ((occasions[old], twins[old]) case (
          final from?,
          final to?,
        ) when isCurrentOccasionGift(record, from)) {
          linked.addAll(giftOccasionFields(to));
        }
      }
      if (record.fields['autoGift'] case final String key) {
        linked['autoGift'] = _renumberOccasions(
          renumberAutoGiftKey(key, renumber) ?? key,
          renumber,
        );
      }
      if (record.fields['giftOccasions'] case final String ticked) {
        linked['giftOccasions'] = _renumberOccasions(ticked, renumber);
      }
      final kept = await household._keepSurprise(kind, linked, id);
      await household._storeRecord(kind, kept, id: id);
      if (household._sharesPlanningKind(kind)) {
        await household._journalPlanningRecord(kind, id, kept);
      }
    }
    final names = await household._shoppingNames();
    final missing = [
      for (final item in items)
        if (!names.contains((_plain(item.name), _plain(item.aisle)))) item,
    ];
    if (missing.isNotEmpty) {
      await household._changeShopping(() async {
        for (final item in missing) {
          await household._upsertItem(
            item.name,
            item.aisle,
            item.quantity,
            item.notes,
            checked: item.checked,
          );
        }
      });
    }
    // A household with lists of its own has its own settings too.
    if (fresh) {
      for (final MapEntry(:key, :value) in settings.entries) {
        if (!_backsUpSetting(key)) continue;
        await household.writeSetting(
          key,
          key == _skippedGiftTasksSetting
              ? value
                    .split('\n')
                    .map(
                      (line) => _renumberOccasions(
                        renumberAutoGiftKey(line, renumber) ?? line,
                        renumber,
                      ),
                    )
                    .join('\n')
              : value,
        );
      }
    }
    await household.writeSetting(
      _copiedPersonalRecordsKey,
      {...before, ...ids.keys}.join(','),
    );
  }

  /// Details the household left blank, such as a birthday, come across from
  /// the personal copy rather than being lost with it.
  Future<void> _fillBlanks(
    AppDatabase household,
    RecordKind kind,
    HouseholdRecord mine,
    HouseholdRecord theirs,
  ) async {
    final details = switch (kind) {
      RecordKind.people => const [
        'date',
        'relationship',
        'group',
        'interests',
        'notes',
      ],
      RecordKind.occasions || RecordKind.renewals => const ['notes'],
      _ => const <String>[],
    };
    final filled = {
      for (final key in details)
        if ((theirs.fields[key] ?? '').isEmpty &&
            (mine.fields[key] ?? '').isNotEmpty)
          key: mine.fields[key]!,
    };
    if (filled.isEmpty) return;
    await household.saveRecord(kind, {
      ...theirs.fields,
      ...filled,
    }, id: theirs.id);
  }

  /// An occasion of your own is stored as `occasion-12`, by its number.
  static String _renumberOccasions(
    String text,
    int Function(int id) renumber,
  ) => text.replaceAllMapped(
    RegExp(r'\boccasion-(\d+)'),
    (match) => 'occasion-${renumber(int.parse(match[1]!))}',
  );

  /// Deletes everything in these personal lists. Settings stay.
  Future<void> clearPersonalLists() async {
    if (isHousehold) throw StateError('Expected a personal workspace.');
    await _clearLists(
      {
        for (final kind in _movedKinds)
          for (final record in await loadRecords(kind)) record.id,
      },
      {for (final item in await loadItems()) item.id},
    );
  }

  Future<void> _clearLists(
    Set<int> records,
    Set<int> items,
  ) => transaction(() async {
    for (final id in records) {
      await customStatement('DELETE FROM household_records WHERE id = ?', [id]);
    }
    for (final id in items) {
      await customStatement('DELETE FROM shopping_items WHERE id = ?', [id]);
    }
    await deleteSetting(_personalListsKeptKey);
  });

  /// Whether there's anything in these personal lists.
  Future<bool> hasPersonalLists() async {
    for (final kind in _movedKinds) {
      if ((await loadRecords(kind)).isNotEmpty) return true;
    }
    return (await loadItems()).isNotEmpty;
  }

  Future<bool> personalListsKeptApart() async =>
      await readSetting(_personalListsKeptKey) == 'yes';

  Future<void> keepPersonalListsApart() =>
      writeSetting(_personalListsKeptKey, 'yes');
}
