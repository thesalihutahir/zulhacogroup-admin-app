import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'kit.dart';

/// The document palette of each division (globals.css `.doc[data-doc]`): always the light brand colours.
class DocColors {
  const DocColors(this.deep, this.accent, this.onAccent, this.soft, this.tint, this.muted);
  final Color deep, accent, onAccent, soft, tint, muted;

  static DocColors of(String world) => switch (world) {
        'prints' =>
          const DocColors(Color(0xFF003A4F), Color(0xFF007C92), Colors.white, Color(0xFFD7FCFF), Color(0xFFF2FEFF), Color(0xFF33616F)),
        'multimedia' =>
          const DocColors(Color(0xFF183630), Color(0xFFDDB06A), Color(0xFF183630), Color(0xFFC3CFBC), Color(0xFFF8F4EC), Color(0xFF3D544C)),
        'apparel' =>
          const DocColors(Color(0xFF2F455C), Color(0xFFB89A7D), Color(0xFF2F455C), Color(0xFFDDD5CB), Color(0xFFF0EEEB), Color(0xFF536578)),
        'aid' =>
          const DocColors(Color(0xFF00412E), Color(0xFF96BF8A), Color(0xFF00412E), Color(0xFFE8EAE5), Color(0xFFF8F9F7), Color(0xFF2E6354)),
        _ =>
          const DocColors(Color(0xFF1C1C1C), Color(0xFF3A6C8E), Colors.white, Color(0xFFD9D9D9), Color(0xFFF3F3F3), Color(0xFF4F4F4F)),
      };

  /// --mark / --on-mark: the side panel fill that tells the kinds of document apart.
  (Color, Color) mark(String type) => switch (type) {
        'receipt' => (const Color(0xFF1A7F4F), Colors.white),
        'credit' => (const Color(0xFFC62F3E), Colors.white),
        'payslip' => (accent, onAccent),
        'statement' || 'books' || 'report' => (soft, deep),
        _ => (deep, Colors.white),
      };
}

/// Inherited document palette for the blocks inside a sheet.
class DocScope extends InheritedWidget {
  const DocScope({super.key, required this.colors, required this.type, required super.child});
  final DocColors colors;
  final String type;
  static DocScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<DocScope>()!;
  @override
  bool updateShouldNotify(DocScope old) => old.colors != colors || old.type != type;
}

const _ink = Color(0xFF1C1C1C);
const docGlyphs = {
  'mail': 'M3 5h18v14H3z M3 7l9 6 9-6',
  'phone': 'M5 4h4l2 5-3 2a11 11 0 0 0 5 5l2-3 5 2v4a2 2 0 0 1-2 2A17 17 0 0 1 3 6a2 2 0 0 1 2-2',
  'pin': 'M12 21s7-6 7-12a7 7 0 0 0-14 0c0 6 7 12 7 12z M12 6.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5',
};

TextStyle _doc(Color c) => TextStyle(fontFamily: 'Inter', fontSize: 13, height: 1.5, color: c, fontFeatures: T.tabular);

/// DocSheet on a phone screen (the `@container doc (max-width: 639px)` layout): title block first, the details
/// panel in two columns, tables as stacked rows. `sheet` is the website's sheetData().
class DocSheet extends StatelessWidget {
  const DocSheet({super.key, required this.sheet, this.children = const []});
  final Map sheet;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final world = '${sheet['world'] ?? 'group'}', type = '${sheet['type'] ?? 'statement'}';
    final k = DocColors.of(world);
    final (mark, onMark) = k.mark(type);
    final base = _doc(k.deep);
    final quotation = type == 'quotation';
    final panel = List<List>.from((sheet['panel'] as List?)?.map((e) => List.from(e)) ?? const []);
    if (sheet['number'] != null) panel.insert(0, ['Number', sheet['number']]);
    final to = sheet['to'] as Map?;
    final boxes = List<List>.from((sheet['boxes'] as List?)?.map((e) => List.from(e)) ?? const []);
    final side = sheet['side'] as Map?;
    final qr = sheet['qr'] as Map?;
    final card = sheet['card'] as Map?;
    final titleSize = switch ('${sheet['titleSize'] ?? ''}') { 'mid' => 30.0, 'long' => 25.0, _ => 38.0 };
    final contact = Map.from(sheet['contact'] ?? const {});
    final panelFg = quotation ? k.deep : onMark;

