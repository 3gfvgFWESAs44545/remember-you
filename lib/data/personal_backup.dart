part of 'shopping_database.dart';

class PersonalRestoreNotEmptyException implements Exception {
  const PersonalRestoreNotEmptyException();
}

extension PersonalBackup on ShoppingDatabase {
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
    if (sharedShopping) throw StateError('Expected a personal workspace.');
    return transaction(() async {
      final tools = await readExtraTools();
      final optional = await readOptionalLists();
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
        'aisleOrder': await readSetting('aisleOrder'),
        'listTools': {
          'shopping': tools.shopping,
          'lifeAdmin': tools.lifeAdmin,
          for (final list in OptionalList.values)
            list.name: optional.contains(list),
        },
      });
    });
  }

  Future<void> restorePersonalBackup(String contents) async {
    if (sharedShopping) throw StateError('Expected a personal workspace.');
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
    final optional = <OptionalList, bool>{};
    for (final list in OptionalList.values) {
      final value = (toolSettings as Map?)?[list.name];
      if (value is bool) {
        optional[list] = value;
      } else if (value != null) {
        throw const FormatException('Invalid optional list setting.');
      }
    }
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
      final settings = await loadRecords(RecordKind.settings);
      final offset = settings.isEmpty ? 0 : settings.last.id;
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
            // Shift the IDs past any local settings while keeping links intact.
            final restoredFields = {...fields};
            for (final key in [
              if (kind != RecordKind.people &&
                  kind != RecordKind.recommendations)
                'personId',
              if (kind == RecordKind.gifts) 'occasionId',
            ]) {
              final linkedId = int.tryParse(fields[key] as String? ?? '');
              if (linkedId != null) {
                restoredFields[key] = '${linkedId + offset}';
              }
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
        await writeSetting(entry.key.setting, entry.value ? 'yes' : 'no');
      }
      await writeSetting('mode', 'personal');
    });
  }
}
