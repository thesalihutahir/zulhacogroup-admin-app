import 'dart:typed_data';

import 'package:barcode/barcode.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart' show Color, Colors;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'doc.dart';

// Download PDF and Print for documents, as the website's PrintButton makes them: always the full A4 layout
// (globals.css `@container doc (min-width: 640px)`, laid out 718px wide = 210mm less 10mm margins), even on a phone.
// One CSS pixel of that layout is 0.75pt here, so every size below is the website's px value through [_p].

double _p(num px) => px * 538.58 / 718;

/// One block of a document's body, as plain data, so the same document can be drawn on screen and into a PDF.
sealed class DocPart {
  const DocPart();
}

/// DocTable (with an optional `h3` heading or small label above it). `totalRows`: indexes drawn as total lines.
class DPTable extends DocPart {
  const DPTable(this.columns, this.rows, {this.totalRows = const {}, this.heading, this.label, this.empty = 'None'});
  final List<String> columns;
  final List<List<String>> rows;
  final Set<int> totalRows;
  final String? heading, label, empty;
}

/// DocTotals: plain lines, then the strong line as a solid block.
class DPTotals extends DocPart {
  const DPTotals(this.totals);
  final List<(String, String, bool)> totals;
}

/// `.doc-after`: the note on the left and the totals (320px) on the right.
class DPAfter extends DocPart {
  const DPAfter({this.notes, this.totals = const []});
  final String? notes;
  final List<(String, String, bool)> totals;
}

/// DocCard: a white block with a small label, and either a big figure or a paragraph.
class DPCard extends DocPart {
  const DPCard(this.label, this.text, {this.big = false});
  final String? label;
  final String text;
  final bool big;
}

/// Figure cards three to a row (the books' summary): label and a big value each.
class DPCards extends DocPart {
  const DPCards(this.items);
  final List<(String, String)> items;
}

/// A heading (`h3`), a small label (`.doc-label`) or a paragraph (soft = muted).
class DPText extends DocPart {
  const DPText(this.text, {this.kind = 'p'});
  final String text;
  final String kind; // 'h3' | 'label' | 'p' | 'soft'
}

/// A group of parts kept together (a section of the books).
class DPGroup extends DocPart {
  const DPGroup(this.parts, {this.gap = 0});
  final List<DocPart> parts;
  final double gap;
}

PdfColor _c(Color c) => PdfColor.fromInt(c.toARGB32());

/// A colour at [a] opacity over white, as the website's `rgb(12 29 50 / a)` lines look on paper.
PdfColor _over(Color c, double a, [Color bg = Colors.white]) => PdfColor(
  (c.r * a + bg.r * (1 - a)),
  (c.g * a + bg.g * (1 - a)),
  (c.b * a + bg.b * (1 - a)),
);

const _ink = Color(0xFF0C1D32);

class _Fonts {
  _Fonts(this.w400, this.w500, this.w600, this.w700);
  final pw.Font w400, w500, w600, w700;
  static _Fonts? _cache;
  static Future<_Fonts> load() async {
    Future<pw.Font> f(String n) async => pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-$n.ttf'));
    return _cache ??= _Fonts(await f('Regular'), await f('Medium'), await f('SemiBold'), await f('Bold'));
  }

  pw.Font of(int w) => w >= 700 ? w700 : (w >= 600 ? w600 : (w >= 500 ? w500 : w400));
}

