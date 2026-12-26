import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/record_fields.dart';

/// A regular household record or a deletion marker. IDs must be globally
/// unique. The revision is a logical clock, so device clocks need not agree.
class SharedEntry {
  const SharedEntry({
    required this.id,
    required this.kind,
    required this.revision,
    required this.actor,
    required this.fields,
    this.generation = 0,
  });

  final String id;
  final String kind;
  final int revision;
  final String actor;
  final Map<String, String>? fields;
  final int generation;
  bool get isOptionalList => kind == 'tasks' || kind == 'wishes';

  bool get canShare {
    final allowed = sharedRecordFields[kind];
    final values = fields;
    if (allowed == null) return false;
    if (values == null) return true;
    if (privateByDefaultKinds.contains(kind) &&
        values['visibility'] != 'Household') {
      return false;
    }
    return true;
  }

  Map<String, Object?> toJson() {
    if (!canShare) {
      throw StateError('Private records cannot be serialized for sync.');
    }
    return {
      'id': id,
      'kind': kind,
      'revision': revision,
      'actor': actor,
      if (kind == 'shopping' && generation > 0) 'generation': generation,
      'fields': fields == null
          ? null
          : {
              for (final key in sharedRecordFields[kind]!)
                if (fields!.containsKey(key)) key: fields![key],
            },
    };
  }

  factory SharedEntry.fromJson(Map<String, dynamic> json) {
    final values = json['fields'];
    final kind = json['kind'] as String;
    final allowed = sharedRecordFields[kind];
    if (allowed == null) {
      throw const FormatException('Unknown household record.');
    }
    final entry = SharedEntry(
      id: json['id'] as String,
      kind: kind,
      revision: json['revision'] as int,
      actor: json['actor'] as String,
      generation: kind == 'shopping' ? (json['generation'] as int? ?? 0) : 0,
      fields: values == null
          ? null
          : {
              for (final field in Map<String, String>.from(
                values as Map,
              ).entries)
                if (allowed.contains(field.key)) field.key: field.value,
            },
    );
    if (!entry.canShare ||
        entry.id.isEmpty ||
        entry.actor.isEmpty ||
        entry.generation < 0 ||
        entry.revision < 1) {
      throw const FormatException('Invalid household record.');
    }
    return entry;
  }
}

/// Merge entries independently. Both devices choose the same winner for a
/// concurrent edit, including when one of the edits deletes the record.
List<SharedEntry> mergeHouseholdEntries(
  Iterable<SharedEntry> local,
  Iterable<SharedEntry> remote,
) {
  final entries = <String, SharedEntry>{};
  for (final entry in [...local, ...remote]) {
    if (!entry.canShare) continue;
    final previous = entries[entry.id];
    if (previous != null && previous.kind != entry.kind) {
      throw const FormatException('Conflicting household record types.');
    }
    // Planning records get a new ID when shared again after deletion or a
    // change to private. Updates to the old ID must never revive that entry.
    if (previous != null &&
        entry.kind != 'shopping' &&
        (entry.fields == null) != (previous.fields == null)) {
      if (entry.fields == null) entries[entry.id] = entry;
      continue;
    }
    if (previous == null ||
        entry.generation > previous.generation ||
        (entry.generation == previous.generation &&
            (entry.revision > previous.revision ||
                (entry.revision == previous.revision &&
                    entry.actor.compareTo(previous.actor) > 0)))) {
      entries[entry.id] = entry;
    }
  }
  return entries.values.toList()..sort((a, b) => a.id.compareTo(b.id));
}

class HouseholdSyncException implements Exception {
  const HouseholdSyncException(this.message, {this.accessDenied = false});
  final String message;

  /// GitHub turned the token away, so a saved token should be replaced.
  final bool accessDenied;

  @override
  String toString() => message;
}

/// This phone and the household's shared data are on different versions, so
/// nothing was read from or written to the shared data.
class HouseholdVersionException extends HouseholdSyncException {
  const HouseholdVersionException(this.householdVersion)
    : super(
        householdVersion > householdDataVersion
            ? 'Your household uses a newer version of Remember You. Update '
                  'the app on this phone to carry on.'
            : 'This phone has a newer version of Remember You than your '
                  'household. Ask the household’s owner to update.',
      );

  /// The [householdDataVersion] of the shared data.
  final int householdVersion;
}

/// The data version and app version someone last opened the household with.
typedef MemberVersion = ({int data, String app});