    Widget kv(String a, String b) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a, style: base.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: panelFg)),
          Text(b, style: base.copyWith(color: panelFg)),
        ]);
    Widget rule(Color c, {double w = 1.5, double o = .7}) =>
        Align(alignment: Alignment.centerLeft, child: Opacity(opacity: o, child: Container(width: 28, height: w, color: c)));

    final head = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // The horizontal logo already carries the division's name, so only the company line sits under it.
      Align(
        alignment: Alignment.centerLeft,
        child: SvgPicture.asset('assets/brand/logo-$world.svg', height: 48, semanticsLabel: '${sheet['name'] ?? ''}'),
      ),
      const SizedBox(height: 6),
      Text('${sheet['company'] ?? ''}', style: base.copyWith(fontSize: 11.5, color: k.muted)),
      const SizedBox(height: 14),
      Text('${sheet['title'] ?? ''}'.toUpperCase(),
          style: base.copyWith(fontSize: titleSize, height: 1, fontWeight: FontWeight.w700, letterSpacing: -0.01 * titleSize)),
      if (sheet['subtitle'] != null) ...[Text('${sheet['subtitle']}', style: base.copyWith(color: k.muted))],
      if (boxes.isNotEmpty) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < boxes.length; i++)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(border: i == 0 ? null : Border(left: BorderSide(color: _ink.withValues(alpha: .14)))),
                    child: Column(children: [
                      Text('${boxes[i][0]}', textAlign: TextAlign.center, style: base.copyWith(fontSize: 12, color: k.muted)),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${boxes[i][1]}', maxLines: 1, style: base.copyWith(fontSize: 13.5, fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ],
      if (card != null) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${card['label'] ?? ''}', style: base.copyWith(fontSize: 12.5, color: k.muted)),
            Text('${card['code'] ?? ''}', style: base.copyWith(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 1.76)),
            if (card['note'] != null) ...[
              const SizedBox(height: 4),
              Text('${card['note']}', style: base.copyWith(fontSize: 12.5, color: k.muted)),
            ],
          ]),
        ),
      ],
      if (side != null) ...[
        const SizedBox(height: 14),
        DefaultTextStyle(
          style: base.copyWith(fontSize: 12.5),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${side['label'] ?? ''}', style: base.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            rule(k.deep, w: 2, o: 1),
            const SizedBox(height: 6),
            for (final (i, l) in List.from(side['lines'] ?? const []).indexed)
              if (l is List)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 96, child: Text('${l[0]}', style: TextStyle(color: k.muted))),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${l[1]}', style: const TextStyle(fontWeight: FontWeight.w600))),
                ])
              else
                Text('$l', style: TextStyle(fontWeight: i == 0 ? FontWeight.w600 : FontWeight.w400)),
          ]),
        ),
      ],
    ]);

    final panelBox = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: quotation ? Colors.white : mark,
        border: Border.all(color: quotation ? k.deep : mark, width: 2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < panel.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: kv('${panel[i][0]}', '${panel[i][1]}')),
            const SizedBox(width: 16),
            Expanded(child: i + 1 < panel.length ? kv('${panel[i + 1][0]}', '${panel[i + 1][1]}') : const SizedBox.shrink()),
          ]),
        ],
        if (to != null) ...[
          if (panel.isNotEmpty) const SizedBox(height: 12),
          rule(panelFg),
          const SizedBox(height: 12),
          Text('${to['label'] ?? 'To'}', style: base.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: panelFg)),
          for (final l in List.from(to['lines'] ?? const [])) Text('$l', style: base.copyWith(color: panelFg)),
        ],
        // The QR code and its caption are left out on a phone screen; a collection code still shows.
        if (qr?['code'] != null) ...[
          const SizedBox(height: 12),
          Opacity(
            opacity: .9,
            child: Text('${qr!['code']}',
                style: base.copyWith(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: .44, color: panelFg)),
          ),
        ],
      ]),
    );

    return DocScope(
      colors: k,
      type: type,
      child: DefaultTextStyle(
        style: base,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: k.tint,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: _ink.withValues(alpha: .08), offset: const Offset(0, 1), blurRadius: 2),
              BoxShadow(color: _ink.withValues(alpha: .08), offset: const Offset(0, 8), blurRadius: 24),
            ],
          ),
          child: Stack(children: [
            const Positioned.fill(child: _Pattern()),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [head, const SizedBox(height: 18), panelBox]),
              ),
              if (sheet['stamp'] != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 18, 22, 0),
                    child: Transform.rotate(
                      angle: -10 * 3.14159265 / 180,
                      child: Opacity(
                        opacity: .85,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .7),
                            border: Border.all(color: mark, width: 3),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text('${sheet['stamp']}',
                              style: base.copyWith(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 2.4, color: mark)),
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 20), children[i]],
                ]),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.fromLTRB(0, 18, 0, 20),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: k.deep, width: 1.5))),
                child: DefaultTextStyle(
                  style: base.copyWith(fontSize: 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (sheet['thanks'] != null || sheet['terms'] != null) ...[
                      if (sheet['thanks'] != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('${sheet['thanks']}', style: base.copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
                        ),
                      if (sheet['terms'] != null) Text('${sheet['terms']}', style: base.copyWith(fontSize: 12, color: k.muted)),
                      const SizedBox(height: 14),
                    ],
                    for (final (i, (g, v)) in [
                      ('mail', [contact['web'], contact['email']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · ')),
                      ('phone', List.from(contact['phones'] ?? const []).join(' · ')),
                      ('pin', '${contact['address'] ?? ''}'),
                    ].indexed) ...[
                      if (i > 0) const SizedBox(height: 7),
                      Row(children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(color: k.deep, borderRadius: BorderRadius.circular(5)),
                          alignment: Alignment.center,
                          child: SvgPicture.string(
                            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="${docGlyphs[g]}" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
                            width: 13,
                            height: 13,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(child: Text(v)),
                      ]),
                    ],
                    const SizedBox(height: 14),
                    Text('${sheet['footLine'] ?? ''}', style: base.copyWith(fontSize: 11, color: k.muted)),
                  ]),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// The letterhead's pattern, faint over the whole page and under everything on it.
class _Pattern extends StatelessWidget {
  const _Pattern();
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final h = box.maxWidth * 842 / 595;
        return Stack(clipBehavior: Clip.hardEdge, children: [
          for (var y = 0.0; y < box.maxHeight; y += h)
            Positioned(top: y, left: 0, width: box.maxWidth, height: h, child: SvgPicture.asset('assets/brand/pattern.svg', fit: BoxFit.fill, excludeFromSemantics: true)),
        ]);
      });
}

/// DocCard: a white block with a small label, for report figures and comments.
class DocCard extends StatelessWidget {
  const DocCard({super.key, this.label, required this.child});
  final String? label;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final k = DocScope.of(context).colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(label!, style: _doc(k.deep).copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        child,
      ]),
    );
  }
}

