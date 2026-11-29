import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

Future<void> playShoppingSound(String effect) async {
  final audio = web.HTMLAudioElement()
    ..src = ui_web.assetManager.getAssetUrl('assets/sounds/$effect.wav');
  try {
    await audio.play().toDart;
  } on Object {
    // The browser may block audio. The shopping action is already saved.
  }
}