/// What each member's phone last reported, by name, and the owner's name once
/// it's known.
typedef HouseholdVersions = ({
  String? owner,
  Map<String, MemberVersion> members,
});

typedef HouseholdMember = ({String login, String? role});

class GitHubHouseholdSync {
  GitHubHouseholdSync({required http.Client client}) : _client = client;

  final http.Client _client;
  static const _path = 'remember-you-household.json';
  static const _membersPath = 'remember-you-members.json';
  // Kept apart from the shared data, so a phone that's locked out can still
  // say which version it has.
  static const _versionsPath = 'remember-you-versions.json';
  // The app's own repository, which is public. GitHub keeps this ID when it's
  // renamed.
  static const _developmentRepositoryId = 1464170095;
  static const _timeout = Duration(seconds: 20);
  static const _maxSnapshotBytes = 700000;
  static int _readSequence = 0;
  static final _owner = RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{0,38}$');
  static final _repo = RegExp(r'^[A-Za-z0-9_.-]{1,100}$');

  static bool validRepository(String repository) {
    final parts = repository.trim().split('/');
    return parts.length == 2 &&
        _owner.hasMatch(parts.first) &&
        _repo.hasMatch(parts.last) &&
        !{'.', '..', 'remember-you'}.contains(parts.last.toLowerCase());
  }

  static String? repositoryFromAddress(String address) {
    final value = address.trim();
    if (validRepository(value)) return value.toLowerCase();
    final url = Uri.tryParse(value);
    if (url == null ||
        url.scheme != 'https' ||
        url.host != 'github.com' ||
        url.userInfo.isNotEmpty ||
        url.port != 443) {
      return null;
    }
    final segments = url.pathSegments.toList();
    if (segments.isNotEmpty && segments.last.isEmpty) segments.removeLast();
    if (segments.length != 2 &&
        !(segments.length == 3 && segments.last == 'invitations')) {
      return null;
    }
    if (segments.take(2).any((segment) => segment.contains('/'))) return null;
    final repository = segments.take(2).join('/');
    return validRepository(repository) ? repository.toLowerCase() : null;
  }

  Map<String, String> _headers(String token) => {
    'Accept': 'application/vnd.github+json',
    'Authorization': 'Bearer ${token.trim()}',
    'Content-Type': 'application/json',
    'X-GitHub-Api-Version': '2022-11-28',
  };

  Future<({String path, Map<String, String> headers})> _privateRepository(
    String repository,
    String token,
  ) async {
    final parts = repository.trim().split('/');
    if (!validRepository(repository)) {
      throw const HouseholdSyncException(
        'Enter the owner and name of a separate household data repository.',
      );
    }
    if (token.trim().isEmpty) {
      throw const HouseholdSyncException(
        'Enter a GitHub access token for this household repository.',
      );
    }
    final headers = _headers(token);
    final prefix = '/repos/${parts.first}/${parts.last}';
    final metadata = await _readFresh(prefix, headers);
    if (metadata.statusCode != 200) {
      throw HouseholdSyncException(
        'GitHub could not open the household repository. Check access and the repository name.',
        accessDenied: const {401, 403, 404}.contains(metadata.statusCode),
      );
    }
    final repo = _object(metadata.body);
    if (repo['id'] == _developmentRepositoryId) {
      throw const HouseholdSyncException(
        'Choose a separate private repository for household data. This repository holds the app source code.',
      );
    }
    if (repo['private'] != true || repo['archived'] == true) {
      throw const HouseholdSyncException(
        'Household sync requires a private, active GitHub repository.',
      );
    }
    return (path: prefix, headers: headers);
  }

  Future<List<HouseholdMember>> listMembers({
    required String repository,
    required String token,
  }) async {
    final target = await _privateRepository(repository, token);
    final members = <String, HouseholdMember>{};
    const pageSize = 100;
    for (var page = 1; ; page++) {
      final response = await _request(
        'GET',
        '${target.path}/collaborators',
        target.headers,
        query: {'per_page': '$pageSize', 'page': '$page'},
      );
      if (response.statusCode != 200) {
        throw const HouseholdSyncException(
          'GitHub could not list members. Check that this account can write to the repository.',
        );
      }
      final entries = jsonDecode(response.body);
      if (entries is! List) {
        throw const FormatException('Invalid GitHub member list.');
      }
      for (final entry in entries) {
        if (entry case {'login': final String login} when login.isNotEmpty) {
          final role = entry['role_name'];
          members[login] = (login: login, role: role is String ? role : null);
        } else {
          throw const FormatException('Invalid GitHub member.');
        }
      }
      if (entries.length < pageSize) break;
    }
    return members.values.toList()..sort(
      (left, right) =>
          left.login.toLowerCase().compareTo(right.login.toLowerCase()),
    );
  }

