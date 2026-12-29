part of 'app_database.dart';

/// On a person, the name of the household member they are. It's the name the
/// household knows them by, as on tasks assigned to them, and can differ from
/// the name on their page.
const memberField = 'member';

/// On a task about a household member, `yes` keeps it on this phone so they
/// don't see it.
const surpriseField = 'surprise';

/// What a member's birthday plan holds. It's about a surprise for them, so
/// each phone keeps its own.
const _birthdayPlanFields = {
  'birthdayTaskYear',
  'birthdayTasks',
  'birthdayTaskHistory',
};

/// Whether [person] is someone in the household, rather than someone the
/// household buys for.
bool isHouseholdMember(HouseholdRecord person) =>
    (person.fields[memberField] ?? '').isNotEmpty;

/// Whether [gift] is still an idea, and not for any occasion or birthday yet.
bool isLooseGiftIdea(HouseholdRecord gift) =>
    isGiftOutstanding(gift) &&
    (gift.fields['occasionId'] ?? '').isEmpty &&
    (gift.fields['birthdayGiftYear'] ?? '').isEmpty;

/// Whether one of [gifts] is [wish], going by its name.
bool isWishPlanned(HouseholdRecord wish, Iterable<HouseholdRecord> gifts) {
  String plain(HouseholdRecord record) =>
      (record.fields['title'] ?? '').trim().toLowerCase();
  return gifts.any((gift) => plain(gift) == plain(wish));
}

/// The fields of a [kind] of record that are shared, which for a person
/// depends on whether they're in the household.
Set<String> _shareableFields(RecordKind kind, Map<String, String> fields) {
  final shareable = sharedRecordFields[kind.name] ?? const <String>{};
  return kind == RecordKind.people && (fields[memberField] ?? '').isNotEmpty
      ? shareable.difference(_birthdayPlanFields)
      : shareable;
}

/// Everyone in a household is on its People list, so the others know their
/// birthday and what they'd like. Whatever is planned for a member stays off
/// the household's shared data, and never shows on that member's own phone.
extension HouseholdPeople on AppDatabase {
  /// Which person whoever uses this phone is, or null when they haven't said,
  /// or outside a household.
  Future<HouseholdRecord?> loadMyself() async {
    if (!isHousehold) return null;
    final me = await readSetting(householdLoginKey) ?? '';
    if (me.isEmpty) return null;
    return (await _loadEveryRecord(
      RecordKind.people,
    )).where((person) => _isMember(person.fields, me)).firstOrNull;
  }

  static bool _isMember(Map<String, String> person, String name) =>
      GitHubHouseholdSync.sameMember(person[memberField] ?? '', name);

  /// The name on each member's page, by the lower-case name or login that
  /// tasks are assigned to. Members who haven't added themselves are missing.
  Future<Map<String, String>> loadMemberNames() async => {
    if (isHousehold)
      for (final person in await _loadEveryRecord(RecordKind.people))
        if (isHouseholdMember(person))
          person.fields[memberField]!.trim().toLowerCase():
              person.fields['title'] ?? '',
  };

  /// Everyone on the People list except whoever uses this phone, for anything
  /// about buying presents.
  Future<List<HouseholdRecord>> loadPeopleToBuyFor() async {
    final me = await loadMyself();
    return [
      for (final person in await loadRecords(RecordKind.people))
        if (person.id != me?.id) person,
    ];
  }

  /// Whether this phone has joined a household, but whoever uses it isn't on
  /// the People list yet. False until the first sync says who they are.
  Future<bool> needsMyself() async =>
      isHousehold &&
      (await readSetting(householdLoginKey) ?? '').isNotEmpty &&
      await loadMyself() == null;

  /// Puts whoever uses this phone on the People list, with [details] such as
  /// their name and birthday. [person] is them when someone had already added
  /// them, so they aren't listed twice.
  Future<int> saveMyself(
    Map<String, String> details, {
    HouseholdRecord? person,
  }) async {
    final id = await transaction(() => _saveMyself(details, person));
    if (!_sharedUpdates.isClosed) _sharedUpdates.add(null);
    return id;
  }

  Future<int> _saveMyself(
    Map<String, String> details,
    HouseholdRecord? person,
  ) async {
    final login = await readSetting(householdLoginKey) ?? '';
    if (!isHousehold || login.isEmpty) {
      throw StateError('Sync the household first.');
    }
    // They might have picked the wrong person before.
    for (final other in await _loadEveryRecord(RecordKind.people)) {
      if (other.id != person?.id && _isMember(other.fields, login)) {
        await saveRecord(RecordKind.people, {
          ...other.fields,
          memberField: '',
        }, id: other.id);
      }
    }
    final before = person?.fields ?? const <String, String>{};
    final occasions = {
      for (final key in (before['giftOccasions'] ?? '').split(','))
        if (key.trim().isNotEmpty) key.trim(),
      // The others are reminded to buy for them from now on.
      if (person == null) 'christmas',
      if ((before['date'] ?? '').isEmpty) 'birthday',
    };
    final id = person?.id;
    final fields = {
      for (final MapEntry(:key, :value) in before.entries)
        if (!_birthdayPlanFields.contains(key)) key: value,
      ...details,
      'giftOccasions': occasions.join(','),
      memberField: login,
    };
    await saveRecord(
      RecordKind.people,
      fields,
      id: id,
      expected: person?.fields,
    );
    final me = (await loadMyself())!;
    // Nobody needs reminding to buy their own present.
    for (final task in await _loadEveryRecord(RecordKind.tasks)) {
      if (task.fields['personId'] == '${me.id}' &&
          (task.fields['autoGift'] ?? '').isNotEmpty) {
        await deleteRecord(RecordKind.tasks, task.id);
      }
    }
    return me.id;
  }

