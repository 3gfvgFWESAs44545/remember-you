import 'package:material_ui/material_ui.dart';

import 'item_sheet.dart';

/// Asks for one line, such as a task's name. Null when it's left as it was.
Future<String?> editLine(
  BuildContext context, {
  required String title,
  required String label,
  String? hint,
  String initial = '',
  String save = 'Save',
}) async {
  final line = await showEditSheet<String>(
    context,
    builder: (_) => _TextEditor(
      title: title,
      label: label,
      hint: hint,
      initial: initial,
      save: save,
      oneLine: true,
    ),
  );
  return line == initial ? null : line;
}

/// Writes the notes on a plan, or on a year that's gone.
Future<String?> editNotes(BuildContext context, String initial) =>
    showEditSheet<String>(
      context,
      builder: (_) => _TextEditor(
        title: 'Notes',
        hint: 'Anything to remember for this one',
        initial: initial,
      ),
    );

class _TextEditor extends StatefulWidget {
  const _TextEditor({
    required this.title,
    this.label,
    this.hint,
    required this.initial,
    this.save = 'Save',
    this.oneLine = false,
  });

  final String title;
  final String? label;
  final String? hint;
  final String initial;
  final String save;

  /// A name, which can't be left empty.
  final bool oneLine;

  @override
  State<_TextEditor> createState() => _TextEditorState();
}

class _TextEditorState extends State<_TextEditor> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final text = _text.text.trim();
    if (text.isNotEmpty || !widget.oneLine) Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) => EditSheet(
    title: widget.title,
    save: widget.save,
    onSave: _save,
    child: TextField(
      controller: _text,
      autofocus: true,
      minLines: widget.oneLine ? 1 : 3,
      maxLines: widget.oneLine ? 1 : 8,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
      ),
      onSubmitted: widget.oneLine ? (_) => _save() : null,
    ),
  );
}
