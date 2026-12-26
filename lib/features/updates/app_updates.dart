import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../../app/project_links.dart';
import '../../data/app_database.dart';
import '../../log_error.dart';

/// Settings for this phone, kept with the personal workspace.
const updatesOnOpenKey = 'updatesCheckOnOpen';
const updatesIncludeDevKey = 'updatesIncludeDevBuilds';

/// A build on the project's Releases page.
typedef AppRelease = ({
  String version,
  Uri apk,
  int size,

  /// What the download has to match, from GitHub.
  String sha256,
});

/// Whether [version] is a dev build, such as `1.0.3-dev.5`.
bool isDevVersion(String version) => version.contains('-');

/// `1.0.3-dev.5` as people see it.
String versionLabel(String version) =>
    version.replaceFirst('-dev.', ' dev build ');

/// Whether [candidate] came out after [current]. A dev build comes before the
/// normal build with the same number: 1.0.3-dev.4, 1.0.3-dev.5, 1.0.3.
/// Anything that isn't a version of this app is never newer.
bool isNewerVersion(String candidate, String current) {
  final next = _parse(candidate);
  final now = _parse(current);
  if (next == null || now == null) return false;
  for (var i = 0; i < next.length; i++) {
    if (next[i] != now[i]) return next[i] > now[i];
  }
  return false;
}

List<int>? _parse(String version) {
  final match = RegExp(
    r'^(\d+)\.(\d+)\.(\d+)(?:-dev\.(\d+))?$',
  ).firstMatch(version.trim());
  if (match == null) return null;
  return [
    for (var i = 1; i <= 3; i++) int.parse(match[i]!),
    if (match[4] case final dev?) int.parse(dev) else 1 << 30,
  ];
}

/// Couldn't find out what the newest build is, in words for the person.
class UpdateCheckException implements Exception {
  const UpdateCheckException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Finds builds on GitHub and hands them to Android's installer.
class AppUpdater {
  AppUpdater({http.Client Function()? httpClient})
    : _httpClient = httpClient ?? http.Client.new;

  static const _channel = MethodChannel('remember_you/updates');
  final http.Client Function() _httpClient;

  /// Only Android installs builds from the Releases page.
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<String> installedVersion() async =>
      (await PackageInfo.fromPlatform()).version;

  /// The newest build, or null if there isn't one with a download. Normal
  /// builds only, unless [includeDev]; then the newest of either kind.
  Future<AppRelease?> newest({required bool includeDev}) async {
    final arm64 = await _isArm64();
    final client = _httpClient();
    try {
      final response = await client
          .get(
            releasesApi.replace(queryParameters: {'per_page': '30'}),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw UpdateCheckException(
          const {403, 429}.contains(response.statusCode)
              ? 'GitHub is busy. Try again later.'
              : 'Couldn’t find the download page on GitHub.',
        );
      }
      AppRelease? newest;
      for (final json in jsonDecode(response.body) as List) {
        final release = _release(json, includeDev: includeDev, arm64: arm64);
        if (release != null &&
            (newest == null ||
                isNewerVersion(release.version, newest.version))) {
          newest = release;
        }
      }
      return newest;
    } on UpdateCheckException {
      rethrow;
    } catch (error, stack) {
      logError(error, stack);
      throw const UpdateCheckException(
        'Couldn’t reach GitHub. Check your connection.',
      );
    } finally {
      client.close();
    }
  }

  static AppRelease? _release(
    Object? json, {
    required bool includeDev,
    required bool arm64,
  }) {
    if (json case {
      'tag_name': final String tag,
      'draft': false,
      'prerelease': final bool prerelease,
      'assets': final List<dynamic> assets,
    }) {
      final version = tag.startsWith('v') ? tag.substring(1) : tag;
      if (_parse(version) == null ||
          (!includeDev && (prerelease || isDevVersion(version)))) {
        return null;
      }
      final downloads = <String, AppRelease>{
        for (final asset in assets)
          if (asset
              case {
                'name': final String name,
                'state': 'uploaded',
                'size': final int size,
                'digest': final String digest,
                'browser_download_url': final String address,
              }
              when digest.startsWith('sha256:') &&
                  address.startsWith('$projectPage/releases/download/'))
            name: (
              version: version,
              apk: Uri.parse(address),
              size: size,
              sha256: digest.substring('sha256:'.length),
            ),
      };
      // The smaller download when this phone can use it.
      return (arm64 ? downloads['remember-you-$version-arm64.apk'] : null) ??
          downloads['remember-you-$version.apk'];
    }
    return null;
  }

