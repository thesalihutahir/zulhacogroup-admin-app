import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:zulhaco_admin/core/pdf_words.dart';

/// Reading the words of a bank statement PDF on the phone, on a made-up page.
void main() {
  late Directory dir;
  setUpAll(() {
    dir = Directory.systemTemp.createTempSync('pdfwords');
    Pdfrx.cacheDirectoryPath = dir.path;
  });
  tearDownAll(() => dir.deleteSync(recursive: true));

  test('letters become pieces: a space stays inside, a column gap splits', () {
    (double, double, double, double) box(double x, [double b = 700]) => (x, b, x + 5, b + 8);
    // "Ab c" on one line, "9" far to the right, "z" on the next line
    final p = piecesOf('Ab c9z', [box(10), box(15), box(20), box(25), box(120), box(10, 680)], 800);
    expect(p, [
      [10, 100, 20, 'Ab c'],
      [120, 100, 5, '9'],
      [10, 120, 5, 'z'],
    ]);
  });

  test('a real PDF gives each word group its place from the top', () async {
    final doc = pw.Document()
      ..addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Stack(children: [
          pw.Positioned(left: 40, top: 100, child: pw.Text('Transfer from Musa', style: const pw.TextStyle(fontSize: 10))),
          pw.Positioned(left: 400, top: 100, child: pw.Text('22,500.00', style: const pw.TextStyle(fontSize: 10))),
          pw.Positioned(left: 40, top: 130, child: pw.Text('Bank charge', style: const pw.TextStyle(fontSize: 10))),
        ]),
      ));
    final page = (await pdfWords(await doc.save())).single;
    expect([for (final p in page) p[3]], ['Transfer from Musa', '22,500.00', 'Bank charge']);
    expect(page[0][0] as double, closeTo(40, 2));
    expect(page[1][0] as double, closeTo(400, 2));
    expect((page[1][1] as double) - (page[0][1] as double), closeTo(0, 3)); // the same line
    expect((page[2][1] as double) - (page[0][1] as double), closeTo(30, 3));
  });
}
