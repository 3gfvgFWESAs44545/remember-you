import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/project_links.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/updates/app_updates.dart';
import 'package:remember_you/features/updates/update_prompt.dart';
import 'package:remember_you/features/updates/updates_page.dart';

const _channel = MethodChannel('remember_you/updates');

Map<String, Object?> _asset(String version, String name, {String? address}) => {
  'name': name,
  'state': 'uploaded',
  'size': 1000,
  'digest': 'sha256:digest-of-$name',
  'browser_download_url':
      address ?? '$projectPage/releases/download/v$version/$name',
};

Map<String, Object?> _release(
  String version, {
  bool? prerelease,
  bool arm64 = false,
  String? address,
}) => {
  'tag_name': 'v$version',
  'draft': false,
  'prerelease': prerelease ?? isDevVersion(version),
  'assets': [
    if (arm64) _asset(version, 'remember-you-$version-arm64.apk'),
    _asset(version, 'remember-you-$version.apk', address: address),
  ],
};

/// What GitHub answers with.
var _status = 200;

class _Updater extends AppUpdater {
  _Updater(this.installed, List<Object?> releases)
    : super(
        httpClient: () => MockClient((request) async {
          expect(request.url.host, 'api.github.com');
          expect(request.headers.keys, isNot(contains('authorization')));
          return http.Response(jsonEncode(releases), _status);
        }),
      );

  final String installed;

  @override
  Future<String> installedVersion() async => installed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final installs = <Map<Object?, Object?>>[];
  var allowed = true;
  var openedSettings = 0;
  String? failure;

  setUp(() {
    installs.clear();
    _status = 200;
    allowed = true;
    openedSettings = 0;
    failure = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          switch (call.method) {
            case 'abis':
              return ['arm64-v8a', 'armeabi-v7a'];
            case 'canInstall':
              return allowed;
            case 'openInstallSettings':
              openedSettings++;
            case 'install':
              installs.add(call.arguments as Map);
              if (failure case final code?) throw PlatformException(code: code);
          }
          return null;
        });
  });

  test('dev builds come before the normal build with the same number', () {
    final inOrder = [
      '1.0.2-dev.17',
      '1.0.2',
      '1.0.3-dev.4',
      '1.0.3-dev.5',
      '1.0.3-dev.10',
      '1.0.3',
      '1.0.10',
      '1.1.0-dev.1',
      '2.0.0',
    ];
    for (var i = 0; i < inOrder.length; i++) {
      for (var j = 0; j < inOrder.length; j++) {
        expect(
          isNewerVersion(inOrder[i], inOrder[j]),
          i > j,
          reason: '${inOrder[i]} after ${inOrder[j]}',
        );
      }
    }
    expect(isNewerVersion('nightly', '1.0.0'), isFalse);
    expect(isNewerVersion('9.0.0-beta.1', '1.0.0'), isFalse);
  });

  test('dev builds are left out unless they’re asked for', () async {
    final updater = _Updater('1.0.2', [
      _release('1.0.4-dev.1'),
      _release('1.0.3', arm64: true),
      _release('1.0.2'),
      // Marked wrongly on GitHub, but still a dev build.
      _release('1.0.5-dev.1', prerelease: false),
      {'unexpected': true},
    ]);
    final normal = (await updater.newest(includeDev: false))!;
    expect(normal.version, '1.0.3');
    expect(normal.apk.path, endsWith('/v1.0.3/remember-you-1.0.3-arm64.apk'));
    expect(normal.sha256, 'digest-of-remember-you-1.0.3-arm64.apk');
    final dev = (await updater.newest(includeDev: true))!;
    expect(dev.version, '1.0.5-dev.1');
    expect(dev.apk.path, endsWith('/remember-you-1.0.5-dev.1.apk'));
  });

  test('only downloads from the project’s own releases count', () async {
    final updater = _Updater('1.0.2', [
      _release('1.0.3', address: 'https://example.com/remember-you-1.0.3.apk'),
    ]);
    expect(await updater.newest(includeDev: false), isNull);
  });

  Future<AppDatabase> settings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    return database;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 3)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(MaterialApp(theme: rememberYouTheme(), home: home));
    await settle(tester);
  }

  testWidgets('Updates opts in to dev builds and installs one', (tester) async {
    final database = await settings(tester);
    await open(
      tester,
      UpdatesPage(
        settings: database,
        updater: _Updater('1.0.3-dev.5', [
          _release('1.0.3-dev.6'),
          _release('1.0.2'),
        ]),
      ),
    );
    expect(find.text('Remember You 1.0.3 dev build 5'), findsOneWidget);
    expect(find.textContaining('You’re on a dev build'), findsOneWidget);
    expect(find.text('Install'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('updates-include-dev')));
    await settle(tester);
    expect(
      await tester.runAsync(() => database.readSetting(updatesIncludeDevKey)),
      'yes',
    );
    expect(find.text('1.0.3 dev build 6 is ready to install.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('install-update')));
    await settle(tester);
    expect(installs.single['url'], endsWith('remember-you-1.0.3-dev.6.apk'));
    expect(installs.single['sha256'], 'digest-of-remember-you-1.0.3-dev.6.apk');
  });

  testWidgets('Android has to allow installs first', (tester) async {
    allowed = false;
    await open(
      tester,
      UpdatesPage(
        settings: await settings(tester),
        updater: _Updater('1.0.2', [_release('1.0.3')]),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('install-update')));
    await settle(tester);
    expect(openedSettings, 1);
    expect(installs, isEmpty);
    expect(find.textContaining('Allow from this source'), findsOneWidget);
  });

  testWidgets('a download that doesn’t match is explained', (tester) async {
    failure = 'bad_checksum';
    await open(
      tester,
      UpdatesPage(
        settings: await settings(tester),
        updater: _Updater('1.0.2', [_release('1.0.3')]),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('install-update')));
    await settle(tester);
    expect(find.textContaining('didn’t match'), findsOneWidget);
    expect(find.text('Install'), findsOneWidget);
  });

  testWidgets('a check that fails says so', (tester) async {
    _status = 404;
    await open(
      tester,
      UpdatesPage(
        settings: await settings(tester),
        updater: _Updater('1.0.2', const []),
      ),
    );
    expect(find.textContaining('Couldn’t find the download page'), findsOne);
    expect(find.textContaining('latest version'), findsNothing);
  });

  testWidgets('opening the app offers a new build once', (tester) async {
    await open(
      tester,
      UpdatePrompt(
        settings: await settings(tester),
        updater: _Updater('1.0.2', [
          _release('1.0.4-dev.1'),
          _release('1.0.3'),
        ]),
        child: const Text('Home'),
      ),
    );
    expect(find.text('Update available'), findsOneWidget);
    expect(find.textContaining('Remember You 1.0.3 is out'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await settle(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.text('Update available'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a failed check is tried again on coming back', (tester) async {
    _status = 500;
    await open(
      tester,
      UpdatePrompt(
        settings: await settings(tester),
        updater: _Updater('1.0.2', [_release('1.0.3')]),
        child: const Text('Home'),
      ),
    );
    expect(find.text('Update available'), findsNothing);
    _status = 200;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.text('Update available'), findsOneWidget);
  });

  testWidgets('checking when the app opens can be turned off', (tester) async {
    final database = await settings(tester);
    await tester.runAsync(() => database.writeSetting(updatesOnOpenKey, 'no'));
    await open(
      tester,
      UpdatePrompt(
        settings: database,
        updater: _Updater('1.0.2', [_release('1.0.3')]),
        child: const Text('Home'),
      ),
    );
    expect(find.text('Update available'), findsNothing);
  });
}