  /// Merges [local] with the household's shared data and saves the result.
  ///
  /// Throws a [HouseholdVersionException], leaving the shared data alone, when
  /// it's on a newer [householdDataVersion] than this app. When it's on an
  /// older one, only the household's owner moves it up, so [mayRaiseVersion]
  /// is asked first. Anyone else gets the same exception.
  Future<List<SharedEntry>> sync({
    required String repository,
    required String token,
    required Iterable<SharedEntry> local,
    bool includeOptionalLists = false,
    Future<bool> Function()? mayRaiseVersion,
  }) async {
    final target = await _privateRepository(repository, token);
    final optional = local.where((entry) => entry.isOptionalList).toList();
    final core = await _syncFile(
      '${target.path}/contents/$_path',
      target.headers,
      local.where((entry) => !entry.isOptionalList),
      optionalFile: false,
      mayRaiseVersion: mayRaiseVersion,
    );
    if (!includeOptionalLists && optional.isEmpty) return core;
    final lists = await _syncFile(
      '${target.path}/contents/remember-you-optional-lists.json',
      target.headers,
      optional,
      optionalFile: true,
      // The main file is on this version by now, so this one follows it.
      mayRaiseVersion: () async => true,
    );
    return [...core, ...lists];
  }

  /// Checks that [token] can open the private household [repository], and
  /// that the repository is ready to save to. GitHub can't save files into a
  /// repository with no commits, so an empty one gets a README first.
  Future<void> checkAccess({
    required String repository,
    required String token,
  }) async {
    final target = await _privateRepository(repository, token);
    final commits = await _request(
      'GET',
      '${target.path}/commits',
      target.headers,
      query: {'per_page': '1'},
    );
    if (commits.statusCode != 409) return;
    final readme = await _request(
      'PUT',
      '${target.path}/contents/README.md',
      target.headers,
      body: {
        'message': 'Start the Remember You household',
        'content': base64.encode(
          utf8.encode(
            '# Remember You household\n\n'
            'Shared plans and lists for Remember You. Keep this repository '
            'private.\n',
          ),
        ),
      },
    );
    if (readme.statusCode != 200 && readme.statusCode != 201) {
      throw const HouseholdSyncException(emptyRepositoryMessage);
    }
  }

  static const emptyRepositoryMessage =
      'This repository is empty, and GitHub can’t save to an empty '
      'repository. Open it on GitHub, tap Add a README, then Commit changes, '
      'and try again.';

  /// Adds [name] to the household's member list in the repository and
  /// returns everyone on it. People who joined with a household code share a
  /// token, so this list is how the household knows who they are.
  Future<List<String>> syncMemberNames({
    required String repository,
    required String token,
    required String name,
  }) async {
    final target = await _privateRepository(repository, token);
    final path = '${target.path}/contents/$_membersPath';
    for (var attempt = 0; attempt < 3; attempt++) {
      final (:sha, :data) = await _readMemberFile(path, target.headers);
      var names = _memberNames(data);
      final known = {for (final member in names) member.toLowerCase()};
      if (known.contains(name.trim().toLowerCase())) return names;
      names = [...names, name.trim()];
      final write = await _request(
        'PUT',
        path,
        target.headers,
        body: {
          'message': 'Add ${name.trim()} to the Remember You household',
          'content': base64.encode(
            utf8.encode(jsonEncode({'version': 1, 'members': names})),
          ),
          'sha': ?sha,
        },
      );
      if (write.statusCode == 200 || write.statusCode == 201) return names;
      if (write.statusCode != 409 && write.statusCode != 422) break;
    }
    throw const HouseholdSyncException(
      'Could not save the household members to GitHub.',
    );
  }

  static List<String> _memberNames(Map<String, dynamic> file) => [
    for (final member in file['members'] as List? ?? const [])
      if (member is String && member.trim().isNotEmpty) member.trim(),
  ];

