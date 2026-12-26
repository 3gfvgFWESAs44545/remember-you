part of 'home_page.dart';

/// A heading with a rule after it, between Home's time groups.
class _SectionDivider extends StatelessWidget {
  const _SectionDivider(this.label, {this.first = false});

  final String label;

  /// The first group sits straight under its "Coming up" heading; later
  /// ones get the same gap as any other section.
  final bool first;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: EdgeInsets.fromLTRB(4, first ? 0 : 22, 4, 8),
      child: Row(
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: muted,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(height: 1)),
        ],
      ),
    ),
  );
}

class _HomeBackdrop extends StatelessWidget {
  const _HomeBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(color: paper, child: child);
}

class _AreaIcon extends StatelessWidget {
  const _AreaIcon({required this.area});
  final Area area;

  @override
  Widget build(BuildContext context) => AreaTile(
    icon: area.icon,
    size: 44,
    colour: switch (area) {
      Area.occasions => AreaColour.occasions,
      Area.people || Area.gifts || Area.wishes => AreaColour.birthdays,
      Area.admin || Area.recommendations => AreaColour.admin,
      Area.tasks || Area.more => AreaColour.ink,
      Area.shopping => AreaColour.lists,
    },
  );
}

/// A heading on Home, such as "Coming up", with an optional link.
class _HomeHeading extends StatelessWidget {
  const _HomeHeading(this.title, {this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  // Every heading is the same height, with or without its link, so the gap
  // above each one matches. A 48dp row keeps the link a full tap target and
  // puts about 22dp above the title and 12dp below it.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 10, 0, 0),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          if (action case final label?)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: muted,
                minimumSize: const Size(48, 48),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(label),
            ),
        ],
      ),
    ),
  );
}

/// A list on Home with what's left on it, such as "Shopping · 20 to get".
class _ListCard extends StatelessWidget {
  const _ListCard({
    super.key,
    required this.icon,
    required this.colour,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final AreaColour colour;
  final String title;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: porcelain,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: rule),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Row(
          children: [
            AreaTile(icon: icon, size: 38, colour: colour),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
