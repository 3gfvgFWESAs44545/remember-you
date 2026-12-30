import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../log_error.dart';

/// Something to drag. A row that stands for several things, such as an
/// occasion's gift tasks, moves them all.
typedef OrderEntry = ({List<String> keys, String title, String detail});

/// Drags a list into your own order. Each move is saved straight away.
class ListOrderPage extends StatefulWidget {
  const ListOrderPage({
    super.key,
    required this.entries,
    required this.onMoved,
  });

  final List<OrderEntry> entries;

  /// Saves the new order of every key shown.
  final Future<void> Function(List<String> keys) onMoved;

  @override
  State<ListOrderPage> createState() => _ListOrderPageState();
}

class _ListOrderPageState extends State<ListOrderPage> {
  late final _entries = [...widget.entries];
  Future<void> _saving = Future.value();

  void _move(int from, int to) {
    setState(() => _entries.insert(to, _entries.removeAt(from)));
    final keys = [for (final entry in _entries) ...entry.keys];
    // One at a time, so the last move is the one that's kept.
    _saving = _saving.then((_) async {
      try {
        await widget.onMoved(keys);
      } catch (error, stack) {
        logError(error, stack);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the order. Try again.')),
        );
      }
    });
  }

  Future<void> _done() async {
    await _saving;
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('My own order'),
      actions: [
        FilledButton(onPressed: _done, child: const Text('Done')),
        const SizedBox(width: 18),
      ],
    ),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ReorderableListView.builder(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
          buildDefaultDragHandles: false,
          header: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'Drag the handles to move things. New ones go to the top until '
              'you move them.',
              style: TextStyle(color: muted),
            ),
          ),
          itemCount: _entries.length,
          onReorderItem: _move,
          proxyDecorator: (child, _, _) => Material(
            color: Colors.transparent,
            elevation: 6,
            shadowColor: Colors.black54,
            borderRadius: cardRadius,
            child: child,
          ),
          itemBuilder: (context, index) {
            final entry = _entries[index];
            return Padding(
              key: ValueKey(entry.keys.first),
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.only(left: 16),
                  title: Text(entry.title),
                  subtitle: entry.detail.isEmpty ? null : Text(entry.detail),
                  trailing: ReorderableDragStartListener(
                    index: index,
                    child: Tooltip(
                      message: 'Drag ${entry.title} to move it',
                      child: const Padding(
                        padding: EdgeInsets.all(16),
                        child: Icon(Icons.drag_handle_rounded),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}
