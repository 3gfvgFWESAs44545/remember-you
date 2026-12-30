// Saves the painted icons as Android pictures, for phone reminders. Android
// can't draw them itself. Not part of the test suite: run it after changing an
// icon in tool/festive_drawings.py, with
//   flutter test tool/notification_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/app_look.dart';
import 'package:remember_you/app/festive_art.dart';
import 'package:remember_you/app/festive_drawings.dart';
import 'package:remember_you/app/palette.dart';
import 'package:remember_you/features/reminders/reminder_notifications.dart';

void main() {
  testWidgets('notification icons', (tester) async {
    final key = GlobalKey();
    for (final dark in [false, true]) {
      palette = buildPalette(dark: dark, accent: AccentColour.washi);
      final folder = Directory(
        'android/app/src/main/res/drawable${dark ? '-night' : ''}-nodpi',
      )..createSync(recursive: true);
      for (final icon in festiveIcons.keys) {
        await tester.pumpWidget(
          Center(
            child: RepaintBoundary(
              key: key,
              child: FestiveIconTile(
                icon,
                tint: FestiveLook.of(icon).tint,
                size: 64,
                still: true,
              ),
            ),
          ),
        );
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 3);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '${folder.path}/${reminderIconResource(icon)}.png',
          ).writeAsBytesSync(png!.buffer.asUint8List());
        });
      }
    }
  });
}
