import 'dart:convert';

/// One line of a list, as it's sent or printed.
class CopyItem {
  const CopyItem(
    this.text, {
    this.amount = '',
    this.date = '',
    this.about = '',
    this.who = '',
    this.notes = '',
    this.link = '',
    this.done = false,
    this.gift = false,
  });

  final String text;
  final String amount;
  final String date;

  /// A few words on what it is, such as "Book" or who the cover is with.
  final String about;
  final String who;
  final String notes;
  final String link;
  final bool done;

  /// Gives away that someone is getting a present.
  final bool gift;

  String get title => amount.isEmpty ? text : '$text × $amount';
  bool get hasDetails =>
      amount.isNotEmpty ||
      date.isNotEmpty ||
      about.isNotEmpty ||
      notes.isNotEmpty ||
      link.isNotEmpty;
}

typedef CopySection = ({String heading, List<CopyItem> items});

/// What to include when sending or printing.
typedef CopyChoices = ({bool details, bool done, bool who, bool gifts});

const defaultCopyChoices = (
  details: true,
  done: false,
  who: true,
  gifts: false,
);

/// A list to send or print, with everything that could be on it. [including]
/// narrows it to what someone wants to share.
class ListCopy {
  const ListCopy({
    required this.title,
    required this.sections,
    this.detailsLabel = 'Dates and notes',
    this.whoLabel = 'Who’s doing each one',
    this.left = '',
    this.roomToAdd = false,
  });

  final String title;
  final List<CopySection> sections;

  /// What the switch for the smaller print is called.
  final String detailsLabel;
  final String whoLabel;

  /// What's said after the number still to do, such as "to get".
  final String left;

  /// Whether paper gets empty lines at the end, for writing more on.
  final bool roomToAdd;

  Iterable<CopyItem> get items => sections.expand((section) => section.items);
  bool get isEmpty => items.isEmpty;

  ListCopy including(CopyChoices choices) => ListCopy(
    title: title,
    detailsLabel: detailsLabel,
    whoLabel: whoLabel,
    left: left,
    roomToAdd: roomToAdd,
    sections: [
      for (final section in sections)
        if ([
              for (final item in section.items)
                if ((choices.done || !item.done) &&
                    (choices.gifts || !item.gift))
                  CopyItem(
                    item.text,
                    amount: choices.details ? item.amount : '',
                    date: choices.details ? item.date : '',
                    about: choices.details ? item.about : '',
                    notes: choices.details ? item.notes : '',
                    link: choices.details ? item.link : '',
                    who: choices.who ? item.who : '',
                    done: item.done,
                    gift: item.gift,
                  ),
            ]
            case final items when items.isNotEmpty)
          (heading: section.heading, items: items),
    ],
  );

  /// "Shopping list, 5 to get".
  String get heading {
    final open = items.where((item) => !item.done).length;
    return left.isEmpty || open == 0 ? title : '$title, $open $left';
  }

  /// The words to put in a message.
  String toText() => [
    heading,
    for (final section in sections)
      [
        if (section.heading.isNotEmpty) section.heading,
        section.items
            .map(_line)
            // Wishes with links and notes need some air between them.
            .join(
              section.items
                          .where((item) => linesUnder(item).isNotEmpty)
                          .length >
                      section.items.length / 2
                  ? '\n\n'
                  : '\n',
            ),
      ].join('\n'),
  ].join('\n\n');

  /// The lines that go below an item: its notes as they were written, then
  /// its link.
  static List<String> linesUnder(CopyItem item) => [
    for (final line in item.notes.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
    if (item.link.isNotEmpty) item.link,
  ];

  static String _line(CopyItem item) {
    final extra = [
      if (item.date.isNotEmpty) 'due ${item.date}',
      if (item.about.isNotEmpty) item.about,
      if (item.who.isNotEmpty) item.who,
    ].join(', ');
    return [
      '${item.done ? '✓' : '•'} ${item.title}${extra.isEmpty ? '' : ' ($extra)'}',
      for (final line in linesUnder(item)) '   $line',
    ].join('\n');
  }

  /// A page to print, with a box to tick by each line and room to add more.
  String toHtml({required String date, bool large = false}) {
    String safe(String text) => const HtmlEscape().convert(text);
    final size = textSize(large: large);
    final body = StringBuffer();
    for (final section in sections) {
      body.write('<section>');
      if (section.heading.isNotEmpty) {
        body.write('<h2>${safe(section.heading)}</h2>');
      }
      for (final item in section.items) {
        final side = [item.who, item.date].where((part) => part.isNotEmpty);
        final under = [
          if (item.about.isNotEmpty) item.about,
          ...linesUnder(item),
        ];
        body
          ..write('<div class="row${item.done ? ' done' : ''}">')
          ..write('<span class="box">${item.done ? '&#10003;' : ''}</span>')
          ..write('<span class="what">${safe(item.title)}');
        for (final line in under) {
          body.write('<small>${safe(line)}</small>');
        }
        body.write('</span>');
        if (side.isNotEmpty) {
          body.write('<span class="side">${safe(side.join(' · '))}</span>');
        }
        body.write('</div>');
      }
      body.write('</section>');
    }
    if (roomToAdd) body.write('<div class="blank"></div>' * blankLines);
    return '''
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>${safe(title)}</title>
<style>
@font-face { font-family: Jakarta; font-weight: 400; src: url("flutter_assets/assets/fonts/PlusJakartaSans-400.ttf"); }
@font-face { font-family: Jakarta; font-weight: 600; src: url("flutter_assets/assets/fonts/PlusJakartaSans-600.ttf"); }
@font-face { font-family: Jakarta; font-weight: 800; src: url("flutter_assets/assets/fonts/PlusJakartaSans-800.ttf"); }
@page { size: A4; margin: ${margin}pt; }
body { margin: 0; font: 400 ${size}pt/1.35 Jakarta, sans-serif; color: #1e2433; }
h1 { margin: 0; font-size: 2em; font-weight: 800; line-height: 1.2; }
h2 { margin: 1.1em 0 .1em; font-size: 1.1em; font-weight: 800; break-after: avoid; }
p { margin: .2em 0 1em; color: #596074; font-size: .85em; }
.row { display: flex; align-items: flex-start; gap: .7em; padding: .45em 0; border-bottom: 1px solid #d6d2c8; break-inside: avoid; }
.box { box-sizing: border-box; flex: none; width: 1.15em; height: 1.15em; margin-top: .08em; border: 1.5pt solid #1e2433; border-radius: .25em; font-size: 1em; line-height: .85em; text-align: center; }
.what { flex: 1; font-weight: 600; overflow-wrap: anywhere; }
.done .what { text-decoration: line-through; color: #596074; }
.side, small { color: #596074; font-weight: 400; font-size: .82em; }
small { display: block; }
.side { flex: none; padding-top: .15em; }
.blank { box-sizing: border-box; height: 2.4em; border-bottom: 1px solid #d6d2c8; }
</style>
</head>
<body>
<h1>${safe(title)}</h1>
<p>${safe(date)}</p>
$body
</body>
</html>
''';
  }

  /// Of a printed page, in points.
  static double textSize({required bool large}) => large ? 17 : 12;

  /// Empty lines at the end of a printed page, for writing on.
  static const blankLines = 5;

  /// Around each printed page, in points.
  static const margin = 40;
}