/// Builds the A4 PDF of a document: the sheet (lib/core/doc-sheet.js sheetData) and its body parts.
Future<Uint8List> buildDocPdf(Map sheet, List<DocPart> body) async {
  final fonts = await _Fonts.load();
  final world = '${sheet['world'] ?? 'group'}', type = '${sheet['type'] ?? 'statement'}';
  final k = DocColors.of(world);
  final (mark, onMark) = k.mark(type);
  final quotation = type == 'quotation';
  final logo = await rootBundle.loadString('assets/brand/logo-$world.svg');
  final deep = _c(k.deep), tint = _c(k.tint);

  pw.TextStyle ts(num px, {int w = 400, Color? color, double? spacing, double height = 1.5}) => pw.TextStyle(
    font: fonts.of(w),
    fontSize: _p(px),
    color: color == null ? deep : _c(color),
    letterSpacing: spacing == null ? null : _p(spacing),
    lineSpacing: height <= 1.21 ? 0 : _p(px) * (height - 1.21),
  );
  // CSS line-height puts half the extra space above and half below every line; Inter's own line is 1.21em.
  pw.Widget text(String t, pw.TextStyle s, {pw.TextAlign? align}) => pw.Padding(
    padding: pw.EdgeInsets.symmetric(vertical: (s.lineSpacing ?? 0) / 2),
    child: pw.Text(t, style: s, textAlign: align),
  );
  pw.Widget gap(num px) => pw.SizedBox(height: _p(px), width: _p(px));
  pw.Widget rule(Color c, {double w = 1.5, double o = .7}) =>
      pw.Container(width: _p(28), height: _p(w), color: o == 1 ? _c(c) : _over(c, o, mark));

  // ── Side panel (`.doc-panelcol`): the QR code over a coloured panel of details.
  final panel = List<List>.from((sheet['panel'] as List?)?.map((e) => List.from(e)) ?? const []);
  if (sheet['number'] != null) panel.insert(0, ['Number', sheet['number']]);
  final to = sheet['to'] as Map?;
  final qr = sheet['qr'] as Map?;
  final panelFg = quotation ? k.deep : onMark;
  final panelItems = <pw.Widget>[
    for (final x in panel)
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [text('${x[0]}', ts(12, w: 600, color: panelFg)), text('${x[1]}', ts(14, color: panelFg))],
      ),
    if (to != null) ...[
      rule(panelFg),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          text('${to['label'] ?? 'To'}', ts(12, w: 600, color: panelFg)),
          for (final l in List.from(to['lines'] ?? const [])) text('$l', ts(14, color: panelFg)),
        ],
      ),
    ],
    if (qr?['caption'] != null)
      pw.Opacity(
        opacity: .9,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            text('${qr!['caption']}', ts(11, color: panelFg)),
            if (qr['code'] != null) ...[gap(2), text('${qr['code']}', ts(11, w: 600, color: panelFg, spacing: .44))],
          ],
        ),
      ),
  ];
  final hasQr = qr?['url'] != null;
  final panelBox = pw.Container(
    width: double.infinity,
    padding: pw.EdgeInsets.fromLTRB(_p(22), _p(hasQr ? 60 : 20), _p(22), _p(20)),
    decoration: pw.BoxDecoration(
      color: quotation ? PdfColors.white : _c(mark),
      border: pw.Border.all(color: quotation ? deep : _c(mark), width: _p(2)),
      borderRadius: pw.BorderRadius.circular(_p(6)),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < panelItems.length; i++) ...[if (i > 0) gap(10), panelItems[i]],
      ],
    ),
  );
  final panelCol = !hasQr
      ? panelBox
      : pw.Stack(
          children: [
            pw.Padding(padding: pw.EdgeInsets.only(top: _p(112 - 44)), child: panelBox),
            pw.Positioned(
              left: _p(24),
              top: 0,
              child: pw.Container(
                width: _p(112),
                height: _p(112),
                padding: pw.EdgeInsets.all(_p(9)),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  borderRadius: pw.BorderRadius.circular(_p(6)),
                  boxShadow: [pw.BoxShadow(color: _over(_ink, .18), blurRadius: _p(3), offset: PdfPoint(0, -_p(1)))],
                ),
                child: pw.BarcodeWidget(barcode: Barcode.qrCode(), data: '${qr!['url']}', color: PdfColor.fromInt(0xFF0C1D32), drawText: false),
              ),
            ),
          ],
        );

  // ── Head column: brand, big title, key numbers, the side block.
  final boxes = List<List>.from((sheet['boxes'] as List?)?.map((e) => List.from(e)) ?? const []);
  final side = sheet['side'] as Map?;
  final titleSize = switch ('${sheet['titleSize'] ?? ''}') {
    'mid' => 46.0,
    'long' => 34.0,
    _ => 56.0,
  };
  pw.Widget boxCell(List b, bool first) => pw.Expanded(
    child: pw.Container(
      padding: pw.EdgeInsets.symmetric(horizontal: _p(10)),
      decoration: first ? null : pw.BoxDecoration(border: pw.Border(left: pw.BorderSide(color: _over(_ink, .14), width: _p(1)))),
      child: pw.Column(
        children: [
          text('${b[0]}', ts(12, color: k.muted), align: pw.TextAlign.center),
          gap(2),
          text('${b[1]}', ts(15, w: 700), align: pw.TextAlign.center),
        ],
      ),
    ),
  );
  final headCol = pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      gap(4),
      pw.Row(
        children: [
          pw.SvgImage(svg: logo, height: _p(50)),
          gap(12),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [text('${sheet['name'] ?? ''}', ts(15, w: 600)), text('${sheet['company'] ?? ''}', ts(11.5, color: k.muted))],
            ),
          ),
        ],
      ),
      gap(16),
      text('${sheet['title'] ?? ''}'.toUpperCase(), ts(titleSize, w: 700, spacing: -0.01 * titleSize, height: 1)),
      if (sheet['subtitle'] != null) ...[gap(6), text('${sheet['subtitle']}', ts(14, color: k.muted))],
      if (boxes.isNotEmpty) ...[
        gap(16),
        pw.Container(
          padding: pw.EdgeInsets.symmetric(vertical: _p(14)),
          decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(_p(6))),
          child: pw.Column(
            children: [
              for (var i = 0; i < boxes.length; i += 2) ...[
                if (i > 0) gap(14),
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [boxCell(boxes[i], true), i + 1 < boxes.length ? boxCell(boxes[i + 1], false) : pw.Expanded(child: pw.SizedBox())],
                ),
              ],
            ],
          ),
        ),
      ],
      if (side != null && List.from(side['lines'] ?? const []).isNotEmpty) ...[
        gap(16),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: _p(104),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [text('${side['label'] ?? ''}', ts(12.5, w: 600)), gap(6), pw.Container(width: _p(28), height: _p(2), color: deep)],
              ),
            ),
            gap(12),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (final (i, l) in List.from(side['lines']).indexed)
                    if (l is List)
                      pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [text('${l[0]}', ts(12.5, color: k.muted)), gap(8), pw.Expanded(child: text('${l[1]}', ts(12.5, w: 600)))],
                      )
                    else
                      text('$l', ts(12.5, w: i == 0 ? 600 : 400)),
                ],
              ),
            ),
          ],
        ),
      ],
    ],
  );

  // ── Body parts.
  var (tMark, tOn) = (mark, onMark);
  if (const {'quotation', 'statement', 'books', 'report'}.contains(type)) (tMark, tOn) = (k.deep, Colors.white);
  pw.Widget totals(List<(String, String, bool)> list) => pw.Container(
    width: _p(320),
    padding: pw.EdgeInsets.symmetric(horizontal: _p(12), vertical: _p(10)),
    decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(_p(10))),
    child: pw.Column(
      children: [
        for (final (l, v, strong) in list)
          strong
              ? pw.Container(
                  margin: pw.EdgeInsets.only(top: _p(8)),
                  padding: pw.EdgeInsets.symmetric(horizontal: _p(14), vertical: _p(11)),
                  decoration: pw.BoxDecoration(color: _c(tMark), borderRadius: pw.BorderRadius.circular(_p(8))),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [text(l.toUpperCase(), ts(16, w: 700, color: tOn, spacing: .48)), text(v, ts(16, w: 700, color: tOn))],
                  ),
                )
              : pw.Padding(
                  padding: pw.EdgeInsets.symmetric(horizontal: _p(2), vertical: _p(3)),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [pw.Flexible(child: text(l, ts(14, color: k.muted))), gap(16), text(v, ts(14))],
                  ),
                ),
      ],
    ),
  );
  final neg = const Color(0xFFC62F3E);
  List<pw.Widget> table(DPTable t) {
    final line = _over(_ink, .08);
    final n = t.columns.length;
    pw.Widget cell(String v, int i, int row, bool total) => pw.Padding(
      padding: pw.EdgeInsets.symmetric(horizontal: _p(12), vertical: _p(10)),
      child: text(
        v,
        ts(14, w: total ? 700 : (i == n - 1 ? 600 : 400), color: v.startsWith('(') && v.endsWith(')') ? neg : null),
        align: i > 0 ? pw.TextAlign.right : pw.TextAlign.left,
      ),
    );
    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(color: deep),
        children: [
          for (var i = 0; i < n; i++)
            pw.Padding(
              padding: pw.EdgeInsets.symmetric(horizontal: _p(14), vertical: _p(11)),
              child: text(t.columns[i].toUpperCase(), ts(11, w: 600, color: Colors.white, spacing: .66), align: i > 0 ? pw.TextAlign.right : pw.TextAlign.left),
            ),
        ],
      ),
      if (t.rows.isEmpty)
        pw.TableRow(children: [cell(t.empty ?? 'None', 0, 0, false), for (var i = 1; i < n; i++) pw.SizedBox()]),
      for (var r = 0; r < t.rows.length; r++)
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: r.isOdd ? tint : PdfColors.white,
            border: pw.Border(
              top: t.totalRows.contains(r) ? pw.BorderSide(color: deep, width: _p(1.5)) : pw.BorderSide(color: line, width: _p(1)),
            ),
          ),
          children: [for (var i = 0; i < n; i++) cell(i < t.rows[r].length ? t.rows[r][i] : '', i, r, t.totalRows.contains(r))],
        ),
    ];
    // `table-layout: auto`: figures take the room they need and the first column takes the rest.
    final widths = <int, pw.TableColumnWidth>{0: const pw.FlexColumnWidth(), for (var i = 1; i < n; i++) i: const pw.IntrinsicColumnWidth()};
    final head = <pw.Widget>[
      if (t.heading != null) pw.Padding(padding: pw.EdgeInsets.only(bottom: _p(8)), child: text(t.heading!, ts(14, w: 600))),
      if (t.label != null) pw.Padding(padding: pw.EdgeInsets.only(bottom: _p(4)), child: text(t.label!, ts(12, w: 600))),
    ];
    // A short table keeps its rounded outline; a long one may run over pages, so it is left as rows that split.
    if (t.rows.length <= 18) {
      return [
        ...head,
        pw.Container(
          decoration: pw.BoxDecoration(
            borderRadius: pw.BorderRadius.circular(_p(12)),
            border: pw.Border.all(color: _over(_ink, .12), width: _p(1)),
          ),
          child: pw.ClipRRect(
            horizontalRadius: _p(12),
            verticalRadius: _p(12),
            child: pw.Table(columnWidths: widths, children: rows),
          ),
        ),
      ];
    }
    return [
      ...head,
      pw.Table(
        columnWidths: widths,
        border: pw.TableBorder(
          left: pw.BorderSide(color: _over(_ink, .12), width: _p(1)),
          right: pw.BorderSide(color: _over(_ink, .12), width: _p(1)),
          bottom: pw.BorderSide(color: _over(_ink, .12), width: _p(1)),
        ),
        children: rows,
      ),
    ];
  }

  List<pw.Widget> part(DocPart x) => switch (x) {
    DPTable t => table(t),
    DPTotals t => [pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [totals(t.totals)])],
    DPAfter a => [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: a.notes == null
                ? pw.SizedBox()
                : pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [text('Note', ts(12, w: 600)), gap(4), text(a.notes!, ts(12.5, color: k.muted))],
                  ),
          ),
          if (a.totals.isNotEmpty) ...[gap(16), totals(a.totals)],
        ],
      ),
    ],
    DPCard c => [
      pw.Container(
        width: double.infinity,
        padding: pw.EdgeInsets.symmetric(horizontal: _p(14), vertical: _p(12)),
        decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(_p(10))),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (c.label != null) pw.Padding(padding: pw.EdgeInsets.only(bottom: _p(4)), child: text(c.label!, ts(12, w: 600))),
            text(c.text, c.big ? ts(18, w: 600, height: 24 / 18) : ts(14)),
          ],
        ),
      ),
    ],
    DPCards c => [
      for (var i = 0; i < c.items.length; i += 3) ...[
        if (i > 0) gap(12),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var j = i; j < i + 3; j++) ...[
              if (j > i) gap(12),
              pw.Expanded(
                child: j >= c.items.length
                    ? pw.SizedBox()
                    : pw.Container(
                        padding: pw.EdgeInsets.symmetric(horizontal: _p(14), vertical: _p(12)),
                        decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(_p(10))),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [text(c.items[j].$1, ts(12, w: 600)), gap(4), text(c.items[j].$2, ts(20, w: 600, height: 28 / 20))],
                        ),
                      ),
              ),
            ],
          ],
        ),
      ],
    ],
    DPText s => [
      switch (s.kind) {
        'h3' => pw.Padding(padding: pw.EdgeInsets.only(bottom: _p(8)), child: text(s.text, ts(14, w: 600))),
        'label' => pw.Padding(padding: pw.EdgeInsets.only(bottom: _p(4)), child: text(s.text, ts(12, w: 600))),
        'soft' => text(s.text, ts(14, color: k.muted)),
        'gap16' => gap(16),
        _ => text(s.text, ts(14)),
      },
    ],
    DPGroup g => [
      for (final (i, p) in g.parts.indexed) ...[if (i > 0 && g.gap > 0) gap(g.gap), ...part(p)],
    ],
  };

  // ── Footer.
  final contact = Map.from(sheet['contact'] ?? const {});
  pw.Widget glyph(String g) => pw.Container(
    width: _p(22),
    height: _p(22),
    decoration: pw.BoxDecoration(color: deep, borderRadius: pw.BorderRadius.circular(_p(5))),
    alignment: pw.Alignment.center,
    child: pw.SvgImage(
      svg:
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="${docGlyphs[g]}" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
      width: _p(13),
      height: _p(13),
    ),
  );
  final foot = pw.Container(
    margin: pw.EdgeInsets.symmetric(horizontal: _p(40)),
    padding: pw.EdgeInsets.fromLTRB(0, _p(18), 0, _p(20)),
    decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: deep, width: _p(1.5)))),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (sheet['thanks'] != null) ...[text('${sheet['thanks']}', ts(14, w: 600)), gap(4)],
                  if (sheet['terms'] != null) text('${sheet['terms']}', ts(12, color: k.muted)),
                ],
              ),
            ),
            gap(28),
            pw.SizedBox(
              width: _p(250),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (final (i, (g, v)) in [
                    ('mail', '${contact['email'] ?? ''}'),
                    ('phone', List.from(contact['phones'] ?? const []).join(' · ')),
                    ('pin', '${contact['address'] ?? ''}'),
                  ].indexed) ...[
                    if (i > 0) gap(7),
                    pw.Row(children: [glyph(g), gap(9), pw.Expanded(child: text(v, ts(12)))]),
                  ],
                ],
              ),
            ),
          ],
        ),
        gap(14),
        text('${sheet['footLine'] ?? ''}', ts(11, color: k.muted)),
      ],
    ),
  );

  final stamp = sheet['stamp'] == null
      ? null
      : pw.Padding(
          padding: pw.EdgeInsets.only(left: _p(64), top: _p(10), bottom: _p(10)),
          child: pw.Transform.rotateBox(
            angle: 10 * 3.14159265 / 180,
            child: pw.Opacity(
              opacity: .85,
              child: pw.Container(
                padding: pw.EdgeInsets.symmetric(horizontal: _p(14), vertical: _p(2)),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  border: pw.Border.all(color: _c(mark), width: _p(3)),
                  borderRadius: pw.BorderRadius.circular(_p(10)),
                ),
                child: text('${sheet['stamp']}', ts(30, w: 700, color: mark, spacing: 3.6)),
              ),
            ),
          ),
        );

  final doc = pw.Document(title: '${sheet['title'] ?? 'Document'}', author: '${sheet['name'] ?? 'Zulhaco'}');
  final margin = 10 * PdfPageFormat.mm;
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4.copyWith(marginLeft: margin, marginRight: margin, marginTop: margin, marginBottom: margin),
        theme: pw.ThemeData.withFont(base: fonts.w400, bold: fonts.w700),
      ),
      // Every block sits on the tinted sheet, so the sheet ends where the document ends, as in the website's file.
      build: (_) => [
        for (final w in [
          pw.Padding(
            padding: pw.EdgeInsets.fromLTRB(_p(40), _p(36), _p(40), _p(26)),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [pw.SizedBox(width: _p(250), child: panelCol), gap(34), pw.Expanded(child: headCol)],
            ),
          ),
          for (final (i, b) in body.indexed) ...[
            if (i > 0) pw.SizedBox(height: _p(20)),
            for (final w in part(b)) pw.Padding(padding: pw.EdgeInsets.symmetric(horizontal: _p(40)), child: w),
          ],
          pw.SizedBox(height: _p(20)),
          ?stamp,
          pw.Inseparable(child: foot), // `break-inside: avoid`
        ])
          pw.DecoratedBox(decoration: pw.BoxDecoration(color: tint), child: pw.SizedBox(width: double.infinity, child: w)),
      ],
    ),
  );
  return doc.save();
}

