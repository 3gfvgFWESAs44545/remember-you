part of 'app_database.dart';

enum DebugSection {
  people('People', RecordKind.people),
  occasions('Occasions', RecordKind.occasions),
  gifts('Gift ideas', RecordKind.gifts),
  shopping('Shopping and catalogue'),
  renewals('Life Admin', RecordKind.renewals),
  recommendations('Recommendations', RecordKind.recommendations),
  tasks('Task List', RecordKind.tasks),
  catchUp('Catch Up', RecordKind.catchUp),
  wishes('Wish List', RecordKind.wishes);

  const DebugSection(this.label, [this.kind]);

  final String label;
  final RecordKind? kind;
}

extension DebugData on AppDatabase {
  void _requirePersonalDebug() {
    if (isHousehold) throw StateError('Debug data requires personal mode.');
  }

  Future<void> addDummyData() => transaction(() async {
    _requirePersonalDebug();
    final today = DateTime.now();
    DateTime daysFromNow(int days) =>
        DateTime(today.year, today.month, today.day + days);
    final fixtures = <String, HouseholdRecord>{};
    for (final section in DebugSection.values) {
      final kind = section.kind;
      if (kind == null) continue;
      for (final row in await loadRecords(kind)) {
        if (row.fields['debugFixture'] case final key?) fixtures[key] = row;
      }
    }
    Future<int> seed(
      RecordKind kind,
      String key,
      Map<String, String> fields,
    ) async {
      final previous = fixtures[key];
      if (previous == null) {
        return _storeRecord(kind, {...fields, 'debugFixture': key});
      }
      const links = [
        (
          'personId',
          ['person', 'birthdayGiftYear', 'occasionDate', 'occasion'],
        ),
        ('occasionId', ['occasion', 'occasionDate', 'occasionOccurrence']),
      ];
      final restored = <String, String>{};
      for (final (id, relatedFields) in links) {
        if (previous.fields.containsKey(id) || !fields.containsKey(id)) {
          continue;
        }
        for (final field in [id, ...relatedFields]) {
          if (fields[field] case final value?) restored[field] = value;
        }
      }
      if (restored.isNotEmpty) {
        await _storeRecord(kind, {
          ...previous.fields,
          ...restored,
        }, id: previous.id);
      }
      return previous.id;
    }

    final personIds = <int>[];
    for (final (index, name) in [
      'Emma Reed',
      'James Reed',
      'Avery Chen',
      'Sam Patel',
      'Robin Ellis',
      'Morgan Bell',
    ].indexed) {
      final birthday = daysFromNow(5 + index * 9);
      final person = await seed(RecordKind.people, 'person-$index', {
        'title': name,
        'date': dateValue(DateTime(1990 + index, birthday.month, birthday.day)),
        'interests': [
          'Pottery',
          'Cooking',
          'Music',
          'Gardening',
          'Walking',
          'Reading',
        ][index],
        'birthdayTaskYear': '${birthday.year}',
        'birthdayTasks':
            '[{"title":"Choose a card","done":true},{"title":"Wrap the gift","done":false}]',
      });
      personIds.add(person);
      await seed(RecordKind.gifts, 'birthday-gift-$index', {
        'title': [
          'Pottery class',
          'Cookbook',
          'Concert tickets',
          'Seed collection',
          'Walking socks',
          'Book tokens',
        ][index],
        'person': name,
        'personId': '$person',
        'occasion': 'Birthday',
        'occasionDate': dateValue(birthday),
        'birthdayGiftYear': '${birthday.year}',
        'status': index.isEven ? 'To buy' : 'Bought',
        'visibility': 'Private surprise',
        'cost': '£${15 + index * 5}',
      });
      // Three people to keep in touch with: overdue, due soon, and fine.
      if (index >= 2 && index <= 4) {
        final (gap, ago, how) = [
          (30, 49, 'saw'),
          (14, 11, 'called'),
          (42, 9, 'messaged'),
        ][index - 2];
        final last = dateValue(daysFromNow(-ago));
        await seed(RecordKind.catchUp, 'keep-in-touch-$index', {
          'title': name,
          'personId': '$person',
          'remindAfterDays': '$gap',
          'catchUpCounts': 'saw,called,messaged',
          'startedAt': dateValue(daysFromNow(-120)),
          'visitDates': '["$last"]',
          'catchUpLog': '[{"date":"$last","how":"$how"}]',
        });
      }
    }

    // Milestones: one with a year, a big one shared by two people, one
    // without a year, and a gentle one.
    for (final (index, (who, phrase, starter, days, yearsAgo)) in [
      (2, 'graduated uni', 'graduated', 9, 1),
      (1, 'got married', 'married', 40, 10),
      (3, 'met', 'friends', 3, 0),
      (4, 'lost Grandad', 'remembering', 20, 2),
    ].indexed) {
      final next = daysFromNow(days);
      final since = DateTime(
        yearsAgo == 0 ? 1900 : next.year - yearsAgo,
        next.month,
        next.day,
      );
      final names = [
        'Emma Reed',
        'James Reed',
        'Avery Chen',
        'Sam Patel',
        'Robin Ellis',
      ];
      final fields = <String, String>{
        'milestone': 'yes',
        'starter': starter,
        'phrase': phrase,
        'who': switch (starter) {
          'married' => 'with',
          'friends' => 'you',
          _ => 'person',
        },
        'person': names[who],
        'personId': '${personIds[who]}',
        if (starter == 'married') ...{
          'withPerson': names[0],
          'withPersonId': '${personIds[0]}',
        },
        'since': dateValue(since),
        'tone': starter == 'remembering' ? 'gentle' : 'celebrate',
        'recurrence': 'Yearly',
        'date': dateValue(next),
        'occasionOccurrence': '${next.year}',
        if (starter == 'married')
          'tasks':
              '[{"title":"Write an anniversary card","done":true},{"title":"Book a table or plan a meal at home","done":false}]',
      };
      final words = [
        fields['person'],
        if (starter == 'married') 'and ${fields['withPerson']}',
        phrase,
      ];
      fields['title'] = starter == 'friends'
          ? 'You and ${fields['person']} $phrase'
          : words.join(' ');
      await seed(RecordKind.occasions, 'milestone-$index', fields);
    }

    for (final (index, title) in [
      'Family dinner',
      'Our Anniversary',
      'Garden party',
    ].indexed) {
      final date = dateValue(daysFromNow(12 + index * 16));
      final occasion = await seed(RecordKind.occasions, 'occasion-$index', {
        'title': title,
        'date': date,
        'recurrence': 'One-off',
        'lead': '7 days before',
        'tasks':
            '[{"title":"Send invitations","done":true},{"title":"Plan food","done":false},{"title":"Pick up decorations","done":false}]',
      });
      await seed(RecordKind.gifts, 'occasion-gift-$index', {
        'title': ['Chocolate selection', 'Flowers', 'Garden lanterns'][index],
        'occasion': title,
        'occasionId': '$occasion',
        'occasionDate': date,
        'occasionOccurrence': '0',
        'status': 'To buy',
        'visibility': 'Private surprise',
      });
    }

    for (final (index, title) in [
      'Car insurance',
      'Boiler service',
      'Pet insurance',
    ].indexed) {
      await seed(RecordKind.renewals, 'renewal-$index', {
        'title': title,
        'date': dateValue(daysFromNow(8 + index * 18)),
        'recurrence': 'Yearly',
        'lead': '14 days before',
        'provider': [
          'Sample Cover',
          'Sample Heating',
          'Sample Pet Cover',
        ][index],
        'cost': '£${120 + index * 20}',
        'visibility': 'Private',
      });
    }

    // Optional lists: switch them on and give each a few examples.
    for (final list in AppList.optional) {
      await writeSetting(list.setting, list.settingFor(true));
    }
    DateTime nextWeekday(int weekday) =>
        daysFromNow((weekday - today.weekday + 7) % 7);
    for (final (index, (title, due, repeat, notes, done)) in [
      (
        'Book a boiler service',
        daysFromNow(3),
        '',
        'Ask about the radiator in the hall',
        false,
      ),
      ('Change the bed', nextWeekday(DateTime.saturday), 'weekly:6', '', false),
      (
        'Put the bins out',
        nextWeekday(DateTime.tuesday),
        'weekly:2',
        'Recycling every other week',
        false,
      ),
      ('Water the plants', daysFromNow(1), 'every:3', '', false),
      ('Return library books', daysFromNow(5), '', '', false),
      ('Pick up a parcel', daysFromNow(0), '', '', true),
    ].indexed) {
      await seed(RecordKind.tasks, 'task-$index', {
        'title': title,
        'date': dateValue(due),
        'repeat': repeat,
        'notes': notes,
        'assignedTo': '',
        'complete': done ? 'yes' : 'no',
        'completedAt': done ? dateValue(today) : '',
      });
    }
    for (final (index, (title, link, notes)) in [
      (
        'Pottery workshop',
        'https://example.com/pottery',
        'A weekend class would be lovely.',
      ),
      ('Vintage film camera', '', 'Any colour, second-hand is great.'),
      ('Cosy slippers', '', 'Size 6, something warm for winter.'),
      ('Bird feeder', '', 'One that hangs from the kitchen window.'),
    ].indexed) {
      await seed(RecordKind.wishes, 'wish-$index', {
        'title': title,
        'link': link,
        'notes': notes,
        'visibility': 'Private',
      });
    }
    for (final (index, (title, category, from, done)) in [
      ('The Thursday Murder Club', 'book', 3, false),
      ('Portal 2', 'game', 5, false),
      ('Desert Island Discs', 'podcast', 0, false),
      ('Paddington 2', 'movie', 1, false),
      ('The Iron Giant', 'movie', 2, true),
    ].indexed) {
      final friend = [
        'Emma Reed',
        'James Reed',
        'Avery Chen',
        'Sam Patel',
        'Robin Ellis',
        'Morgan Bell',
      ][from];
      await seed(RecordKind.recommendations, 'recommendation-$index', {
        'title': title,
        'category': category,
        'recommendedBy': friend,
        'recommendedById': '${personIds[from]}',
        'addedAt': today
            .subtract(Duration(days: 3 + index * 6))
            .toUtc()
            .toIso8601String(),
        'finished': done ? 'yes' : 'no',
      });
    }

    final existing = {
      for (final item in await loadItems()) (item.name, item.aisle),
    };
    for (final (aisle, names) in [
      ('Fruit & Veg', ['Baby spinach', 'Cherry tomatoes', 'Apples']),
      ('Bakery', ['Sourdough', 'Croissants', 'Bagels']),
      ('Frozen', ['Blueberries', 'Peas', 'Ice cream']),
      ('Drinks', ['Sparkling water', 'Orange juice', 'Tea']),
      ('Food Cupboard', ['Pasta', 'Chickpeas', 'Olive oil']),
      ('Dairy', ['Milk', 'Yoghurt', 'Cheddar']),
      ('Meat & Fish', ['Salmon fillets']),
      ('World Food', ['Naan bread']),
      ('Treats & Snacks', ['Chocolate biscuits']),
      ('Beer, Wine & Spirits', ['Cider']),
      ('Household', ['Washing-up liquid']),
      ('Health & Beauty', ['Hand cream']),
      ('Baby & Toddler', ['Baby wipes']),
      ('Pets', ['Cat biscuits']),
    ]) {
      for (final (index, name) in names.indexed) {
        if (!existing.add((name, aisle))) continue;
        await addItem(name, aisle, index == 0 ? '2' : '1', '');
        if (index == 2) {
          final item = (await loadItems()).firstWhere(
            (item) => item.name == name && item.aisle == aisle,
          );
          await setChecked(item.id, true);
        }
      }
    }
  });

