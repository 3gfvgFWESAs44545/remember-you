import 'package:flutter/rendering.dart' show WrapParentData;
import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../log_error.dart';
import 'list_copy.dart';
import 'list_platform.dart';
import 'send_list_sheet.dart';

/// Shows how a list will look on paper, then opens Android's print screen,
/// where it can go to a printer or be saved as a PDF.
class PrintListPage extends StatefulWidget {
  const PrintListPage({super.key, required this.list});

  final ListCopy list;

  @override
  State<PrintListPage> createState() => _PrintListPageState();
}

class _PrintListPageState extends State<PrintListPage> {
  var _choices = defaultCopyChoices;
  bool _large = false;
  bool _printing = false;

  Future<void> _print(ListCopy copy, String date) async {
    setState(() => _printing = true);
    try {
      await ListPlatform.printPage(
        name: copy.title,
        html: copy.toHtml(date: date, large: _large),
      );
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open printing. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = widget.list.including(_choices);
    final date = MaterialLocalizations.of(
      context,
    ).formatFullDate(DateTime.now());
    Widget column(Widget child) => Align(
      alignment: Alignment.topCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: child,
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text('Print ${widget.list.title}')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
        child: column(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(
                  color: track,
                  borderRadius: cardRadius,
                ),
                child: _Paper(copy: copy, date: date, large: _large),
              ),
              const SizedBox(height: 16),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Normal text')),
                  ButtonSegment(value: true, label: Text('Large text')),
                ],
                selected: {_large},
                onSelectionChanged: (value) =>
                    setState(() => _large = value.single),
              ),
              CopyChoiceSwitches(
                list: widget.list,
                choices: _choices,
                onChanged: (choices) => setState(() => _choices = choices),
                padding: const EdgeInsets.only(top: 14),
              ),
            ],
          ),
        ),
      ),
      // Always in reach, however many switches there are.
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(18, 8, 18, 14),
        child: column(
          FilledButton(
            onPressed: _printing || copy.isEmpty
                ? null
                : () => _print(copy, date),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            child: const Text('Choose a printer or PDF'),
          ),
        ),
      ),
    );
  }
}

/// The first printed page, to scale, so it breaks lines where paper will.
class _Paper extends StatefulWidget {
  const _Paper({required this.copy, required this.date, required this.large});

  final ListCopy copy;
  final String date;
  final bool large;

  @override
  State<_Paper> createState() => _PaperState();
}

class _PaperState extends State<_Paper> {
  // A4, in points.
  static const _page = Size(595, 842);
  static const _ink = Color(0xff1e2433);
  static const _grey = Color(0xff596074);
  static const _rule = BoxDecoration(
    border: Border(bottom: BorderSide(color: Color(0xffd6d2c8))),
  );

  final _end = GlobalKey();
  bool _carriesOn = false;

  double get _size => ListCopy.textSize(large: widget.large);
  TextStyle get _small => TextStyle(
    fontSize: _size * .82,
    fontWeight: FontWeight.w400,
    color: _grey,
  );

  /// Rows that don't fit go to a second column, out of sight.
  void _checkEnd() {
    final end = _end.currentContext?.findRenderObject() as RenderBox?;
    if (!mounted || end == null) return;
    final carriesOn = (end.parentData! as WrapParentData).offset.dx > 0;
    if (carriesOn != _carriesOn) setState(() => _carriesOn = carriesOn);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkEnd());
    final copy = widget.copy;
    const margin = ListCopy.margin;
    final width = _page.width - margin * 2;
    final rows = [
      Text(
        copy.title,
        style: TextStyle(
          fontSize: _size * 2,
          fontWeight: FontWeight.w800,
          height: 1.2,
        ),
      ),
      Padding(
        padding: EdgeInsets.only(top: _size * .2, bottom: _size),
        child: Text(
          widget.date,
          style: TextStyle(fontSize: _size * .85, color: _grey),
        ),
      ),
      for (final section in copy.sections)
        for (final (index, item) in section.items.indexed)
          if (index == 0 && section.heading.isNotEmpty)
            // A heading stays with what's under it.
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: _size * 1.2, bottom: 1),
                  child: Text(
                    section.heading,
                    style: TextStyle(
                      fontSize: _size * 1.1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                _row(item),
              ],
            )
          else
            _row(item),
      if (copy.roomToAdd)
        for (var line = 0; line < ListCopy.blankLines; line++)
          Container(height: _size * 2.4, decoration: _rule),
    ];
    return Semantics(
      label: 'How the first page will look',
      child: Column(
        children: [
          ExcludeSemantics(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 320),
              margin: const EdgeInsets.symmetric(horizontal: 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: AspectRatio(
                aspectRatio: _page.aspectRatio,
                child: FittedBox(
                  child: SizedBox.fromSize(
                    size: _page,
                    child: Padding(
                      padding: EdgeInsets.all(margin.toDouble()),
                      child: MediaQuery.withNoTextScaling(
                        child: DefaultTextStyle(
                          style: TextStyle(
                            fontFamily: appFont,
                            fontSize: _size,
                            height: 1.35,
                            color: _ink,
                          ),
                          child: Wrap(
                            direction: Axis.vertical,
                            clipBehavior: Clip.hardEdge,
                            children: [
                              for (final row in rows)
                                SizedBox(width: width, child: row),
                              SizedBox(key: _end, width: width),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_carriesOn)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'The rest goes on the next page',
                style: TextStyle(fontSize: 13, color: muted),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(CopyItem item) => Container(
    padding: EdgeInsets.symmetric(vertical: _size * .45),
    decoration: _rule,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: _size * 1.15,
          height: _size * 1.15,
          margin: EdgeInsets.only(top: _size * .08),
          decoration: BoxDecoration(
            border: Border.all(color: _ink, width: 1.5),
            borderRadius: BorderRadius.circular(_size * .25),
          ),
          child: item.done
              ? Icon(Icons.check_rounded, size: _size * .85, color: _ink)
              : null,
        ),
        SizedBox(width: _size * .7),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: item.done ? _grey : null,
                  decoration: item.done ? TextDecoration.lineThrough : null,
                ),
              ),
              for (final line in [
                if (item.about.isNotEmpty) item.about,
                ...ListCopy.linesUnder(item),
              ])
                Text(line, style: _small),
            ],
          ),
        ),
        if (item.who.isNotEmpty || item.date.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(left: _size * .7, top: _size * .12),
            child: Text(
              [
                item.who,
                item.date,
              ].where((part) => part.isNotEmpty).join(' · '),
              style: _small,
            ),
          ),
      ],
    ),
  );
}
