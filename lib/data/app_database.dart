import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../sync/household_sync.dart';
import 'repeat_rule.dart';
import 'occasion_calendar.dart';
import 'extra_tools.dart';
import 'list_sort.dart';
import 'milestones.dart';
import 'occasion_plans.dart';
import 'record_fields.dart';
import '../log_error.dart';

export 'record_fields.dart' show RecordKind;

part 'shared_shopping.dart';
part 'shared_planning.dart';
part 'personal_backup.dart';
part 'personal_move.dart';
part 'household_people.dart';
part 'debug_data.dart';

const lastHouseholdSyncKey = 'lastSuccessfulHouseholdSyncAt';
const householdLoginKey = 'householdGitHubLogin';
const householdMembersKey = 'householdGitHubMembers';

/// The version each household member last opened the household with.
const householdVersionsKey = 'householdMemberVersions';

/// Starts the setting that says who was last told a task is theirs, in lower
/// case. The task's number follows.
const taskNoticePrefix = 'taskAssignmentNotice.';

/// The household's data version when it didn't match this phone's at the last
/// sync. Missing when they match.
const householdLockedAtKey = 'householdLockedAtVersion';

typedef ShoppingItem = ({
  int id,
  String name,
  String aisle,
  bool checked,
  String quantity,
  String notes,
});
typedef HouseholdRecord = ({int id, Map<String, String> fields});

class StaleRecordException implements Exception {
  const StaleRecordException();
}

class ShoppingAisleNeededException implements Exception {
  const ShoppingAisleNeededException();
}

class DuplicateShoppingItemException implements Exception {
  const DuplicateShoppingItemException();
}

class AppDatabase extends GeneratedDatabase {
  factory AppDatabase.household(String repository) {
    final encoded = base64UrlEncode(
      utf8.encode(repository),
    ).replaceAll('=', '');
    return AppDatabase(
      storageName: 'remember_you_household_$encoded',
      isHousehold: true,
    );
  }

