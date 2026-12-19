part of 'shopping_database.dart';

extension SharedShoppingStorage on ShoppingDatabase {
  Future<void> _initializeShoppingJournal() => customStatement('''
    CREATE TABLE IF NOT EXISTS household_shopping_journal (
      id TEXT PRIMARY KEY,
      entry TEXT NOT NULL
    )
  ''');

  Future<void> _changeShopping(Future<void> Function() operation) =>
      transaction(() async {
        await operation();
        if (!sharedShopping) return;
        final journal = {
          for (final entry in await loadSharedShopping()) entry.id: entry,
        };
        final actor = await _shoppingActor();
        for (final item in await loadItems()) {
          final id = _sharedItemId(item.name, item.aisle);
          final fields = {
            'name': item.name,
            'aisle': item.aisle,
            'quantity': item.quantity,
            'notes': item.notes,
            'checked': item.checked ? '1' : '0',
          };
          final previous = journal.remove(id);
          final oldFields = previous?.fields;
          if (oldFields != null &&
              fields.entries.every(
                (value) => oldFields[value.key] == value.value,
              )) {
            continue;
          }
          await _writeShoppingEntry(
            SharedEntry(
              id: id,
              kind: 'shopping',
              generation: previous?.generation ?? 0,
              revision: (previous?.revision ?? 0) + 1,
              actor: actor,
              fields: fields,
            ),
          );
        }
        for (final previous in journal.values) {
          if (previous.fields == null) continue;
          // A rename or aisle move retires the old identity. An offline edit
          // of that identity must not revive it when the devices catch up.
          await _writeShoppingEntry(
            SharedEntry(
              id: previous.id,
              kind: 'shopping',
              generation: previous.generation + 1,
              revision: previous.revision + 1,
              actor: actor,
              fields: null,
            ),
          );
        }
      });

  Future<String> _shoppingActor() async {
    final existing = await readSetting('shoppingActor');
    if (existing != null) return existing;
    final random = Random.secure();
    final actor = base64UrlEncode(
      List.generate(18, (_) => random.nextInt(256)),
    );
    await writeSetting('shoppingActor', actor);
    return actor;
  }

  String _sharedItemId(String name, String aisle) =>
      'shopping:${base64UrlEncode(utf8.encode(jsonEncode([_sqliteNoCase(name), _sqliteNoCase(aisle)])))}';

  // Match SQLite NOCASE, which folds ASCII letters only.
  String _sqliteNoCase(String input) => input.replaceAllMapped(
    RegExp('[A-Z]'),
    (match) => match[0]!.toLowerCase(),
  );

  Future<List<SharedEntry>> loadSharedShopping() async {
    if (!sharedShopping) {
      throw StateError('Open household storage before reading shared items.');
    }
    final rows = await customSelect(
      'SELECT entry FROM household_shopping_journal',
    ).get();
    return [
      for (final row in rows)
        SharedEntry.fromJson(
          jsonDecode(row.read<String>('entry')) as Map<String, dynamic>,
        ),
    ];
  }

  Future<void> _writeShoppingEntry(SharedEntry entry) => customStatement(
    '''
    INSERT INTO household_shopping_journal (id, entry) VALUES (?, ?)
    ON CONFLICT (id) DO UPDATE SET entry = excluded.entry
  ''',
    [entry.id, jsonEncode(entry.toJson())],
  );

  Future<void> applySharedShopping(Iterable<SharedEntry> incoming) =>
      transaction(() async {
        final current = {
          for (final entry in await loadSharedShopping()) entry.id: entry,
        };
        final merged = mergeHouseholdEntries(
          current.values,
          incoming.where((entry) => entry.kind == 'shopping'),
        );
        for (final entry in merged) {
          final before = current[entry.id];
          if (identical(before, entry)) continue;
          final fields = entry.fields;
          if (fields == null) {
            final old = before?.fields;
            if (old != null) {
              await customStatement(
                'DELETE FROM shopping_items WHERE name = ? AND aisle = ?',
                [old['name'], old['aisle']],
              );
            }
          } else {
            final name = fields['name']?.trim() ?? '';
            final aisle = fields['aisle']?.trim() ?? '';
            if (name.isEmpty ||
                aisle.isEmpty ||
                _sharedItemId(name, aisle) != entry.id) {
              throw const FormatException('Invalid shared shopping item.');
            }
            await _upsertItem(
              name,
              aisle,
              fields['quantity'] ?? '',
              fields['notes'] ?? '',
              checked: fields['checked'] == '1',
            );
          }
          await _writeShoppingEntry(entry);
        }
      });
}
