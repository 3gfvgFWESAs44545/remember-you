// Saves each list's painted icon as an Android picture, for "Add to home
// screen". Drawing them on the phone left some half drawn. Not part of the
// test suite: run it after changing one in tool/painted_drawings.py, with
//   flutter test tool/home_screen_icons_test.dart
// then raise DRAWN in ListActions.kt so icons already added change too.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/app/festive_art.dart';
import 'package:remember_you/app/painted_drawings.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/features/settings/more_page.dart';

const _size = 432.0;

/// What a launcher always shows of an icon this size.
const _shown = _size * 72 / 108;

void main() {
  testWidgets('home screen icons', (tester) async {
    for (final list in AppList.values) {
      final icon = paintedIcons[appListArt(list)]!;
      final recorder = ui.PictureRecorder();
      // The colour runs to the edges, because the launcher cuts its own shape.
      final canvas = ui.Canvas(recorder)
        ..drawColor(icon.tile, ui.BlendMode.src)
        ..translate((_size - _shown) / 2, (_size - _shown) / 2);
      FestivePainter(
        icon.drawing.on(dark: false),
        play: const AlwaysStoppedAnimation(0),
        unitsWide: icon.drawing.size.width,
      ).paint(canvas, const ui.Size.square(_shown));
      await tester.runAsync(() async {
        final image = await recorder.endRecording().toImage(
          _size.round(),
          _size.round(),
        );
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          'android/app/src/main/res/drawable-nodpi/${listIconResource(list)}.png',
        ).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
  });
}

/// Android's names can't have capitals: lifeAdmin is list_life_admin.
String listIconResource(AppList list) {
  final name = list.name.replaceAllMapped(
    RegExp('[A-Z]'),
    (capital) => '_${capital[0]!.toLowerCase()}',
  );
  return 'list_$name';
}
