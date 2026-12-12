import 'package:flutter/material.dart';

import 'design.dart';

/// One face in a [FacePicker]: a person's initials, or an icon for choices
/// such as "Anyone" or "Just a task".
class FaceOption {
  const FaceOption({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.colour = AreaColour.birthdays,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Shown instead of initials.
  final IconData? icon;
  final AreaColour colour;
}

/// "EM" for "Emma", "ER" for "Emma Reed".
String initialsOf(String name) {
  final words = name
      .replaceAll('@', '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    return words.first.characters.take(2).toString().toUpperCase();
  }
  return (words.first.characters.first + words.last.characters.first)
      .toUpperCase();
}

/// Pick someone by tapping their face, as in the notebook concepts. The
/// chosen face gets a ring and a tick.
class FacePicker extends StatelessWidget {
  const FacePicker({super.key, required this.options});

  final List<FaceOption> options;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 12,
    children: [for (final option in options) _Face(option: option)],
  );
}

class _Face extends StatelessWidget {
  const _Face({required this.option});

  final FaceOption option;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final colour = option.colour;
    return Semantics(
      button: true,
      selected: option.selected,
      label: option.label,
      excludeSemantics: true,
      onTap: option.onTap,
      child: InkWell(
        onTap: option.onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 70,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: option.selected ? accent : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 23,
                        backgroundColor: colour.background,
                        foregroundColor: colour.foreground,
                        child: option.icon != null
                            ? Icon(option.icon, size: 22)
                            : Text(
                                initialsOf(option.label),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ),
                    if (option.selected)
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                            border: Border.all(color: porcelain, width: 2),
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  // First names keep the row tidy; the full name is read out.
                  // Choices such as "Just a task" keep all their words.
                  option.icon == null
                      ? option.label.trim().split(RegExp(r'\s+')).first
                      : option.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: option.selected
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: option.selected ? ink : muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
