part of 'app_database.dart';

class PersonalRestoreNotEmptyException implements Exception {
  const PersonalRestoreNotEmptyException();
}

/// Settings that describe this phone rather than your choices. They stay out
/// of backups, and a restore leaves them alone.
const _phoneOnlySettings = {
  'mode',
  'activeHousehold',
  'shoppingActor',
  'notifications',
  // The launcher icon is switched by the phone itself.
  'appIcon',
  'shoppingTrip',
  'lastPersonalBackupSavedAt',
  'lastPersonalBackupDownloadAt',
  'sharedFieldsBackfilled',
  'sharedOccasionMetadataBackfilled',
  _copiedPersonalRecordsKey,
  lastHouseholdSyncKey,
  householdLoginKey,
  householdMembersKey,
};
const _phoneOnlySettingPrefixes = ['taskAssignmentNotice.'];

bool _backsUpSetting(String key) =>
    !_phoneOnlySettings.contains(key) &&
    !_phoneOnlySettingPrefixes.any(key.startsWith);

/// In a household, the numbers of the personal records copied into it.
const _copiedPersonalRecordsKey = 'copiedPersonalRecords';

/// Holds automatic gift task keys, which start with a person's number.
const _skippedGiftTasksSetting = 'peopleSkippedGiftTasks';

extension PersonalBackup on AppDatabase {
  static const _recordKinds = [
    RecordKind.people,
    RecordKind.occasions,
    RecordKind.gifts,
    RecordKind.renewals,
    RecordKind.recommendations,
    RecordKind.tasks,
    RecordKind.catchUp,
    RecordKind.wishes,
  ];

  Future<String> exportPersonalBackup() {
    if (isHousehold) throw StateError('Expected a personal workspace.');
    return transaction(() async {
      final tools = await readExtraTools();
      final enabled = await readEnabledLists();
      return jsonEncode({
        'version': 1,
        'items': [
          for (final item in await loadItems())
            {
              'name': item.name,
              'aisle': item.aisle,
              'checked': item.checked,
              'quantity': item.quantity,
              'notes': item.notes,
            },
        ],
        'records': {
          for (final kind in _recordKinds)
            kind.name: [
              for (final record in await loadRecords(kind))
                {'id': record.id, 'fields': record.fields},
            ],
        },
        'settings': {
          for (final MapEntry(:key, :value) in (await readSettings()).entries)
            if (_backsUpSetting(key)) key: value,
        },
        // Read by builds before 1.0.2, which ignore 'settings'.
        'aisleOrder': await readSetting('aisleOrder'),
        'listTools': {
          'shopping': tools.shopping,
          'lifeAdmin': tools.lifeAdmin,
          for (final list in AppList.optional)
            list.name: enabled.contains(list),
        },
      });
    });
  }