  /// What a member has shared from their Wish List, newest first.
  Future<List<HouseholdRecord>> loadWishesOf(HouseholdRecord person) async {
    final member = person.fields[memberField] ?? '';
    if (member.isEmpty) return const [];
    return [
      for (final wish in (await loadRecords(RecordKind.wishes)).reversed)
        if (wish.fields['visibility'] == 'Household' &&
            GitHubHouseholdSync.sameMember(
              wish.fields['addedBy'] ?? '',
              member,
            ))
          wish,
    ];
  }

  /// Saves [wish] as a gift idea for [person], the member who'd like it. It
  /// stays on this phone. [plan] holds the fields that put it on an occasion
  /// or birthday; if it's already an idea that isn't for anything, that one
  /// goes on it.
  Future<void> planWish(
    HouseholdRecord person,
    HouseholdRecord wish, {
    Map<String, String> plan = const {},
  }) => transaction(() async {
    final idea = [
      for (final gift in await loadRecords(RecordKind.gifts))
        if (gift.fields['personId'] == '${person.id}' &&
            isLooseGiftIdea(gift) &&
            isWishPlanned(wish, [gift]))
          gift,
    ].firstOrNull;
    if (idea != null) {
      await saveRecord(
        RecordKind.gifts,
        {...idea.fields, ...plan},
        id: idea.id,
        expected: idea.fields,
      );
      return;
    }
    await saveRecord(RecordKind.gifts, {
      'title': wish.fields['title']!,
      'status': 'Idea',
      'visibility': 'Private surprise',
      'person': person.fields['title']!,
      'personId': '${person.id}',
      for (final key in const ['link', 'notes'])
        if ((wish.fields[key] ?? '').isNotEmpty) key: wish.fields[key]!,
      ...plan,
    });
  });

  /// Leaves out whatever is planned for whoever uses this phone: gifts, and
  /// the automatic "Arrange and buy a gift" tasks shared by earlier versions.
  Future<List<HouseholdRecord>> _withoutSurprises(
    RecordKind kind,
    List<HouseholdRecord> records,
  ) async {
    if (!isHousehold ||
        records.isEmpty ||
        (kind != RecordKind.gifts && kind != RecordKind.tasks)) {
      return records;
    }
    final me = await loadMyself();
    if (me == null) return records;
    return [
      for (final record in records)
        if (record.fields['personId'] != '${me.id}' ||
            (kind == RecordKind.tasks &&
                !(record.fields['title'] ?? '').startsWith('Arrange and buy ')))
          record,
    ];
  }

  /// A new gift for a household member is always a private surprise. One that
  /// was shared before they joined carries on, so nobody loses it.
  Future<Map<String, String>> _keepSurprise(
    RecordKind kind,
    Map<String, String> fields,
    int? id,
  ) async {
    if (!isHousehold ||
        kind != RecordKind.gifts ||
        fields['visibility'] != 'Household') {
      return fields;
    }
    final personId = int.tryParse(fields['personId'] ?? '');
    if (personId == null || !await _isAboutMember(fields)) return fields;
    final shared = id == null ? null : await _planningEntryForLocalId(id);
    final person = await _planningEntryForLocalId(personId);
    final ref = shared?.fields?['personRef'];
    if (ref != null && ref == person?.id) return fields;
    return {...fields, 'visibility': 'Private surprise'};
  }

  Future<bool> _isAboutMember(Map<String, String> fields) async {
    final id = int.tryParse(fields['personId'] ?? '');
    if (id == null) return false;
    return (await _loadEveryRecord(
      RecordKind.people,
    )).any((person) => person.id == id && isHouseholdMember(person));
  }

  /// Whether a task gives away a present for someone in the household.
  Future<bool> _isSurpriseTask(Map<String, String> fields) async =>
      fields[surpriseField] == 'yes' ||
      ((fields['autoGift'] ?? '').isNotEmpty && await _isAboutMember(fields));

  /// Stops sharing the automatic gift tasks about [people] who have just
  /// joined. They stay on the phone that added them.
  Future<void> _hideGiftTasksAbout(Set<int> people) async {
    if (people.isEmpty) return;
    for (final task in await _loadEveryRecord(RecordKind.tasks)) {
      if ((task.fields['autoGift'] ?? '').isNotEmpty &&
          people.contains(int.tryParse(task.fields['personId'] ?? ''))) {
        await _journalPlanningRecord(RecordKind.tasks, task.id, task.fields);
      }
    }
  }
}