/// DocTable in the Profit and Loss look. With more than two columns it stacks: one small card per row, the first
/// cell as its heading and the rest as label and value. `totalRows`: indexes drawn as a total line.
class DocTable extends StatelessWidget {
  const DocTable({super.key, required this.columns, required this.rows, this.empty = 'None', this.totalRows = const {}});
  final List<String> columns;
  final List<List<String>> rows;
  final String empty;
  final Set<int> totalRows;

  @override
  Widget build(BuildContext context) {
    final k = DocScope.of(context).colors;
    final base = _doc(k.deep);
    final stack = columns.length > 2;
    final line = _ink.withValues(alpha: .08);
    final neg = toneColorsOf(context, 'danger').$2;
    TextStyle money(TextStyle t, String v) => v.startsWith('(') && v.endsWith(')') ? t.copyWith(color: neg) : t;
    Widget wrap(Widget child) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
              color: Colors.white, border: Border.all(color: _ink.withValues(alpha: .12)), borderRadius: BorderRadius.circular(12)),
          child: child,
        );
    if (stack) {
      return wrap(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (rows.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Text(empty, style: base)),
        for (var n = 0; n < rows.length; n++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: n.isOdd ? k.tint : null,
              border: n == 0 ? null : Border(top: totalRows.contains(n) ? BorderSide(color: k.deep, width: 1.5) : BorderSide(color: line)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(rows[n][0], style: base.copyWith(fontWeight: FontWeight.w600)),
              ),
              for (var i = 1; i < rows[n].length && i < columns.length; i++)
                if (rows[n][i].isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(columns[i], style: base.copyWith(color: k.muted)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(rows[n][i],
                            textAlign: TextAlign.right,
                            style: money(
                                base.copyWith(
                                    fontWeight:
                                        totalRows.contains(n) ? FontWeight.w700 : (i == columns.length - 1 ? FontWeight.w600 : FontWeight.w400)),
                                rows[n][i])),
                      ),
                    ]),
                  ),
            ]),
          ),
      ]));
    }
    return wrap(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: k.deep,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(children: [
          for (var i = 0; i < columns.length; i++)
            Expanded(
              child: Text(columns[i].toUpperCase(),
                  textAlign: i > 0 ? TextAlign.right : TextAlign.left,
                  style: base.copyWith(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: .66, color: Colors.white)),
            ),
        ]),
      ),
      if (rows.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: Text(empty, style: base)),
      for (var n = 0; n < rows.length; n++)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: n.isOdd ? k.tint : null,
            border: Border(top: totalRows.contains(n) ? BorderSide(color: k.deep, width: 1.5) : BorderSide(color: line)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < columns.length; i++)
              Expanded(
                child: Text(i < rows[n].length ? rows[n][i] : '',
                    textAlign: i > 0 ? TextAlign.right : TextAlign.left,
                    style: money(
                        base.copyWith(
                            fontWeight: totalRows.contains(n) ? FontWeight.w700 : (i == columns.length - 1 ? FontWeight.w600 : FontWeight.w400)),
                        i < rows[n].length ? rows[n][i] : '')),
              ),
          ]),
        ),
    ]));
  }
}

