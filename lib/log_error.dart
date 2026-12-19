import 'package:flutter/foundation.dart';

/// Records an error the app recovered from, so a problem someone reports
/// can be traced in the device log. It never interrupts the person.
void logError(Object error, StackTrace stack, [String? context]) {
  debugPrint(
    'Remember You${context == null ? '' : ' ($context)'}: $error\n$stack',
  );
}
