part of 'app_database.dart';

extension SharedPlanningStorage on AppDatabase {
  Future<void> _initializePlanningJournal() => transaction(() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS household_planning_journal (
        id TEXT PRIMARY KEY,
        local_id INTEGER UNIQUE,
        entry TEXT NOT NULL
      )
    ''');
    // Share fields that earlier builds kept on this phone only. Bump the
    // version whenever a field is added to [sharedRecordFields].
    const migration = 'sharedFieldsBackfilled';
    const version = '2';
    if (await readSetting(migration) == version) return;
    final rows = await customSelect('''
      SELECT record.id, record.kind, record.fields, journal.entry
      FROM household_records AS record
      JOIN household_planning_journal AS journal ON journal.local_id = record.id
    ''').get();
    for (final row in rows) {
      final kind = RecordKind.values.asNameMap()[row.read<String>('kind')];
      final shareable = sharedRecordFields[kind?.name];
      if (kind == null || shareable == null) continue;
      final recorded = Map<String, String>.from(
        jsonDecode(row.read<String>('fields')) as Map,
      );
      final shared = _readPlanningEntry(row).fields;
      if (shared == null) continue;
      final missing = shareable.any(
        (key) => recorded.containsKey(key) && !shared.containsKey(key),
      );
      if (missing) {
        await _journalPlanningRecord(kind, row.read<int>('id'), recorded);
      }
    }
    await writeSetting(migration, version);
  });

  Future<void> _journalPlanningRecord(
    RecordKind kind,
    int localId,
    Map<String, String>? fields,
  ) async {
    final previous = await _planningEntryForLocalId(localId);
    final share =
        fields != null &&
        (!privateByDefaultKinds.contains(kind.name) ||
            fields['visibility'] == 'Household');
    if (!share && previous == null) return;
    final actor = await _shoppingActor();
    final random = Random.secure();
    final remoteId =
        previous?.id ??
        '${kind.name}:${base64UrlEncode(List.generate(18, (_) => random.nextInt(256)))}';
    final payload = share ? {...fields} : null;
    if (payload != null) {
      for (final key in ['person', 'occasion']) {
        final linkedId = int.tryParse(payload.remove('${key}Id') ?? '');
        final refKey = '${key}Ref';
        final previousRef = previous?.fields?[refKey];
        if (linkedId != null) {
          payload.remove(refKey);
          final linked = await _planningEntryForLocalId(linkedId);
          if (linked != null && linked.fields != null) {
            payload[refKey] = linked.id;
          }
        } else if ((payload[key] ?? '').isEmpty) {
          payload.remove(refKey);
        } else if (previousRef != null &&
            payload[key] == previous?.fields?[key]) {
          payload[refKey] = previousRef;
        }
      }
    }
    await _writePlanningEntry(
      SharedEntry(
        id: remoteId,
        kind: kind.name,
        revision: (previous?.revision ?? 0) + 1,
        actor: actor,
        fields: payload,
      ),
      share ? localId : null,
    );
  }

  Future<SharedEntry?> _planningEntryForLocalId(int localId) async {
    final row = await customSelect(
      'SELECT entry FROM household_planning_journal WHERE local_id = ?',
      variables: [Variable(localId)],
    ).getSingleOrNull();
    return row == null ? null : _readPlanningEntry(row);
  }

  SharedEntry _readPlanningEntry(QueryRow row) => SharedEntry.fromJson(
    jsonDecode(row.read<String>('entry')) as Map<String, dynamic>,
  );

  Future<Map<String, ({int? localId, SharedEntry entry})>>
  _readPlanningJournal() async {
    final rows = await customSelect(
      'SELECT id, local_id, entry FROM household_planning_journal',
    ).get();
    return {
      for (final row in rows)
        row.read<String>('id'): (
          localId: row.readNullable<int>('local_id'),
          entry: _readPlanningEntry(row),
        ),
    };
  }

  Future<void> _writePlanningEntry(SharedEntry entry, int? localId) =>
      customStatement(
        '''
    INSERT INTO household_planning_journal (id, local_id, entry) VALUES (?, ?, ?)
    ON CONFLICT (id) DO UPDATE SET local_id = excluded.local_id, entry = excluded.entry
  ''',
        [entry.id, localId, jsonEncode(entry.toJson())],
      );

  Future<List<SharedEntry>> loadSharedHousehold() async {
    return transaction(() async {
      final shopping = await loadSharedShopping();
      final planning = await _readPlanningJournal();
      return [...shopping, for (final row in planning.values) row.entry];
    });
  }

  Future<void> syncHousehold({
    required GitHubHouseholdSync service,
    required String repository,
    required String token,
    required bool Function() isOpen,
    bool includeOptionalLists = false,
    bool refreshMembership = false,
    String? memberName,
  }) async {
    final local = await loadSharedHousehold();
    final merged = await service.sync(
      repository: repository,
      token: token,
      local: local,
      includeOptionalLists: includeOptionalLists,
    );
    if (isOpen()) {
      if (refreshMembership) {
        await _refreshHouseholdMembership(
          service,
          repository,
          token,
          memberName,
        );
      }
      await applySharedHousehold(merged);
      await writeSetting(
        lastHouseholdSyncKey,
        DateTime.now().toUtc().toIso8601String(),
      );
    }
  }

  Future<void> _refreshHouseholdMembership(
    GitHubHouseholdSync service,
    String repository,
    String token,
    String? memberName,
  ) async {
    // Someone who joined with a household code shares the owner's token, so
    // they go by the name they chose rather than the token's GitHub account.
    String? login = memberName;
    if (login == null) {
      try {
        login = await service.authenticatedLogin(token);
      } catch (error, stack) {
        logError(error, stack);
        // Scheduling must not guess which account is using the device.
      }
    }
    await writeSetting(householdLoginKey, login ?? '');
    if (login == null) {
      await writeSetting(householdMembersKey, '[]');
      return;
    }
    final names = <String>{login};
    try {
      names.addAll(
        await service.syncMemberNames(
          repository: repository,
          token: token,
          name: login,
        ),
      );
    } catch (error, stack) {
      logError(error, stack);
    }
    try {
      final members = await service.listMembers(
        repository: repository,
        token: token,
      );
      names.addAll([for (final member in members) member.login]);
    } catch (error, stack) {
      // A token for one repository may not be allowed to list collaborators.
      logError(error, stack);
    }
    await writeSetting(householdMembersKey, jsonEncode(names.toList()));
  }

  Future<void> applySharedHousehold(Iterable<SharedEntry> incoming) async {
    await transaction(() => _applyMergedHousehold(incoming));
    if (!_sharedUpdates.isClosed) _sharedUpdates.add(null);
  }

  Future<void> _applyMergedHousehold(Iterable<SharedEntry> incoming) async {
    await applySharedShopping(incoming);
    final journal = await _readPlanningJournal();
    final current = journal.values.map((row) => row.entry);
    final merged = mergeHouseholdEntries(
      current,
      incoming.where((entry) => entry.kind != 'shopping'),
    );
    final localIds = {
      for (final row in journal.entries)
        if (row.value.localId != null) row.key: row.value.localId!,
    };

    for (final entry in merged) {
      final previous = journal[entry.id];
      if (identical(previous?.entry, entry)) continue;
      final kind = RecordKind.values.byName(entry.kind);
      final fields = entry.fields;
      if (fields == null) {
        if (previous?.localId case final int id) await _removeRecord(kind, id);
        localIds.remove(entry.id);
        await _writePlanningEntry(entry, null);
        continue;
      }
      _validatePlanningFields(kind, fields);
      final localId = await _storeRecord(
        kind,
        await _withLocalFields(kind, previous?.localId, fields),
        id: previous?.localId,
      );
      localIds[entry.id] = localId;
      await _writePlanningEntry(entry, localId);
    }
    final linkedKinds = {for (final entry in merged) entry.id: entry.kind};
    for (final entry in merged) {
      final localId = localIds[entry.id];
      final portable = entry.fields;
      if (localId == null ||
          portable == null ||
          !portable.keys.any(
            (key) => key == 'personRef' || key == 'occasionRef',
          )) {
        continue;
      }
      final kind = RecordKind.values.byName(entry.kind);
      final row = await customSelect(
        'SELECT fields FROM household_records WHERE id = ?',
        variables: [Variable(localId)],
      ).getSingle();
      final original = row.read<String>('fields');
      final fields = Map<String, String>.from(jsonDecode(original) as Map);
      for (final key in ['person', 'occasion']) {
        final remote = portable['${key}Ref'];
        final expected = key == 'person' ? 'people' : 'occasions';
        final linkedId = remote != null && linkedKinds[remote] == expected
            ? localIds[remote]
            : null;
        fields.remove('${key}Ref');
        final idKey = '${key}Id';
        if (linkedId != null) {
          fields[idKey] = linkedId.toString();
        } else {
          fields.remove(idKey);
        }
      }
      if (jsonEncode(fields) != original) {
        await _storeRecord(kind, fields, id: localId);
      }
    }
  }

  /// Lays a shared update over this phone's copy, so fields that stay on
  /// this phone (such as an automatic gift task's key) survive another
  /// member's edit. Local links are rebuilt from the shared ones afterwards.
  Future<Map<String, String>> _withLocalFields(
    RecordKind kind,
    int? localId,
    Map<String, String> shared,
  ) async {
    if (localId == null) return shared;
    final row = await customSelect(
      'SELECT fields FROM household_records WHERE id = ? AND kind = ?',
      variables: [Variable(localId), Variable(kind.name)],
    ).getSingleOrNull();
    if (row == null) return shared;
    final local = Map<String, String>.from(
      jsonDecode(row.read<String>('fields')) as Map,
    );
    final shareable = sharedRecordFields[kind.name] ?? const <String>{};
    bool rebuilt(String key) =>
        key.endsWith('Id') &&
        shareable.contains('${key.substring(0, key.length - 2)}Ref');
    return {
      for (final MapEntry(:key, :value) in local.entries)
        if (!shareable.contains(key) && !rebuilt(key)) key: value,
      ...shared,
    };
  }

  void _validatePlanningFields(RecordKind kind, Map<String, String> fields) {
    final encoded = switch (kind) {
      RecordKind.occasions || RecordKind.renewals => fields['tasks'],
      RecordKind.people => fields['birthdayTasks'],
      _ => null,
    };
    if (encoded != null) {
      final tasks = jsonDecode(encoded);
      if (tasks is! List ||
          tasks.any(
            (item) =>
                item is! Map ||
                item['title'] is! String ||
                item['done'] is! bool,
          )) {
        throw const FormatException('Invalid household checklist.');
      }
    }
    if ((fields['title']?.trim() ?? '').isEmpty) {
      throw const FormatException('Missing household record title.');
    }
    if (kind == RecordKind.occasions || kind == RecordKind.renewals) {
      if (DateTime.tryParse(fields['date'] ?? '') == null ||
          !{
            'Yearly',
            'Monthly',
            'Quarterly',
            'Every six months',
            'Custom',
            'One-off',
            if (kind == RecordKind.occasions)
              ...OccasionPreset.calendarRules.keys,
          }.contains(fields['recurrence'])) {
        throw const FormatException('Invalid household reminder.');
      }
    }
    if (fields['history'] case final String history) {
      final decoded = jsonDecode(history);
      if (decoded is! List || decoded.any((entry) => entry is! Map)) {
        throw const FormatException('Invalid household renewal history.');
      }
    }
  }
}