  AppDatabase({String storageName = 'remember_you', this.isHousehold = false})
    : super.connect(
        driftDatabase(
          name: storageName,
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.dart.js'),
          ),
        ),
      );

  final bool isHousehold;
  final _sharedUpdates = StreamController<void>.broadcast();
  Stream<void> get sharedUpdates => _sharedUpdates.stream;

  @override
  Future<void> close() async {
    await _sharedUpdates.close();
    await super.close();
  }

  AppDatabase.withExecutor(super.executor, {this.isHousehold = false});

  @override
  int get schemaVersion => 4;

  @override
  Iterable<TableInfo> get allTables => const [];

  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement('''
      CREATE TABLE shopping_items (
        id INTEGER PRIMARY KEY,
        name TEXT NOT NULL COLLATE NOCASE,
        aisle TEXT NOT NULL COLLATE NOCASE,
        checked INTEGER NOT NULL DEFAULT 0 CHECK (checked IN (0, 1)),
        quantity TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        UNIQUE (name, aisle)
      )
    ''');
      await _createRecords();
      await _createSettings();
    },
    onUpgrade: (_, _, _) => _upgradeFeatureSchema(),
  );

  // An already-open browser worker can outlive a tab's app build. Check the
  // additive schema on that connection as well as during a normal Drift open.
  Future<void> initialize() async {
    await customSelect('SELECT 1').get();
    await _upgradeFeatureSchema();
    if (isHousehold) {
      await _initializeShoppingJournal();
      await _initializePlanningJournal();
    }
  }

  Future<void> _upgradeFeatureSchema() => transaction(() async {
    await _createRecords();
    await _createSettings();
    final columns = await customSelect(
      'PRAGMA table_info(shopping_items)',
    ).get();
    final names = columns.map((column) => column.read<String>('name')).toSet();
    if (!names.contains('quantity')) {
      await customStatement(
        "ALTER TABLE shopping_items ADD COLUMN quantity TEXT NOT NULL DEFAULT ''",
      );
    }
    if (!names.contains('notes')) {
      await customStatement(
        "ALTER TABLE shopping_items ADD COLUMN notes TEXT NOT NULL DEFAULT ''",
      );
    }
  });

  Future<void> _createRecords() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS household_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        fields TEXT NOT NULL
      )
    ''');
    await customStatement(
      'CREATE INDEX IF NOT EXISTS household_records_by_kind '
      'ON household_records (kind, id)',
    );
  }

  /// Settings live in their own table, one row per key. Builds before 1.0.2
  /// kept them as records of the kind `settings`; those move across once.
  Future<void> _createSettings() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    final old = await customSelect(
      "SELECT fields FROM household_records WHERE kind = 'settings' ORDER BY id",
    ).get();
    if (old.isEmpty) return;
    for (final row in old) {
      final fields = jsonDecode(row.read<String>('fields'));
      if (fields is! Map) continue;
      for (final MapEntry(:key, :value) in fields.entries) {
        if (key is! String || value is! String) continue;
        // The first saved value won, as it did when settings were records.
        await customStatement(
          'INSERT OR IGNORE INTO settings (key, value) VALUES (?, ?)',
          [key, value],
        );
      }
    }
    await customStatement(
      "DELETE FROM household_records WHERE kind = 'settings'",
    );
  }

  /// Records of one kind, oldest first. In a household, whatever is planned
  /// for whoever uses this phone is left out, so no screen can give it away.
  Future<List<HouseholdRecord>> loadRecords(RecordKind kind) async =>
      _withoutSurprises(kind, await _loadEveryRecord(kind));

  Future<List<HouseholdRecord>> _loadEveryRecord(RecordKind kind) async {
    final rows = await customSelect(
      'SELECT id, fields FROM household_records WHERE kind = ? ORDER BY id',
      variables: [Variable(kind.name)],
    ).get();
    return [
      for (final row in rows)
        (
          id: row.read<int>('id'),
          fields: Map<String, String>.from(
            jsonDecode(row.read<String>('fields')) as Map,
          ),
        ),
    ];
  }

  Future<void> saveRecord(
    RecordKind kind,
    Map<String, String> fields, {
    int? id,
    Map<String, String>? expected,
  }) => _saveRecord(kind, fields, id: id, expected: expected);

  /// Saves a new record and says which number it was given.
  Future<int> addRecord(RecordKind kind, Map<String, String> fields) =>
      _saveRecord(kind, fields);

  Future<int> _saveRecord(
    RecordKind kind,
    Map<String, String> fields, {
    int? id,
    Map<String, String>? expected,
  }) async {
    final journal = _sharesPlanningKind(kind);
    if (journal || expected != null) {
      return transaction(() async {
        if (id != null && expected != null) {
          await _checkExpected(kind, id, expected);
        }
        final kept = await _keepSurprise(kind, fields, id);
        final saved = await _storeRecord(kind, kept, id: id);
        if (journal) await _journalPlanningRecord(kind, saved, kept);
        if (kind == RecordKind.tasks) await _noteOwnTask(saved, kept);
        return saved;
      });
    }
    return _storeRecord(kind, fields, id: id);
  }

  /// A task saved on this phone for whoever uses it isn't news to them, so
  /// they're only told about tasks that arrive from someone else's.
  Future<void> _noteOwnTask(int id, Map<String, String> fields) async {
    if (!isHousehold) return;
    final me = await readSetting(householdLoginKey) ?? '';
    if (me.isNotEmpty &&
        GitHubHouseholdSync.sameMember(fields['assignedTo'] ?? '', me)) {
      await writeSetting('$taskNoticePrefix$id', me.toLowerCase());
    }
  }

  Future<int> _storeRecord(
    RecordKind kind,
    Map<String, String> fields, {
    int? id,
  }) async {
    if (id == null) {
      return customInsert(
        'INSERT INTO household_records (kind, fields) VALUES (?, ?)',
        variables: [Variable(kind.name), Variable(jsonEncode(fields))],
      );
    } else {
      final updated = await customUpdate(
        'UPDATE household_records SET fields = ? WHERE id = ? AND kind = ?',
        variables: [
          Variable(jsonEncode(fields)),
          Variable(id),
          Variable(kind.name),
        ],
      );
      if (updated != 1) throw StateError('The record is unavailable.');
      return id;
    }
  }

  Future<void> deleteRecord(
    RecordKind kind,
    int id, {
    Map<String, String>? expected,
  }) async {
    final journal = _sharesPlanningKind(kind);
    if (journal || expected != null) {
      await transaction(() async {
        if (expected != null) await _checkExpected(kind, id, expected);
        if (journal) await _journalPlanningRecord(kind, id, null);
        await _removeRecord(kind, id);
      });
      return;
    }
    await _removeRecord(kind, id);
  }

  Future<void> _checkExpected(
    RecordKind kind,
    int id,
    Map<String, String> expected,
  ) async {
    final current = await customSelect(
      'SELECT fields FROM household_records WHERE id = ? AND kind = ?',
      variables: [Variable(id), Variable(kind.name)],
    ).getSingleOrNull();
    if (current?.read<String>('fields') != jsonEncode(expected)) {
      throw const StaleRecordException();
    }
  }

  Future<void> _removeRecord(RecordKind kind, int id) => customStatement(
    'DELETE FROM household_records WHERE id = ? AND kind = ?',
    [id, kind.name],
  );

  bool _sharesPlanningKind(RecordKind kind) =>
      isHousehold &&
      kind != RecordKind.recommendations &&
      kind != RecordKind.catchUp;

  Future<String?> readSetting(String key) async {
    final row = await customSelect(
      'SELECT value FROM settings WHERE key = ?',
      variables: [Variable(key)],
    ).getSingleOrNull();
    return row?.read<String>('value');
  }

  /// Every setting on this phone, by key.
  Future<Map<String, String>> readSettings() async {
    final rows = await customSelect('SELECT key, value FROM settings').get();
    return {
      for (final row in rows)
        row.read<String>('key'): row.read<String>('value'),
    };
  }

  Future<void> writeSetting(String key, String value) => customStatement(
    '''
    INSERT INTO settings (key, value) VALUES (?, ?)
    ON CONFLICT (key) DO UPDATE SET value = excluded.value
    ''',
    [key, value],
  );

  Future<void> deleteSetting(String key) =>
      customStatement('DELETE FROM settings WHERE key = ?', [key]);

  Future<List<ShoppingItem>> loadItems() async {
    final rows = await customSelect('''
      SELECT id, name, aisle, checked, quantity, notes FROM shopping_items
      ORDER BY checked, aisle, name
    ''').get();
    return [
      for (final row in rows)
        (
          id: row.read<int>('id'),
          name: row.read<String>('name'),
          aisle: row.read<String>('aisle'),
          checked: row.read<int>('checked') == 1,
          quantity: row.read<String>('quantity'),
          notes: row.read<String>('notes'),
        ),
    ];
  }

  Future<void> addItem(
    String name,
    String aisle,
    String quantity,
    String notes,
  ) => _changeShopping(() => _upsertItem(name, aisle, quantity, notes));

  Future<void> quickAddItem(String name, String aisle) =>
      _changeShopping(() async {
        final itemName = name.trim();
        var itemAisle = aisle.trim();
        if (itemAisle.isEmpty) {
          final matches = await customSelect(
            'SELECT aisle FROM shopping_items WHERE name = ? LIMIT 2',
            variables: [Variable(itemName)],
          ).get();
          if (matches.length > 1) throw const ShoppingAisleNeededException();
          itemAisle = matches.singleOrNull?.read<String>('aisle') ?? 'Other';
        }
        await customStatement(
          '''
      INSERT INTO shopping_items (name, aisle) VALUES (?, ?)
      ON CONFLICT (name, aisle) DO UPDATE SET checked = 0
      ''',
          [itemName, itemAisle],
        );
      });

  Future<void> editItem(
    ShoppingItem item, {
    required String name,
    required String aisle,
    required String quantity,
    required String notes,
  }) => _changeShopping(() async {
    final nextName = name.trim();
    final nextAisle = aisle.trim();
    if (nextName.isEmpty || nextAisle.isEmpty) {
      throw ArgumentError('An item needs a name and aisle.');
    }
    final duplicate = await customSelect(
      'SELECT 1 FROM shopping_items WHERE name = ? AND aisle = ? AND id != ?',
      variables: [Variable(nextName), Variable(nextAisle), Variable(item.id)],
    ).getSingleOrNull();
    if (duplicate != null) throw const DuplicateShoppingItemException();

    // Keep the current checked state even if another device collected it.
    final updated = await customUpdate(
      '''
      UPDATE shopping_items SET name = ?, aisle = ?, quantity = ?, notes = ?
      WHERE id = ? AND name COLLATE BINARY = ? AND aisle COLLATE BINARY = ?
        AND quantity = ? AND notes = ?
      ''',
      variables: [
        Variable(nextName),
        Variable(nextAisle),
        Variable(quantity.trim()),
        Variable(notes.trim()),
        Variable(item.id),
        Variable(item.name),
        Variable(item.aisle),
        Variable(item.quantity),
        Variable(item.notes),
      ],
    );
    if (updated != 1) throw const StaleRecordException();
  });

  Future<void> _upsertItem(
    String name,
    String aisle,
    String quantity,
    String notes, {
    bool checked = false,
  }) => customStatement(
    '''
    INSERT INTO shopping_items (name, aisle, quantity, notes, checked) VALUES (?, ?, ?, ?, ?)
    ON CONFLICT (name, aisle) DO UPDATE SET
      name = excluded.name, aisle = excluded.aisle,
      checked = excluded.checked, quantity = excluded.quantity, notes = excluded.notes
  ''',
    [name.trim(), aisle.trim(), quantity.trim(), notes.trim(), checked ? 1 : 0],
  );

  Future<void> setChecked(int id, bool checked) => _changeShopping(
    () => customStatement(
      'UPDATE shopping_items SET checked = ? WHERE id = ?',
      [checked ? 1 : 0, id],
    ),
  );

  /// Deletes an item, on the list or ticked off, unless it has changed since
  /// it was loaded.
  Future<void> deleteShoppingItem(ShoppingItem item) =>
      _changeShopping(() async {
        final removed = await customUpdate(
          '''
          DELETE FROM shopping_items
          WHERE id = ? AND checked = ? AND name COLLATE BINARY = ?
            AND aisle COLLATE BINARY = ? AND quantity = ? AND notes = ?
          ''',
          variables: [
            Variable(item.id),
            Variable(item.checked ? 1 : 0),
            Variable(item.name),
            Variable(item.aisle),
            Variable(item.quantity),
            Variable(item.notes),
          ],
        );
        if (removed != 1) throw const StaleRecordException();
      });

  /// Moves every item in [from] into [to], for renaming or removing an aisle.
  /// An item that is already saved in [to] keeps that entry.
  Future<void> moveAisle(String from, String to) => _changeShopping(() async {
    final target = to.trim();
    if (target.isEmpty) throw ArgumentError('An aisle needs a name.');
    if (from.trim().toLowerCase() != target.toLowerCase()) {
      await customStatement(
        '''
        DELETE FROM shopping_items WHERE aisle = ?
          AND name IN (SELECT name FROM shopping_items WHERE aisle = ?)
        ''',
        [from, target],
      );
    }
    await customStatement(
      'UPDATE shopping_items SET aisle = ? WHERE aisle = ?',
      [target, from],
    );
  });

  /// Puts several collected items back on the list together.
  Future<void> addBackItems(Iterable<int> ids) => _changeShopping(() async {
    for (final id in ids) {
      await customStatement(
        'UPDATE shopping_items SET checked = 0 WHERE id = ?',
        [id],
      );
    }
  });

  Future<void> restoreShoppingItems() => _changeShopping(
    () => customStatement(
      'UPDATE shopping_items SET checked = 0 WHERE checked = 1',
    ),
  );
}
