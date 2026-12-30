import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/list_menu.dart';
import '../../log_error.dart';
import 'list_copy.dart';
import 'list_platform.dart';

/// Shows the message a list makes, then sends or copies it.
Future<void> showSendList(BuildContext context, ListCopy list) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: paper,
    builder: (_) => _SendListSheet(list: list),
  );
  if (message == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class _SendListSheet extends StatefulWidget {
  const _SendListSheet({required this.list});

  final ListCopy list;

  @override
  State<_SendListSheet> createState() => _SendListSheetState();
}

class _SendListSheetState extends State<_SendListSheet> {
  var _choices = defaultCopyChoices;

  ListCopy get _copy => widget.list.including(_choices);

  Future<void> _copyText() async {
    try {
      await Clipboard.setData(ClipboardData(text: _copy.toText()));
      if (mounted) {
        Navigator.pop(context, 'Copied. Paste it into a message to share.');
      }
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) Navigator.pop(context, 'Could not copy the list.');
    }
  }

  Future<void> _send() async {
    try {
      await ListPlatform.share(title: widget.list.title, text: _copy.toText());
      if (mounted) Navigator.pop(context);
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) Navigator.pop(context, 'Could not send the list. Try Copy.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = _copy;
    const buttonSize = Size.fromHeight(50);
    return ListSheet(
      title: 'Send a copy',
      detail: 'They get the words, not the live list',
      footer: Row(
        children: [
          Expanded(
            child: ListPlatform.supported
                ? OutlinedButton(
                    onPressed: copy.isEmpty ? null : _copyText,
                    style: OutlinedButton.styleFrom(minimumSize: buttonSize),
                    child: const Text('Copy'),
                  )
                : FilledButton(
                    onPressed: copy.isEmpty ? null : _copyText,
                    style: FilledButton.styleFrom(minimumSize: buttonSize),
                    child: const Text('Copy'),
                  ),
          ),
          if (ListPlatform.supported) ...[
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: copy.isEmpty ? null : _send,
                style: FilledButton.styleFrom(minimumSize: buttonSize),
                child: const Text('Send'),
              ),
            ),
          ],
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CopyChoiceSwitches(
            list: widget.list,
            choices: _choices,
            onChanged: (choices) => setState(() => _choices = choices),
            padding: const EdgeInsets.only(bottom: 14),
          ),
          Container(
            key: const ValueKey('list-message'),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: accentSoft,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(6),
              ),
            ),
            child: Text(
              copy.isEmpty
                  ? 'Nothing to send yet. Turn on a switch above to '
                        'include more.'
                  : copy.toText(),
              style: const TextStyle(height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

/// Switches for what to include, leaving out any that would change nothing.
class CopyChoiceSwitches extends StatelessWidget {
  const CopyChoiceSwitches({
    super.key,
    required this.list,
    required this.choices,
    required this.onChanged,
    required this.padding,
  });

  final ListCopy list;
  final CopyChoices choices;
  final ValueChanged<CopyChoices> onChanged;

  /// Around the switches, when there are any.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final switches = [
      if (list.items.any((item) => item.hasDetails))
        SwitchListTile(
          title: Text(list.detailsLabel),
          value: choices.details,
          onChanged: (on) => onChanged((
            details: on,
            done: choices.done,
            who: choices.who,
            gifts: choices.gifts,
          )),
        ),
      if (list.items.any((item) => item.who.isNotEmpty))
        SwitchListTile(
          title: Text(list.whoLabel),
          value: choices.who,
          onChanged: (on) => onChanged((
            details: choices.details,
            done: choices.done,
            who: on,
            gifts: choices.gifts,
          )),
        ),
      if (list.items.any((item) => item.done))
        SwitchListTile(
          title: const Text('Things already ticked off'),
          value: choices.done,
          onChanged: (on) => onChanged((
            details: choices.details,
            done: on,
            who: choices.who,
            gifts: choices.gifts,
          )),
        ),
      if (list.items.any((item) => item.gift))
        SwitchListTile(
          title: const Text('Gift tasks'),
          subtitle: const Text('Left out so nobody spots a surprise'),
          value: choices.gifts,
          onChanged: (on) => onChanged((
            details: choices.details,
            done: choices.done,
            who: choices.who,
            gifts: on,
          )),
        ),
    ];
    return switches.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: padding,
            child: SettingsGroup(children: switches),
          );
  }
}
