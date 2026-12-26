import 'package:material_ui/material_ui.dart';

/// Names a task on a plan. Gives back an empty name to remove it.
class PlanTaskDialog extends StatefulWidget {
  const PlanTaskDialog({super.key, this.initial});
  final String? initial;

  @override
  State<PlanTaskDialog> createState() => _PlanTaskDialogState();
}

class _PlanTaskDialogState extends State<PlanTaskDialog> {
  late final _title = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isNotEmpty) Navigator.pop(context, title);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial == null ? 'Add task' : 'Edit task'),
    content: TextField(
      controller: _title,
      textCapitalization: TextCapitalization.sentences,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Task'),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      if (widget.initial != null)
        TextButton(
          onPressed: () => Navigator.pop(context, ''),
          child: const Text('Remove'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}

/// Writes the notes on a plan, or on a year that's gone.
class PlanNotesDialog extends StatefulWidget {
  const PlanNotesDialog({super.key, required this.initial});
  final String initial;

  @override
  State<PlanNotesDialog> createState() => _PlanNotesDialogState();
}

class _PlanNotesDialogState extends State<PlanNotesDialog> {
  late final _notes = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Notes'),
    content: TextField(
      controller: _notes,
      autofocus: true,
      minLines: 3,
      maxLines: 8,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        hintText: 'Anything to remember for this one',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _notes.text.trim()),
        child: const Text('Save'),
      ),
    ],
  );
}
