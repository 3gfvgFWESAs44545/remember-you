/// What each kind of record keeps, in one place.
///
/// Sync, backup and restore read these lists, so a new field only needs
/// adding here to be shared with a household and carried through a backup.
library;

enum RecordKind {
  people,
  occasions,
  gifts,

  /// Life Admin items.
  renewals,
  recommendations,
  tasks,

  /// Keep in touch, one record per person. Stays on this phone.
  catchUp,
  wishes,
}

/// A field that holds another record's local number.
typedef RecordLink = ({String field, RecordKind target});

/// The version of the data a household shares. A household's phones and its
/// shared data all have to be on the same one: see `HouseholdVersionException`.
///
/// Raise it by one whenever the shared data changes shape, such as a new kind
/// or field in [sharedRecordFields], or a new meaning for an existing field.
/// An older app would drop or misread what it doesn't know, so it's locked out
/// until it's updated. Leave it alone for changes that only affect how the app
/// looks or what it keeps on this phone, so nobody is locked out for those.
///
/// Version 1 is every build up to 1.0.3-dev.4. Those builds don't know about
/// versions, but refuse to sync with any number other than 1.
const householdDataVersion = 4;

/// Fields shared with the household, by record kind. A kind that isn't
/// listed stays on this phone. Fields that aren't listed stay on this phone
/// too, and survive another member's edits to the same record.
///
/// `personRef`, `withPersonRef` and `occasionRef` carry the household's own
/// id for a linked person or occasion, in place of this phone's `personId`,
/// `withPersonId` and `occasionId`.
const sharedRecordFields = <String, Set<String>>{
  'tasks': {
    'title',
    'date',
    'assignedTo',
    'complete',
    'completedAt',
    'notes',
    'repeat',
    'person',
    'personRef',
    'occasion',
  },
  'wishes': {'title', 'addedBy', 'visibility', 'link', 'notes'},
  'shopping': {'name', 'aisle', 'quantity', 'notes', 'checked'},
  'people': {
    'title',
    'date',
    'relationship',
    'group',
    'interests',
    'notes',
    'giftOccasions',
    'birthdayTaskYear',
    'birthdayTasks',
    'birthdayTaskHistory',
    'reminderStages',
    // Which household member they are, if any. See household_people.dart,
    // which also keeps a member's birthday plan off the shared data.
    'member',
  },
  'occasions': {
    'title',
    'date',
    'person',
    'personRef',
    'recurrence',
    'lead',
    'notes',
    'complete',
    'tasks',
    'planHistory',
    'occasionArt',
    'occasionOccurrence',
    'reminderStages',
    // Milestones, which are occasions about people. See milestones.dart.
    'milestone',
    'since',
    'phrase',
    'starter',
    'who',
    'withPerson',
    'withPersonRef',
    'tone',
  },
  'gifts': {
    'title',
    'person',
    'personRef',
    'occasion',
    'occasionRef',
    'occasionOccurrence',
    'occasionDate',
    'birthdayGiftYear',
    'cost',
    'status',
    'visibility',
    'shop',
    'link',
    'notes',
  },
  'renewals': {
    'title',
    'date',
    'recurrence',
    'lead',
    'provider',
    'cost',
    'reference',
    'link',
    'person',
    'personRef',
    'visibility',
    'notes',
    'complete',
    'history',
    'tasks',
    'stepLeads',
    'planHistory',
    'occasionOccurrence',
    'reminderStages',
  },
};

/// Kinds whose records are shared only when marked for the household.
const privateByDefaultKinds = {'gifts', 'renewals', 'wishes'};

/// Links shared with a household as `<name>Ref`, kept on the phone as
/// `<name>Id`, with the kind of record each points at. `<name>` itself holds
/// the linked record's title.
const sharedRecordRefs = {
  'person': RecordKind.people,
  'withPerson': RecordKind.people,
  'occasion': RecordKind.occasions,
};

/// Fields that point at another record by its local number. A restore that
/// renumbers records renumbers these too.
const recordLinks = <RecordLink>[
  (field: 'personId', target: RecordKind.people),
  (field: 'withPersonId', target: RecordKind.people),
  (field: 'occasionId', target: RecordKind.occasions),
  (field: 'recommendedById', target: RecordKind.people),
  (field: 'thankTaskId', target: RecordKind.tasks),
  (field: 'fromRecommendation', target: RecordKind.recommendations),
];

/// An automatic gift task's key starts with the person's local number:
/// `12:birthday:2027-03-04`.
String? renumberAutoGiftKey(String key, int Function(int id) renumber) {
  final split = key.indexOf(':');
  final id = split < 0 ? null : int.tryParse(key.substring(0, split));
  return id == null ? null : '${renumber(id)}${key.substring(split)}';
}
