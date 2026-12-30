import 'package:material_ui/material_ui.dart';

/// Goes around the pages inside another page's own navigator, such as the
/// ones above the bottom bar.
///
/// Menus and panels open over the whole screen, outside that navigator. On
/// Android the page inside would still take a swipe back for itself, and
/// close behind an open menu. This holds it until the menu has gone, so the
/// swipe closes the menu first.
class BackClosesMenusFirst extends StatelessWidget {
  const BackClosesMenusFirst({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Covered(
      covered: !(ModalRoute.isCurrentOf(context) ?? true),
      child: Theme(
        data: theme.copyWith(
          pageTransitionsTheme: PageTransitionsTheme(
            builders: {
              ...theme.pageTransitionsTheme.builders,
              TargetPlatform.android: const _HeldWhileCovered(),
            },
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Whether something is open over the whole page.
class _Covered extends InheritedWidget {
  const _Covered({required this.covered, required super.child});

  final bool covered;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Covered>()?.covered ?? false;

  @override
  bool updateShouldNotify(_Covered oldWidget) => covered != oldWidget.covered;
}

class _HeldWhileCovered extends PredictiveBackPageTransitionsBuilder {
  const _HeldWhileCovered();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => super.buildTransitions(
    route,
    context,
    animation,
    secondaryAnimation,
    Builder(
      builder: (context) =>
          PopScope(canPop: !_Covered.of(context), child: child),
    ),
  );
}