  Future<({String? sha, Map<String, dynamic> data})> _readMemberFile(
    String path,
    Map<String, String> headers,
  ) async {
    final read = await _readFresh(path, headers);
    // 409: the repository has no commits yet, so there's no file either.
    if (read.statusCode == 404 || read.statusCode == 409) {
      return (sha: null, data: const <String, dynamic>{});
    }
    if (read.statusCode != 200) {
      throw const HouseholdSyncException(
        'Could not read the household members from GitHub.',
      );
    }
    final file = _object(read.body);
    return (
      sha: file['sha'] as String?,
      data: _object(
        utf8.decode(
          base64.decode(
            (file['content'] as String).replaceAll(RegExp(r'\s'), ''),
          ),
        ),
      ),
    );
  }

  static HouseholdVersions _versionsFrom(Map<String, dynamic> file) {
    final owner = file['owner'];
    final members = file['members'];
    return (
      owner: owner is String && owner.trim().isNotEmpty ? owner.trim() : null,
      members: {
        if (members is Map)
          for (final MapEntry(:key, :value) in members.entries)
            if ((key, value) case (
              final String name,
              {'data': final int data, 'app': final String app},
            ))
              name: (data: data, app: app),
      },
    );
  }

  /// The version each member's phone last reported.
  Future<HouseholdVersions> readVersions({
    required String repository,
    required String token,
  }) async {
    final target = await _privateRepository(repository, token);
    final file = await _readMemberFile(
      '${target.path}/contents/$_versionsPath',
      target.headers,
    );
    return _versionsFrom(file.data);
  }

  /// Records that [name] opened the household with this app, so everyone can
  /// see who still needs to update, and returns what everyone reported. Saves
  /// nothing when nothing changed.
  ///
  /// [name] is recorded as the owner when nobody is yet and [ownsHousehold]
  /// says so, or straight away with [claimOwner].
  Future<HouseholdVersions> reportVersion({
    required String repository,
    required String token,
    required String name,
    required String appVersion,
    required Future<bool> Function() ownsHousehold,
    bool claimOwner = false,
  }) async {
    final target = await _privateRepository(repository, token);
    final path = '${target.path}/contents/$_versionsPath';
    for (var attempt = 0; attempt < 3; attempt++) {
      final (:sha, :data) = await _readMemberFile(path, target.headers);
      final known = _versionsFrom(data);
      final owner = claimOwner
          ? name
          : known.owner ?? (await ownsHousehold() ? name : null);
      final mine = (data: householdDataVersion, app: appVersion);
      final key = known.members.keys.firstWhere(
        (member) => sameMember(member, name),
        orElse: () => name,
      );
      if (known.members[key] == mine && known.owner == owner) return known;
      final members = data['members'];
      final next = {
        ...data,
        'version': 1,
        'owner': ?owner,
        'members': {
          if (members is Map) ...members,
          key: {'data': mine.data, 'app': mine.app},
        },
      };
      final write = await _request(
        'PUT',
        path,
        target.headers,
        body: {
          'message': 'Note the app version $name uses',
          'content': base64.encode(utf8.encode(jsonEncode(next))),
          'sha': ?sha,
        },
      );
      if (write.statusCode == 200 || write.statusCode == 201) {
        return _versionsFrom(next);
      }
      if (write.statusCode != 409 && write.statusCode != 422) break;
    }
    throw const HouseholdSyncException(
      'Could not save this phone’s app version to GitHub.',
    );
  }

  /// Whether [name] owns the household, or null when nothing says who does.
  ///
  /// The owner's name is recorded from version 2 on. Before that, someone
  /// using their own GitHub account ([usesGitHubLogin]) owns it when the
  /// repository is theirs. People with a household code share the owner's
  /// token, but the owner was first onto the member list.
  Future<bool?> isOwner({
    required String repository,
    required String token,
    required String name,
    required bool usesGitHubLogin,
  }) async {
    if (usesGitHubLogin && sameMember(name, repository.split('/').first)) {
      return true;
    }
    final versions = await readVersions(repository: repository, token: token);
    if (versions.owner case final owner?) return sameMember(owner, name);
    final path = '/repos/${repository.trim()}/contents/$_membersPath';
    final file = await _readMemberFile(path, _headers(token));
    final first = _memberNames(file.data).firstOrNull;
    return first == null ? null : sameMember(first, name);
  }

  /// Member names and GitHub logins ignore capitals and spaces at the ends.
  static bool sameMember(String left, String right) =>
      left.trim().toLowerCase() == right.trim().toLowerCase();

