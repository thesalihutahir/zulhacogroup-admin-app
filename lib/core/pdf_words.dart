import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

/// The words of a PDF and where they stand, read on this phone: the file itself is not sent anywhere. Each piece is
/// [x, y, width, text] with y counted from the top of the page, as the website's own reader gives them.

/// The file needs a password ([wrong]: the one given did not open it).
class PdfLocked implements Exception {
  const PdfLocked(this.wrong);
  final bool wrong;
}

Future<List<List<List<Object>>>> pdfWords(Uint8List bytes, {String? password}) async {
  await pdfrxFlutterInitialize();
  PdfDocument doc;
  var asked = false;
  try {
    doc = await PdfDocument.openData(bytes, passwordProvider: () {
      if (asked || (password ?? '').isEmpty) return null;
      asked = true;
      return password;
    });
  } on PdfPasswordException {
    throw PdfLocked((password ?? '').isNotEmpty);
  }
  try {
    final pages = <List<List<Object>>>[];
    for (final page in doc.pages) {
      final t = await page.loadText();
      pages.add(t == null ? [] : piecesOf(t.fullText, [for (final r in t.charRects) (r.left, r.bottom, r.right, r.top)], page.height));
    }
    return pages;
  } finally {
    await doc.dispose();
  }
}

/// Joins letters that stand next to each other into pieces. [boxes]: (left, bottom, right, top) of each letter, from
/// the bottom of the page.
List<List<Object>> piecesOf(String text, List<(double, double, double, double)> boxes, double pageHeight) {
  final out = <List<Object>>[];
  var word = StringBuffer();
  var bottoms = <double>[];
  double left = 0, right = 0, tall = 0;
  void close() {
    final s = word.toString().trim();
    if (s.isNotEmpty) {
      bottoms.sort(); // letters such as g and p hang below the line, so the middle one tells where the line is
      out.add([_two(left), _two(pageHeight - bottoms[bottoms.length ~/ 2]), _two(right - left), s]);
    }
    word = StringBuffer();
    bottoms = [];
    tall = 0;
  }

  final n = text.length < boxes.length ? text.length : boxes.length;
  for (var i = 0; i < n; i++) {
    final ch = text[i];
    if (ch == '\n' || ch == '\r') {
      close();
      continue;
    }
    if (ch.trim().isEmpty) {
      if (bottoms.isNotEmpty) word.write(' ');
      continue;
    }
    final (l, b, r, t) = boxes[i];
    if (bottoms.isNotEmpty) {
      final size = tall > t - b ? tall : t - b;
      final line = bottoms.last;
      if (l - right > size * .9 || l < left - 1 || (b - line).abs() > size * .9) close();
    }
    if (bottoms.isEmpty) left = right = l;
    word.write(ch);
    bottoms.add(b);
    if (r > right) right = r;
    if (t - b > tall) tall = t - b;
  }
  close();
  return out;
}

double _two(double v) => (v * 100).round() / 100;