/// DocTotals: plain lines, then the strong line as a solid block in the panel colour.
class DocTotals extends StatelessWidget {
  const DocTotals({super.key, required this.totals});
  final List<(String, String, bool)> totals;
  @override
  Widget build(BuildContext context) {
    final s = DocScope.of(context);
    final k = s.colors;
    final base = _doc(k.deep);
    var (mark, onMark) = k.mark(s.type);
    if (const {'quotation', 'statement', 'books', 'report'}.contains(s.type)) (mark, onMark) = (k.deep, Colors.white);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (label, value, strong) in totals)
          if (strong)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(color: mark, borderRadius: BorderRadius.circular(8)),
              child: Row(children: [
                Expanded(
                  child: Text(label.toUpperCase(),
                      style: base.copyWith(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: .48, color: onMark)),
                ),
                Text(value, style: base.copyWith(fontSize: 16, fontWeight: FontWeight.w700, color: onMark)),
              ]),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              child: Row(children: [
                Expanded(child: Text(label, style: base.copyWith(color: k.muted))),
                const SizedBox(width: 16),
                Text(value, style: base),
              ]),
            ),
      ]),
    );
  }
}

/// A heading inside a document (`.doc h3`): 14px semibold in the deep colour, 8px above the table.
class DocHeading extends StatelessWidget {
  const DocHeading(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final k = DocScope.of(context).colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: _doc(k.deep).copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
    );
  }
}

/// DocumentLayout on a phone: the sheet, its item table, then the note and the totals (`.doc-after`, one column,
/// 16px apart). `d` is the website's documentData(): {sheet, columns, rows, totals, notes}.
class DocumentView extends StatelessWidget {
  const DocumentView({super.key, required this.d, this.children = const []});
  final Map d;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final r in List<List>.from(d['rows'] ?? const [])) [for (final x in r) '$x'],
    ];
    final totals = [
      for (final t in List<List>.from(d['totals'] ?? const [])) ('${t[0]}', '${t[1]}', t[2] == true),
    ];
    final notes = d['notes'] == null ? null : '${d['notes']}';
    return DocSheet(sheet: Map.from(d['sheet'] ?? const {}), children: [
      if (rows.isNotEmpty) DocTable(columns: [for (final x in List.from(d['columns'] ?? const [])) '$x'], rows: rows),
      if (totals.isNotEmpty || notes != null)
        Builder(builder: (context) {
          final k = DocScope.of(context).colors;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (notes != null) ...[
              Text('Note', style: _doc(k.deep).copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(notes, style: _doc(k.muted).copyWith(fontSize: 12.5)),
            ],
            if (totals.isNotEmpty) ...[const SizedBox(height: 16), DocTotals(totals: totals)],
          ]);
        }),
      ...children,
    ]);
  }
}
