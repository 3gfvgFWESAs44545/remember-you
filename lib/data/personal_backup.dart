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
  _personalListsKeptKey,
  lastHouseholdSyncKey,
  householdLoginKey,
  householdMembersKey,
  householdVersionsKey,
  householdLockedAtKey,
};
const _phoneOnlySettingPrefixes = ['taskAssignmentNotice.', 'planTaskNotice.'];

bool _backsUpSetting(String key) =>
    !_phoneOnlySettings.contains(key) &&
    !_phoneOnlySettingPrefixes.any(key.startsWith);

/// In a household, the numbers of the personal records moved into it.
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
              : recordOrderKeys.contains(key)
              ? renumberListOrder(value, renumber)
              : value,
        );
      }
      await writeSetting('mode', 'personal');
    });
  }
}