/// The body of a business document (documentData: {columns, rows, totals, notes}) as parts, as DocumentView draws it.
List<DocPart> documentParts(Map d) {
  final rows = [
    for (final r in List<List>.from(d['rows'] ?? const [])) [for (final x in r) '$x'],
  ];
  final totals = [
    for (final t in List<List>.from(d['totals'] ?? const [])) ('${t[0]}', '${t[1]}', t[2] == true),
  ];
  return [
    if (rows.isNotEmpty) DPTable([for (final x in List.from(d['columns'] ?? const [])) '$x'], rows),
    if (totals.isNotEmpty || d['notes'] != null) DPAfter(notes: d['notes'] == null ? null : '${d['notes']}', totals: totals),
  ];
}

/// The finance statements' blocks (table, totals, badge) as parts.
List<DocPart> statementParts(List<Map> blocks) => [
  for (final b in blocks)
    switch ('${b['kind']}') {
      'totals' => DPTotals([for (final t in List<List>.from(b['totals'] ?? const [])) ('${t[0]}', '${t[1]}', t[2] == true)]),
      'badge' => DPText('${b['label']}', kind: 'label'),
      _ => DPTable(
        [for (final x in List.from(b['columns'] ?? const [])) '$x'],
        [
          for (final r in List<List>.from(b['rows'] ?? const [])) [for (final x in r) '$x'],
        ],
        heading: b['heading'] == null ? null : '${b['heading']}',
        totalRows: {for (final i in List.from(b['totalRows'] ?? const [])) (i as num).toInt()},
      ),
    },
];