  Future<bool> _isArm64() async {
    try {
      final abis = await _channel.invokeListMethod<String>('abis');
      return abis?.contains('arm64-v8a') ?? false;
    } catch (_) {
      // The larger download works on every phone.
      return false;
    }
  }

  /// Whether Android lets this app open the installer.
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  /// Opens the Android setting that lets this app open the installer.
  Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');

  /// Downloads [release], checks it, and opens Android's installer.
  /// [onProgress] goes from 0 to 1.
  Future<void> install(
    AppRelease release, {
    required ValueChanged<double> onProgress,
  }) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress') onProgress((call.arguments as int) / 100);
    });
    try {
      await _channel.invokeMethod<void>('install', {
        'url': '${release.apk}',
        'sha256': release.sha256,
        'size': release.size,
      });
    } finally {
      _channel.setMethodCallHandler(null);
    }
  }
}

/// Where an update has got to, shared by the Updates page and the prompt
/// shown when the app opens.
class AppUpdates extends ChangeNotifier {
  AppUpdates(this.settings, {AppUpdater? updater})
    : updater = updater ?? AppUpdater();

  final AppDatabase settings;
  final AppUpdater updater;

  /// The version on this phone, once known.
  String? installed;
  bool onOpen = true;
  bool includeDev = false;
  bool checking = false;

  /// Finished a check, so no [available] means up to date.
  bool checked = false;
  AppRelease? available;

  /// Why the last check or download didn't work, in words for the person.
  String? problem;

  /// How far a download has got, from 0 to 1. Null when there isn't one.
  double? progress;
  bool _closed = false;

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> load() async {
    onOpen = await settings.readSetting(updatesOnOpenKey) != 'no';
    includeDev = await settings.readSetting(updatesIncludeDevKey) == 'yes';
    installed ??= await updater.installedVersion();
    _changed();
  }

  Future<void> setOnOpen(bool value) async {
    onOpen = value;
    _changed();
    await settings.writeSetting(updatesOnOpenKey, value ? 'yes' : 'no');
  }

  Future<void> setIncludeDev(bool value) async {
    includeDev = value;
    _changed();
    await settings.writeSetting(updatesIncludeDevKey, value ? 'yes' : 'no');
    await check();
  }

  Future<void> check() async {
    if (progress != null) return;
    checking = true;
    checked = false;
    available = null;
    problem = null;
    _changed();
    final dev = includeDev;
    AppRelease? newest;
    String? trouble;
    try {
      installed ??= await updater.installedVersion();
      newest = await updater.newest(includeDev: dev);
    } on UpdateCheckException catch (error) {
      trouble = error.message;
    } catch (error, stack) {
      logError(error, stack);
      trouble = 'Couldn’t check for updates.';
    }
    // Dev builds were switched on or off meanwhile, and that check counts.
    if (dev != includeDev) return;
    if (newest != null && isNewerVersion(newest.version, installed!)) {
      available = newest;
    }
    problem = trouble;
    checked = trouble == null;
    checking = false;
    _changed();
  }

  Future<void> install() async {
    final release = available;
    if (release == null || progress != null) return;
    problem = null;
    try {
      if (!await updater.canInstall()) {
        problem =
            'Turn on Allow from this source for Remember You, then come back '
            'and tap Install again.';
        _changed();
        await updater.openInstallSettings();
        return;
      }
      progress = 0;
      _changed();
      await updater.install(
        release,
        onProgress: (value) {
          progress = value;
          _changed();
        },
      );
    } on PlatformException catch (error) {
      problem = switch (error.code) {
        'bad_checksum' =>
          'The download didn’t match the one on GitHub, so it wasn’t '
              'installed. Try again.',
        'download_failed' => 'The download didn’t finish. Try again.',
        _ => 'Couldn’t open the Android installer.',
      };
    } catch (error, stack) {
      logError(error, stack);
      problem = 'Couldn’t install the update.';
    } finally {
      progress = null;
      _changed();
    }
  }
}
