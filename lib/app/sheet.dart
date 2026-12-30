import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'palette.dart';

Color _towardsInk(Color colour, double amount) =>
    Color.lerp(colour, ink, amount)!;

/// A pull-up menu or panel. On the dark shades it's lighter than the page,
/// because the dimmed page behind would otherwise be the same colour.
Color get sheetColour => switch (palette) {
  Palette(dark: false) => paper,
  Palette(black: true) => _towardsInk(porcelain, .03),
  _ => porcelain,
};

/// Cards and fields on a sheet, a step lighter than the sheet itself.
Color get sheetCard => palette.dark ? _towardsInk(sheetColour, .06) : porcelain;

/// Lines around the cards on a sheet.
Color get sheetRule => palette.dark ? _towardsInk(rule, .08) : rule;

/// The line that picks out a sheet's top edge.
Color get _edge => palette.dark ? _towardsInk(rule, .2) : rule;

/// Shows a panel that pulls up over the whole screen, the bottom bar
/// included. Every one in the app comes from here, so they stand out from the
/// page behind in the same way.
Future<T?> showSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useSafeArea = false,
  bool isDismissible = true,
  BoxConstraints? constraints,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  isScrollControlled: isScrollControlled,
  useSafeArea: useSafeArea,
  isDismissible: isDismissible,
  constraints: constraints,
  backgroundColor: sheetColour,
  barrierColor: Colors.black.withValues(alpha: palette.dark ? .7 : .54),
  clipBehavior: Clip.antiAlias,
  shape: RoundedRectangleBorder(
    side: BorderSide(color: _edge),
    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (context) => _SheetTheme(child: Builder(builder: builder)),
);

/// Lifts the cards, lines and fields inside a sheet to match it.
class _SheetTheme extends StatelessWidget {
  const _SheetTheme({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        cardTheme: theme.cardTheme.copyWith(
          color: sheetCard,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: sheetRule),
            borderRadius: const BorderRadius.all(Radius.circular(18)),
          ),
        ),
        dividerTheme: theme.dividerTheme.copyWith(color: sheetRule),
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          fillColor: sheetCard,
        ),
      ),
      child: child,
    );
  }
}
