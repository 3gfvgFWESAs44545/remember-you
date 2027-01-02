part of 'app_database.dart';

/// A household member and the version they last opened the household with, or
/// null if their app hasn't said yet.
typedef HouseholdMemberStatus = ({
  String name,
  bool owner,
  bool thisPhone,
  MemberVersion? version,
});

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
    const version = '4';
    if (await readSetting(migration) == version) return;
    final rows = await customSelect('''
      SELECT record.id, record.kind, record.fields, journal.entry
      FROM household_records AS record
      JOIN household_planning_journal AS journal ON journal.local_id = record.id
    ''').get();
    for (final row in rows) {
      final kind = RecordKind.values.asNameMap()[row.read<String>('kind')];
      if (kind == null || !sharedRecordFields.containsKey(kind.name)) continue;
      final recorded = Map<String, String>.from(
        jsonDecode(row.read<String>('fields')) as Map,
      );
      final shareable = _shareableFields(kind, recorded);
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
            fields['visibility'] == 'Household') &&
        !(kind == RecordKind.tasks && await _isSurpriseTask(fields));
    if (!share && previous == null) return;
    final actor = await _shoppingActor();
    final random = Random.secure();
    final remoteId =
        previous?.id ??
        '${kind.name}:${base64UrlEncode(List.generate(18, (_) => random.nextInt(256)))}';
    final payload = share ? {...fields} : null;
    if (kind == RecordKind.people && (fields?[memberField] ?? '').isNotEmpty) {
      payload?.removeWhere((key, _) => _birthdayPlanFields.contains(key));
    }
    if (payload != null) {
      for (final key in sharedRecordRefs.keys) {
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

  /// The household's id for the next turn of repeating task [id], worked out
  /// from the task as it is before it's ticked off. Two members who tick it
  /// off before their phones sync get the same one, so it comes back once.
  /// Null when the task isn't shared.
  Future<String?> nextTurnId(int id) async {
    if (!isHousehold) return null;
    final entry = await _planningEntryForLocalId(id);
    if (entry == null || entry.fields == null) return null;
    final digest = sha256.convert(utf8.encode('${entry.id} ${entry.revision}'));
    return 'tasks:${base64UrlEncode(digest.bytes.sublist(0, 18))}';
  }

  /// Shares the new task [id] as [turnId]. Only for one that hasn't synced.
  Future<void> shareAsTurn(int id, String turnId) async {
    final entry = await _planningEntryForLocalId(id);
    if (entry == null) return;
    final taken = await customSelect(
      'SELECT id FROM household_planning_journal WHERE id = ?',
      variables: [Variable(turnId)],
    ).getSingleOrNull();
    if (taken != null) return;
    await customStatement(
      'DELETE FROM household_planning_journal WHERE id = ?',
      [entry.id],
    );
    await _writePlanningEntry(
      SharedEntry(
        id: turnId,
        kind: entry.kind,
        revision: entry.revision,
        actor: entry.actor,
        fields: entry.fields,
      ),
      id,
    );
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
    String appVersion = '',
    bool ownsHousehold = false,
    bool claimOwner = false,
  }) async {
    // Null when nothing says who the owner is.
    Future<bool?> isOwner() async => ownsHousehold || claimOwner
        ? true
        : service.isOwner(
            repository: repository,
            token: token,
            name: memberName ?? await service.authenticatedLogin(token),
            usesGitHubLogin: memberName == null,
          );
    Future<void> report(String name, {List<String>? names}) => _reportVersion(
      service,
      repository,
      token,
      name: name,
      names: names,
      appVersion: appVersion,
      ownsHousehold: () async => await isOwner() ?? false,
      claimOwner: claimOwner,
    );

    final local = await loadSharedHousehold();
    final List<SharedEntry> merged;
    try {
      merged = await service.sync(
        repository: repository,
        token: token,
        local: local,
        includeOptionalLists: includeOptionalLists,
        // With no owner to wait for, nobody could ever move the data up.
        mayRaiseVersion: () async => await isOwner() ?? true,
      );
    } on HouseholdVersionException catch (error) {
      if (isOpen()) {
        await writeSetting(householdLockedAtKey, '${error.householdVersion}');
        // Let the others see this phone is waiting. Only its own version is
        // saved; the shared data stays as it was.
        try {
          await report(memberName ?? await service.authenticatedLogin(token));
        } catch (error, stack) {
          logError(error, stack);
        }
      }
      rethrow;
    }
    if (isOpen()) {
      await deleteSetting(householdLockedAtKey);
      if (refreshMembership) {
        final (:login, :names) = await _refreshHouseholdMembership(
          service,
          repository,
          token,
          memberName,
        );
        try {
          if (login != null) await report(login, names: names);
        } catch (error, stack) {
          logError(error, stack);
        }
      } else {
        await _refreshVersions(service, repository, token);
      }
      await applySharedHousehold(merged);
      await writeSetting(
        lastHouseholdSyncKey,
        DateTime.now().toUtc().toIso8601String(),
      );
    }
  }

  Future<void> _reportVersion(
    GitHubHouseholdSync service,
    String repository,
    String token, {
    required String name,
    required List<String>? names,
    required String appVersion,
    required Future<bool> Function() ownsHousehold,
    required bool claimOwner,
  }) async {
    final versions = await service.reportVersion(
      repository: repository,
      token: token,
      name: name,
      appVersion: appVersion,
      ownsHousehold: ownsHousehold,
      claimOwner: claimOwner,
    );
    await _saveVersions(versions, names: names);
  }

  /// Picks up what the others reported, without saving anything to GitHub.
  Future<void> _refreshVersions(
    GitHubHouseholdSync service,
    String repository,
    String token,
  ) async {
    try {
      await _saveVersions(
        await service.readVersions(repository: repository, token: token),
      );
    } catch (error, stack) {
      logError(error, stack);
      // The last known versions stay until the next sync.
    }
  }

  /// Keeps the versions on this phone. [names] is everyone on the member
  /// list, or null to keep the names from last time.
  Future<void> _saveVersions(
    HouseholdVersions versions, {
    List<String>? names,
  }) async {
    final known =
        names ?? [for (final it in await loadMemberVersions()) it.name];
    await writeSetting(
      householdVersionsKey,
      jsonEncode({
        'owner': versions.owner,
        'names': known,
        'members': {
          for (final MapEntry(:key, :value) in versions.members.entries)
            key: {'data': value.data, 'app': value.app},
        },
      }),
    );
  }

  /// Everyone in the household and the version they last opened it with, with
  /// the owner first. Empty until this phone has synced.
  Future<List<HouseholdMemberStatus>> loadMemberVersions() async {
    final saved = await readSetting(householdVersionsKey);
    if (saved == null) return const [];
    final decoded = jsonDecode(saved) as Map<String, dynamic>;
    final owner = decoded['owner'] as String?;
    final me = await readSetting(householdLoginKey) ?? '';
    final versions = <String, MemberVersion>{
      for (final MapEntry(:key, :value) in (decoded['members'] as Map).entries)
        key as String: (
          data: value['data'] as int,
          app: value['app'] as String,
        ),
    };
    final names = <String>[];
    for (final name in [
      ?owner,
      ...(decoded['names'] as List).cast<String>(),
      ...versions.keys,
    ]) {
      if (!names.any((it) => GitHubHouseholdSync.sameMember(it, name))) {
        names.add(name);
      }
    }
    final members = [
      for (final name in names)
        (
          name: name,
          owner: owner != null && GitHubHouseholdSync.sameMember(owner, name),
          thisPhone: GitHubHouseholdSync.sameMember(me, name),
          version: versions.entries
              .where((it) => GitHubHouseholdSync.sameMember(it.key, name))
              .firstOrNull
              ?.value,
        ),
    ];
    return [
      ...members.where((member) => member.owner),
      ...members.where((member) => !member.owner),
    ];
  }

  /// Updates who's in the household. Returns the name this person goes by and
  /// everyone on the household's own member list.
  Future<({String? login, List<String> names})> _refreshHouseholdMembership(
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
      return (login: null, names: const <String>[]);
    }
    final names = <String>{login};
    var listed = [login];
    var saved = false;
    try {
      listed = await service.syncMemberNames(
        repository: repository,
        token: token,
        name: login,
      );
      names.addAll(listed);
      saved = true;
    } catch (error, stack) {
      logError(error, stack);
    }
    try {
      final members = await service.listMembers(
        repository: repository,
        token: token,
      );
      // An owner who chose a name when they set the household up isn't on the
      // list by their GitHub login. It would look like someone else to give
      // tasks to, who never gets them.
      final owner = repository.split('/').first;
      final ownerGoesByName =
          saved &&
          !listed.any((name) => GitHubHouseholdSync.sameMember(name, owner));
      names.addAll([
        for (final member in members)
          if (!ownerGoesByName ||
              !GitHubHouseholdSync.sameMember(member.login, owner))
            member.login,
      ]);
    } catch (error, stack) {
      // A token for one repository may not be allowed to list collaborators.
      logError(error, stack);
    }
    await writeSetting(householdMembersKey, jsonEncode(names.toList()));
    return (login: login, names: listed);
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

    final joined = <int>{};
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
      if (kind == RecordKind.people &&
          (fields[memberField] ?? '').isNotEmpty &&
          (previous?.entry.fields?[memberField] ?? '').isEmpty) {
        joined.add(localId);
      }
      await _writePlanningEntry(entry, localId);
    }
    final linkedKinds = {for (final entry in merged) entry.id: entry.kind};
    for (final entry in merged) {
      final localId = localIds[entry.id];
      final portable = entry.fields;
      if (localId == null ||
          portable == null ||
          !sharedRecordRefs.keys.any(
            (key) => portable.containsKey('${key}Ref'),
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
      for (final MapEntry(:key, value: target) in sharedRecordRefs.entries) {
        final remote = portable['${key}Ref'];
        final expected = target.name;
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
    await _hideGiftTasksAbout(joined);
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
    final shareable = _shareableFields(kind, shared);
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
          TaskRepeat.parse(fields['recurrence']) == null &&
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