  Future<void> clearDebugSections(Set<DebugSection> sections) =>
      transaction(() async {
        _requirePersonalDebug();
        if (sections.contains(DebugSection.shopping)) {
          await customStatement('DELETE FROM shopping_items');
        }
        final kinds = sections.map((section) => section.kind).nonNulls.toSet();
        final removedPeople = kinds.contains(RecordKind.people)
            ? (await loadRecords(
                RecordKind.people,
              )).map((row) => '${row.id}').toSet()
            : const <String>{};
        final removedOccasions = kinds.contains(RecordKind.occasions)
            ? (await loadRecords(
                RecordKind.occasions,
              )).map((row) => '${row.id}').toSet()
            : const <String>{};
        for (final kind in kinds) {
          await customStatement(
            'DELETE FROM household_records WHERE kind = ?',
            [kind.name],
          );
        }
        for (final kind in [
          RecordKind.occasions,
          RecordKind.gifts,
          RecordKind.renewals,
        ]) {
          if (kinds.contains(kind) ||
              (removedPeople.isEmpty && removedOccasions.isEmpty)) {
            continue;
          }
          for (final row in await loadRecords(kind)) {
            final fields = {...row.fields};
            if (removedPeople.contains(fields['personId'])) {
              fields.remove('personId');
              fields.remove('person');
              if (fields.remove('birthdayGiftYear') != null) {
                fields.remove('occasionDate');
                fields.remove('occasion');
              }
            }
            if (removedOccasions.contains(fields['occasionId'])) {
              for (final key in [
                'occasionId',
                'occasion',
                'occasionDate',
                'occasionOccurrence',
              ]) {
                fields.remove(key);
              }
            }
            if (fields.length != row.fields.length) {
              await _storeRecord(kind, fields, id: row.id);
            }
          }
        }
      });
}