  Future<void> restorePersonalBackup(String contents) async {
    if (isHousehold) throw StateError('Expected a personal workspace.');
    final decoded = jsonDecode(contents);
    if (decoded is! Map<String, dynamic> ||
        decoded['version'] != 1 ||
        decoded['items'] is! List ||
        decoded['records'] is! Map<String, dynamic>) {
      throw const FormatException('Unsupported personal backup.');
    }
    final items = decoded['items'] as List;
    final records = decoded['records'] as Map<String, dynamic>;
    final order = decoded['aisleOrder'];
    final toolSettings = decoded['listTools'];
    final ExtraTools? tools = switch (toolSettings) {
      null => null,
      {'shopping': final bool shopping, 'lifeAdmin': final bool lifeAdmin} => (
        shopping: shopping,
        lifeAdmin: lifeAdmin,
      ),
      _ => throw const FormatException('Invalid list tool settings.'),
    };
    final optional = <AppList, bool>{};
    for (final list in AppList.optional) {
      final value = (toolSettings as Map?)?[list.name];
      if (value is bool) {
        optional[list] = value;
      } else if (value != null) {
        throw const FormatException('Invalid optional list setting.');
      }
    }
    final savedSettings = switch (decoded['settings']) {
      null => const <String, String>{},
      final Map<String, dynamic> map
          when map.values.every((value) => value is String) =>
        {
          for (final MapEntry(:key, :value) in map.entries)
            if (_backsUpSetting(key)) key: value as String,
        },
      _ => throw const FormatException('Invalid saved settings.'),
    };
    if (order != null) {
      final aisles = order is String ? jsonDecode(order) : null;
      if (aisles is! List || aisles.any((aisle) => aisle is! String)) {
        throw const FormatException('Invalid saved aisle order.');
      }
    }
    await transaction(() async {
      for (final kind in _recordKinds) {
        if ((await loadRecords(kind)).isNotEmpty) {
          throw const PersonalRestoreNotEmptyException();
        }
      }
      if ((await loadItems()).isNotEmpty) {
        throw const PersonalRestoreNotEmptyException();
      }
      final highest = await customSelect(
        'SELECT COALESCE(MAX(id), 0) AS id FROM household_records',
      ).getSingle();
      // Shift the IDs past any local records while keeping links intact.
      final offset = highest.read<int>('id');
      int renumber(int id) => id + offset;
      for (final kind in _recordKinds) {
        if (const {
              RecordKind.recommendations,
              RecordKind.tasks,
              RecordKind.catchUp,
              RecordKind.wishes,
            }.contains(kind) &&
            !records.containsKey(kind.name)) {
          continue;
        }
        final entries = records[kind.name];
        if (entries is! List) {
          throw const FormatException('Missing personal records.');
        }
        for (final entry in entries) {
          if (entry
              case {
                'id': final int id,
                'fields': final Map<String, dynamic> fields,
              }
              when id > 0 &&
                  fields['title'] is String &&
                  fields.values.every((value) => value is String)) {
            final restoredFields = {...fields};
            for (final link in recordLinks) {
              final linkedId = int.tryParse(
                fields[link.field] as String? ?? '',
              );
              if (linkedId != null) {
                restoredFields[link.field] = '${renumber(linkedId)}';
              }
            }
            if (fields['autoGift'] case final String key?) {
              restoredFields['autoGift'] =
                  renumberAutoGiftKey(key, renumber) ?? key;
            }
            await customInsert(
              'INSERT INTO household_records (id, kind, fields) VALUES (?, ?, ?)',
              variables: [
                Variable(id + offset),
                Variable(kind.name),
                Variable(jsonEncode(restoredFields)),
              ],
            );
          } else {
            throw const FormatException('Invalid personal record.');
          }
        }
      }
      for (final item in items) {
        if (item case {
          'name': final String name,
          'aisle': final String aisle,
          'checked': final bool checked,
          'quantity': final String quantity,
          'notes': final String notes,
        } when name.trim().isNotEmpty && aisle.trim().isNotEmpty) {
          await customInsert(
            'INSERT INTO shopping_items (name, aisle, checked, quantity, notes) VALUES (?, ?, ?, ?, ?)',
            variables: [
              Variable(name),
              Variable(aisle),
              Variable(checked ? 1 : 0),
              Variable(quantity),
              Variable(notes),
            ],
          );
        } else {
          throw const FormatException('Invalid personal shopping item.');
        }
      }
      if (order is String) await writeSetting('aisleOrder', order);
      if (tools != null) await writeExtraTools(tools);
      for (final entry in optional.entries) {
        await setListEnabled(entry.key, entry.value);
      }
      for (final MapEntry(:key, :value) in savedSettings.entries) {
        await writeSetting(
          key,
          key == _skippedGiftTasksSetting
              ? value
                    .split('\n')
                    .map((line) => renumberAutoGiftKey(line, renumber) ?? line)
                    .join('\n')
              : value,
        );
      }
      await writeSetting('mode', 'personal');
    });
  }
}

