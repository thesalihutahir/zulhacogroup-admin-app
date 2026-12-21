// Scratch tool: builds the A4 PDF of a fixture so it can be compared with the website's download.
//   flutter test test/pdf_tool.dart --dart-define=IN=fixture.json --dart-define=MODE=doc|pay|books|statement|report|label --dart-define=OUT=/tmp/x.pdf
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zulhaco_admin/ui/doc_pdf.dart';

const input = String.fromEnvironment('IN');
const mode = String.fromEnvironment('MODE', defaultValue: 'doc');
const out = String.fromEnvironment('OUT', defaultValue: '/tmp/doc.pdf');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('pdf', () async {
    if (input.isEmpty) return;
    final d = Map<String, dynamic>.from(jsonDecode(File(input).readAsStringSync()) as Map);
    final bytes = switch (mode) {
      'label' => await buildLabelPdf(d),
      'books' => await buildDocPdf(Map.from(d['sheet']), booksParts(List<Map>.from(d['blocks']))),
      'statement' => await buildDocPdf(Map.from(d['statement']['sheet']), statementParts(List<Map>.from(d['statement']['blocks']))),
      'report' => await buildDocPdf(Map.from(d['sheet']), [
        DPTable(List<String>.from(d['table']['columns']), [for (final r in List.from(d['table']['rows'])) List<String>.from(r)]),
        if ('${d['comment']}'.isNotEmpty) DPCard('Division comment', '${d['comment']}'),
      ]),
      _ => await buildDocPdf(Map.from(d['doc']['sheet']), [
        ...documentParts(Map.from(d['doc'])),
        if (d['deductions'] != null) ...[
          DPTable(const ['Deductions', 'Amount'], [for (final r in List<List>.from(d['deductions'])) [for (final x in r) '$x']]),
          DPTotals([('Net pay', '${d['netPay']}', true)]),
        ],
      ]),
    };
    File(out).writeAsBytesSync(bytes);
  });
}
