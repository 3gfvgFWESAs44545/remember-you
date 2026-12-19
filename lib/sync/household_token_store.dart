import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps a household's GitHub access token on this device, so sync doesn't
/// ask for it every time. Tokens are encrypted by the phone's keystore, and
/// are never synced or put in backups.
abstract class HouseholdTokenStore {
  static HouseholdTokenStore instance = SecureHouseholdTokenStore();

  Future<String?> read(String repository);
  Future<void> write(String repository, String token);
  Future<void> delete(String repository);

  static String keyFor(String repository) =>
      'household-token:${repository.trim().toLowerCase()}';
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
}
