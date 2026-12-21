part of 'home_page.dart';

class _SectionObserver extends NavigatorObserver {
  Area? area;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    final destination = topRoute.settings.arguments;
    area = destination is Area ? destination : null;
  }
}

class _BottomDock extends StatelessWidget {
  const _BottomDock({
    required this.layout,
    required this.current,
    required this.enabled,
    required this.onSelect,
  });

  final List<DockDestination> layout;
  final DockDestination current;
  final bool enabled;
  final ValueChanged<DockDestination> onSelect;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: porcelain,
      border: Border(top: BorderSide(color: rule)),
    ),
    child: SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SizedBox(
            height: 74,
            child: Row(
              children: [
                for (final destination in layout)
                  if (destination == DockDestination.add)
                    Expanded(
                      child: Center(
                        child: IconButton.filled(
                          tooltip: 'Jot something down',
                          onPressed: enabled
                              ? () => onSelect(destination)
                              : null,
                          style: IconButton.styleFrom(
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primary,
                            foregroundColor: warmWhite,
                            fixedSize: const Size.square(56),
                            elevation: 4,
                            shadowColor: const Color(0x2e1e2433),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          icon: Icon(destination.icon, size: 28),
                        ),
                      ),
                    )
                  else
                    _destination(
                      context,
                      destination.label,
                      destination.icon,
                      destination == current,
                      () => onSelect(destination),
                    ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _destination(
    BuildContext context,
    String label,
    IconData icon,
    bool selected,
    VoidCallback tap,
  ) {
    final color = selected ? ink : muted;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: enabled ? tap : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 56,
                height: 30,
                decoration: BoxDecoration(
                  color: selected
                      ? Theme.of(context).colorScheme.primaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
