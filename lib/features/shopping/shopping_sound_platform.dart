import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('remember_you/shopping_sounds');

Future<void> playShoppingSound(String effect) async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await _channel.invokeMethod<void>('play', effect);
  } on MissingPluginException {
    // The shopping action is already saved.
  } on PlatformException {
    // Audio is optional if the device cannot play this effect.
  }
}