extension TurnIntoHousehold on AppDatabase {
  /// Copies this personal workspace's people, occasions, gifts, Life Admin,
  /// tasks, wishes, shopping list and settings into a [household] workspace
  /// that is still empty on this phone. Links between records are kept.
  /// Shared records sync at the household's next sync. Gifts marked Private
  /// surprise and anything else private stay on this phone, as usual.
  /// Returns how many records and items were copied.
  Future<int> copyPersonalInto(AppDatabase household) async {
    if (isHousehold || !household.isHousehold) {
      throw StateError('Expected a personal and a household workspace.');
    }
    const kinds = [
      RecordKind.people,
      RecordKind.occasions,
      RecordKind.renewals,
      RecordKind.recommendations,
      RecordKind.gifts,
      RecordKind.tasks,
      RecordKind.wishes,
    ];
    final records = {for (final kind in kinds) kind: await loadRecords(kind)};
    final items = [
      for (final item in await loadItems())
        if (!item.checked) item,
    ];
    final settings = {
      for (final MapEntry(:key, :value) in (await readSettings()).entries)
        if (_backsUpSetting(key) && key != 'mode') key: value,
    };
    final linkFields = {for (final link in recordLinks) link.field};
    return household.transaction(() async {
      for (final kind in kinds) {
        if ((await household.loadRecords(kind)).isNotEmpty) {
          throw const PersonalRestoreNotEmptyException();
        }
      }
      if ((await household.loadItems()).isNotEmpty) {
        throw const PersonalRestoreNotEmptyException();
      }
      // First every record without its links, so each one has its new number,
      // then the links, renumbered.
      final ids = <int, int>{};
      final copied = <(RecordKind, int, Map<String, String>)>[];
      for (final kind in kinds) {
        for (final record in records[kind]!) {
          final unlinked = {
            for (final MapEntry(:key, :value) in record.fields.entries)
              if (!linkFields.contains(key) && key != 'autoGift') key: value,
          };
          final id = await household._storeRecord(kind, unlinked);
          ids[record.id] = id;
          copied.add((kind, id, record.fields));
        }
      }
      int renumber(int id) => ids[id] ?? id;
      for (final (kind, id, fields) in copied) {
        final linked = {...fields};
        for (final link in recordLinks) {
          final old = int.tryParse(fields[link.field] ?? '');
          if (old == null) continue;
          if (ids[old] case final int now) {
            linked[link.field] = '$now';
          } else {
            linked.remove(link.field);
          }
        }
        if (fields['autoGift'] case final String key) {
          linked['autoGift'] = renumberAutoGiftKey(key, renumber) ?? key;
        }
        await household._storeRecord(kind, linked, id: id);
        if (household._sharesPlanningKind(kind)) {
          await household._journalPlanningRecord(kind, id, linked);
        }
      }
      for (final item in items) {
        await household.addItem(
          item.name,
          item.aisle,
          item.quantity,
          item.notes,
        );
      }
      for (final MapEntry(:key, :value) in settings.entries) {
        await household.writeSetting(
          key,
          key == _skippedGiftTasksSetting
              ? value
                    .split('\n')
                    .map((line) => renumberAutoGiftKey(line, renumber) ?? line)
                    .join('\n')
              : value,
        );
      }
      await household.writeSetting(
        _copiedPersonalRecordsKey,
        ids.keys.join(','),
      );
      return copied.length + items.length;
    });
  }

  /// The numbers of this personal workspace's records that [household] looks
  /// after, so they don't remind you twice, or after you've changed or deleted
  /// them in the household: everything copied into it, and anything it has
  /// with the same name and date. The second covers households copied before
  /// the numbers were kept.
  Future<Set<int>> recordsKeptBy(AppDatabase household) async {
    String same(HouseholdRecord record) => jsonEncode([
      (record.fields['title'] ?? '').trim().toLowerCase(),
      record.fields['date'] ?? '',
    ]);
    final copied = await household.readSetting(_copiedPersonalRecordsKey) ?? '';
    final kept = {for (final id in copied.split(',')) ?int.tryParse(id)};
    for (final kind in const [
      RecordKind.people,
      RecordKind.occasions,
      RecordKind.renewals,
      RecordKind.tasks,
    ]) {
      final theirs = {
        for (final record in await household.loadRecords(kind)) same(record),
      };
      for (final record in await loadRecords(kind)) {
        if (theirs.contains(same(record))) kept.add(record.id);
      }
    }
    return kept;
  }
}