/// The monthly books' blocks (lib/core/books-view.js: cards, labels and sections of parts) as parts.
List<DocPart> booksParts(List<Map> blocks) {
  DocPart part(Map p) {
    DPTable table({String? label}) => DPTable(
      [for (final x in List.from(p['columns'] ?? const [])) '$x'],
      [
        for (final r in List<List>.from(p['rows'] ?? const [])) [for (final x in r) '$x'],
      ],
      label: label,
      empty: '${p['empty'] ?? 'None'}',
    );
    return switch ('${p['kind']}') {
      'soft' => DPText('${p['text']}', kind: 'soft'),
      'meta' => DPGroup([
        for (final m in List<List>.from(p['items'] ?? const [])) ...[DPText('${m[0]}'), DPText('${m[1]}')],
      ]),
      _ when p['label'] != null => DPGroup([table(label: '${p['label']}'), const DPText('', kind: 'gap16')]),
      _ => table(),
    };
  }

  return [
    for (final b in blocks)
      switch ('${b['kind']}') {
        'cards' => DPCards([for (final x in List<Map>.from(b['items'] ?? const [])) ('${x['label']}', '${x['value']}')]),
        'label' => DPText('${b['text']}', kind: 'label'),
        _ => DPGroup([DPText('${b['heading']}', kind: 'h3'), for (final p in List<Map>.from(b['parts'] ?? const [])) part(p)]),
      },
  ];
}

