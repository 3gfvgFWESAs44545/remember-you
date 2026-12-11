import 'package:flutter/widgets.dart';

/// What the bottom bar's + can add on the screen that's showing, such as a
/// gift for this occasion or a task on this person.
class QuickAddTarget {
  const QuickAddTarget({
    this.forName,
    this.primaryLabel,
    this.primaryLeading,
    this.onPrimary,
    this.onGift,
    this.onTask,
  });

  /// Shown as "For …" under the sheet's title.
  final String? forName;

  /// The screen's own thing, shown as the wide button at the bottom.
  final String? primaryLabel;
  final Widget? primaryLeading;
  final Future<void> Function()? onPrimary;

  /// Replace the usual gift and task actions with ones for this screen.
  final Future<void> Function()? onGift;
  final Future<void> Function()? onTask;
}

/// Screens register what the + can add while they're showing. The newest
/// registration is the screen on top, because pushed screens register after
/// the screens under them and unregister when they close.
abstract final class QuickAdd {
  static final _targets = <Object, QuickAddTarget Function()>{};

  static void register(Object owner, QuickAddTarget Function() target) {
    _targets.remove(owner);
    _targets[owner] = target;
  }

  static void unregister(Object owner) => _targets.remove(owner);

  /// What the + can add on the screen on top, if it said.
  static QuickAddTarget? get current =>
      _targets.isEmpty ? null : _targets.values.last();

  /// Forgets every screen, for when the section's screens are replaced.
  static void clear() => _targets.clear();
}