  Future<String> authenticatedLogin(String token) async {
    final response = await _readFresh('/user', _headers(token));
    if (response.statusCode == 200) {
      final login = _object(response.body)['login'];
      if (login is String && _owner.hasMatch(login)) return login;
    }
    throw const HouseholdSyncException(
      'Could not identify this GitHub account.',
    );
  }

  Future<List<SharedEntry>> _syncFile(
    String path,
    Map<String, String> headers,
    Iterable<SharedEntry> local, {
    required bool optionalFile,
    Future<bool> Function()? mayRaiseVersion,
  }) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      final read = await _readFresh(path, headers);
      final List<SharedEntry> remote;
      var version = householdDataVersion;
      String? sha;
      // 409: the repository has no commits yet, so there's no file either.
      if (read.statusCode == 404 || read.statusCode == 409) {
        remote = const [];
      } else if (read.statusCode == 200) {
        final file = _object(read.body);
        sha = file['sha'] as String;
        if (file['encoding'] != 'base64') {
          throw const HouseholdSyncException(
            'The household data file is too large or in an unsupported format.',
          );
        }
        final decoded = utf8.decode(
          base64.decode(
            (file['content'] as String).replaceAll(RegExp(r'\s'), ''),
          ),
        );
        final snapshot = _object(decoded);
        final saved = snapshot['version'];
        if (saved is! int || saved < 1) {
          throw const HouseholdSyncException(
            'This household uses a different data format.',
          );
        }
        // Checked on every attempt and before anything is read: GitHub turns
        // away a save when the file has changed since, so nobody can write
        // over data that moved up a version in the meantime.
        if (saved > householdDataVersion ||
            (saved < householdDataVersion &&
                !(await mayRaiseVersion?.call() ?? false))) {
          throw HouseholdVersionException(saved);
        }
        version = saved;
        remote = [
          for (final entry in snapshot['entries'] as List)
            SharedEntry.fromJson(Map<String, dynamic>.from(entry as Map)),
        ];
        if (remote.any((entry) => entry.isOptionalList != optionalFile)) {
          throw const HouseholdSyncException(
            'A household record is in the wrong sync file.',
          );
        }
      } else {
        throw const HouseholdSyncException(
          'Could not read the household data from GitHub.',
        );
      }

      final merged = mergeHouseholdEntries(local, remote);
      if (optionalFile && sha == null && merged.isEmpty) return merged;
      final content = _encode(merged);
      if (sha != null &&
          version == householdDataVersion &&
          content == _encode(mergeHouseholdEntries(const [], remote))) {
        return merged;
      }
      final bytes = utf8.encode(content);
      if (bytes.length > _maxSnapshotBytes) {
        throw const HouseholdSyncException(
          'The household has reached the current sync size limit.',
        );
      }
      final write = await _request(
        'PUT',
        path,
        headers,
        body: {
          'message': 'Synchronise Remember You household data',
          'content': base64.encode(bytes),
          'sha': ?sha,
        },
      );
      if (write.statusCode == 200 || write.statusCode == 201) return merged;
      if (write.statusCode != 409 && write.statusCode != 422) {
        throw HouseholdSyncException(
          'GitHub could not save the update. Check that the token can write repository contents.',
          accessDenied: const {401, 403, 404}.contains(write.statusCode),
        );
      }
    }
    throw const HouseholdSyncException(emptyRepositoryMessage);
  }

  String _encode(List<SharedEntry> entries) => jsonEncode({
    'version': householdDataVersion,
    'entries': entries.map((entry) => entry.toJson()).toList(),
  });

  Map<String, dynamic> _object(String value) =>
      Map<String, dynamic>.from(jsonDecode(value) as Map);

  Future<http.Response> _readFresh(String path, Map<String, String> headers) =>
      _request(
        'GET',
        path,
        headers,
        // The browser can otherwise reuse a fresh response after a partner
        // syncs or the owner changes the repository's visibility.
        query: {
          '_': '${DateTime.now().microsecondsSinceEpoch}-${_readSequence++}',
        },
      );

  Future<http.Response> _request(
    String method,
    String path,
    Map<String, String> headers, {
    Map<String, Object>? body,
    Map<String, String>? query,
  }) async {
    final request =
        http.Request(method, Uri.https('api.github.com', path, query))
          ..followRedirects = false
          ..headers.addAll(headers);
    if (body != null) request.body = jsonEncode(body);
    try {
      return await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } on Exception {
      throw const HouseholdSyncException(
        'Could not reach GitHub. Your offline changes are still on this device.',
      );
    }
  }
}