/// A job label as a 100 × 150 mm page (6 mm margins): the division, the big reference, four lines and the QR code.
Future<Uint8List> buildLabelPdf(Map l) async {
  final fonts = await _Fonts.load();
  final world = '${l['world'] ?? 'group'}';
  final k = DocColors.of(world);
  final logo = await rootBundle.loadString('assets/brand/logo-$world.svg');
  final deep = _c(k.deep);
  // On the label page 1px is 1/96 inch, the printer's own scale.
  const px = 72 / 96;
  pw.TextStyle ts(double size, {int w = 400, Color? color}) =>
      pw.TextStyle(font: fonts.of(w), fontSize: size * px, color: color == null ? deep : _c(color));
  final doc = pw.Document(title: 'Job label ${l['ref'] ?? ''}');
  doc.addPage(
    pw.Page(
      pageFormat: const PdfPageFormat(100 * PdfPageFormat.mm, 150 * PdfPageFormat.mm, marginAll: 6 * PdfPageFormat.mm),
      theme: pw.ThemeData.withFont(base: fonts.w400, bold: fonts.w700),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: [
              pw.SvgImage(svg: logo, height: 28 * px),
              pw.SizedBox(width: 8 * px),
              pw.Text('${l['name'] ?? ''}', style: ts(14, w: 600)),
            ],
          ),
          pw.SizedBox(height: 14 * px),
          pw.Text('${l['ref'] ?? ''}', style: ts(30, w: 700).copyWith(letterSpacing: -0.6 * px)),
          pw.SizedBox(height: 14 * px),
          for (final x in List<List>.from(l['lines'] ?? const []))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4 * px),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(width: 56 * px, child: pw.Text('${x[0]}', style: ts(14, color: k.muted))),
                  pw.SizedBox(width: 14 * px),
                  pw.Expanded(child: pw.Text('${x[1]}', style: ts(14, w: 500))),
                ],
              ),
            ),
          pw.SizedBox(height: 18 * px),
          pw.Center(
            child: pw.BarcodeWidget(
              barcode: Barcode.qrCode(),
              data: '${l['url']}',
              width: 150 * px,
              height: 150 * px,
              color: PdfColor.fromInt(0xFF0C1D32),
              drawText: false,
            ),
          ),
          pw.SizedBox(height: 6 * px),
          pw.Center(child: pw.Text('Scan to open this job', style: ts(12, color: k.muted))),
        ],
      ),
    ),
  );
  return doc.save();
}
