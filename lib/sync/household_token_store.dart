import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps a household's GitHub access token on this device, so sync doesn't
/// ask for it every time. Tokens are encrypted by the phone's keystore, and
/// are never synced or put in backups.
abstract class HouseholdTokenStore {
  static HouseholdTokenStore instance = SecureHouseholdTokenStore();

  Future<String?> read(String repository);
  Future<void> write(String repository, String token);

  /// Forgets the token. The member name stays, for the next household code.
  Future<void> delete(String repository);

  /// The name someone chose when they joined with a household code. They
  /// share the owner's token, so GitHub can't tell them apart.
  Future<String?> readMemberName(String repository);
  Future<void> writeMemberName(String repository, String name);

  /// Whether the household was started on this phone, or someone said here
  /// that they own it. Only the owner moves its shared data up a version.
  Future<bool> readOwner(String repository);
  Future<void> writeOwner(String repository);

  static String keyFor(String repository) =>
      'household-token:${repository.trim().toLowerCase()}';

  static String nameKeyFor(String repository) =>
      'household-member:${repository.trim().toLowerCase()}';

  static String ownerKeyFor(String repository) =>
      'household-owner:${repository.trim().toLowerCase()}';
}

class SecureHouseholdTokenStore implements HouseholdTokenStore {
  SecureHouseholdTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String repository) async {
    try {
      final token = await _storage.read(
        key: HouseholdTokenStore.keyFor(repository),
      );
      return token == null || token.trim().isEmpty ? null : token;
    } catch (_) {
      // An unreadable keystore entry is treated as no saved token.
      return null;
    }
  }

  @override
  Future<void> write(String repository, String token) => _storage.write(
    key: HouseholdTokenStore.keyFor(repository),
    value: token.trim(),
  );

  @override
  Future<void> delete(String repository) =>
      _storage.delete(key: HouseholdTokenStore.keyFor(repository));

  @override
  Future<String?> readMemberName(String repository) async {
    try {
      final name = await _storage.read(
        key: HouseholdTokenStore.nameKeyFor(repository),
      );
      return name == null || name.trim().isEmpty ? null : name.trim();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeMemberName(String repository, String name) =>
      _storage.write(
        key: HouseholdTokenStore.nameKeyFor(repository),
        value: name.trim(),
      );

  @override
  Future<bool> readOwner(String repository) async {
    try {
      return await _storage.read(
            key: HouseholdTokenStore.ownerKeyFor(repository),
          ) ==
          'yes';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> writeOwner(String repository) => _storage.write(
    key: HouseholdTokenStore.ownerKeyFor(repository),
    value: 'yes',
  );
}

/// For tests and platforms without secure storage.
class MemoryHouseholdTokenStore implements HouseholdTokenStore {
  final tokens = <String, String>{};

  @override
  Future<String?> read(String repository) async =>
      tokens[HouseholdTokenStore.keyFor(repository)];

  @override
  Future<void> write(String repository, String token) async =>
      tokens[HouseholdTokenStore.keyFor(repository)] = token.trim();

  @override
  Future<void> delete(String repository) async =>
      tokens.remove(HouseholdTokenStore.keyFor(repository));

  @override
  Future<String?> readMemberName(String repository) async =>
      tokens[HouseholdTokenStore.nameKeyFor(repository)];

  @override
  Future<void> writeMemberName(String repository, String name) async =>
      tokens[HouseholdTokenStore.nameKeyFor(repository)] = name.trim();

  @override
  Future<bool> readOwner(String repository) async =>
      tokens[HouseholdTokenStore.ownerKeyFor(repository)] == 'yes';

  @override
  Future<void> writeOwner(String repository) async =>
      tokens[HouseholdTokenStore.ownerKeyFor(repository)] = 'yes';
}
