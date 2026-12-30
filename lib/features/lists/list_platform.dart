import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../data/extra_tools.dart';
import '../../log_error.dart';

/// What a list asks Android for: its share sheet, printing and an icon on the
/// home screen.
abstract final class ListPlatform {
  static const channel = MethodChannel('remember_you/lists');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> share({required String title, required String text}) =>
      channel.invokeMethod<void>('share', {'title': title, 'text': text});

  static Future<void> printPage({required String name, required String html}) =>
      channel.invokeMethod<void>('print', {'name': name, 'html': html});

  /// Offers [list] to the home screen, which asks the person where it goes.
  /// False when their home screen doesn't take icons from apps.
  static Future<bool> addToHomeScreen(
    AppList list, {
    required Uint8List icon,
  }) async =>
      await channel.invokeMethod<bool>('pin', {
        'list': list.name,
        'label': list.label,
        'icon': icon,
      }) ??
      false;

  static final StreamController<AppList> _opened =
      StreamController<AppList>.broadcast(
        onListen: () => channel.setMethodCallHandler((call) async {
          if (call.method != 'open') return;
          if (_named(call.arguments) case final list?) _opened.add(list);
        }),
      );

  /// Lists opened from the home screen while the app was already running.
  static Stream<AppList> get opened => _opened.stream;

  /// The list whose home screen icon started the app, once per start.
  static Future<AppList?> launchedWith() async {
    if (!supported) return null;
    try {
      return _named(await channel.invokeMethod<String>('launchedWith'));
    } catch (error, stack) {
      logError(error, stack);
      return null;
    }
  }

  static AppList? _named(Object? name) =>
      AppList.values.where((list) => list.name == name).firstOrNull;
}
