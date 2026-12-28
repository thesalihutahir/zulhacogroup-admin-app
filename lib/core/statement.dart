/// Reading a bank statement CSV, as lib/core/records.js does on the website (parseCsv, detectColumns, statementLines).
library;

List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var q = false;
  final s = text.startsWith('\uFEFF') ? text.substring(1) : text;
  bool filled(List<String> r) => r.any((c) => c.trim().isNotEmpty);
  for (var i = 0; i < s.length; i++) {
    final ch = s[i];
    if (q) {
      if (ch == '"' && i + 1 < s.length && s[i + 1] == '"') {
        cell.write('"');
        i++;
      } else if (ch == '"') {
        q = false;
      } else {
        cell.write(ch);
      }
    } else if (ch == '"') {
      q = true;
    } else if (ch == ',') {
      row.add(cell.toString());
      cell.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
      row.add(cell.toString());
      if (filled(row)) rows.add(row);
      row = [];
      cell.clear();
    } else {
      cell.write(ch);
    }
  }
  row.add(cell.toString());
  if (filled(row)) rows.add(row);
  return rows;
}

const _mon = {'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, 'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12};
String _pad(Object n) => '$n'.padLeft(2, '0');
String _year(String y) => y.length == 2 ? '20$y' : y;

/// A statement date as YYYY-MM-DD. Nigerian banks write the day first (01/12/2026 is 1 December).
String? parseStatementDate(String? v) {
  final t = (v ?? '').trim();
  RegExpMatch? m;
  if ((m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(t)) != null) return '${m![1]}-${_pad(m[2]!)}-${_pad(m[3]!)}';
  if ((m = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})').firstMatch(t)) != null) return '${_year(m![3]!)}-${_pad(m[2]!)}-${_pad(m[1]!)}';
  m = RegExp(r'^(\d{1,2})[\s-]([A-Za-z]{3})[a-z]*[\s\-,]+(\d{2,4})').firstMatch(t);
  if (m != null && _mon[m[2]!.toLowerCase()] != null) return '${_year(m[3]!)}-${_pad(_mon[m[2]!.toLowerCase()]!)}-${_pad(m[1]!)}';
  m = RegExp(r'^([A-Za-z]{3})[a-z]*\s+(\d{1,2}),?\s+(\d{4})').firstMatch(t);
  if (m != null && _mon[m[1]!.toLowerCase()] != null) return '${m[3]}-${_pad(_mon[m[1]!.toLowerCase()]!)}-${_pad(m[2]!)}';
  return null;
}

/// "₦1,250.50", "(500.00)", "-500", "1,000.00 CR" as a number, or null when empty.
num? parseStatementAmount(String? v) {
  var t = (v ?? '').trim();
  if (t.isEmpty || t == '-') return null;
  final neg = RegExp(r'^\(.*\)$').hasMatch(t) || t.startsWith('-') || RegExp(r'\bDR\b', caseSensitive: false).hasMatch(t);
  t = t.replaceAll(RegExp(r'[^\d.]'), '');
  if (t.isEmpty) return null;
  final n = num.tryParse(t);
  return n == null ? null : (neg ? -n : n);
}

final _hints = <String, List<RegExp>>{
  'date': [RegExp(r'^(txn|trans(action)?|posting|value)?\s*date', caseSensitive: false), RegExp('date', caseSensitive: false)],
  'description': [RegExp('narration|description|details|remarks|particulars|memo', caseSensitive: false)],
  'money_in': [
    RegExp(r'^(credit|cr|money in|inflow|deposit|lodgement)s?(\s*amount)?$', caseSensitive: false),
    RegExp('credit|money in|inflow|deposit', caseSensitive: false),
  ],
  'money_out': [
    RegExp(r'^(debit|dr|money out|outflow|withdrawal)s?(\s*amount)?$', caseSensitive: false),
    RegExp('debit|money out|outflow|withdrawal', caseSensitive: false),
  ],
  'amount': [RegExp(r'^amount$', caseSensitive: false), RegExp('amount', caseSensitive: false)],
  'balance': [
    RegExp('balance.*after|closing balance|running balance', caseSensitive: false),
    RegExp('balance(?!.*before)', caseSensitive: false),
  ],
  'reference': [RegExp('ref|reference|session|transaction id', caseSensitive: false)],
};

/// The header row and a guess of which column is which.
({int headerRow, List<String> header, Map<String, int> map}) detectColumns(List<List<String>> rows) {
  final top = rows.take(15).toList();
  final hi = top.indexWhere((r) => r.any((c) => RegExp('date', caseSensitive: false).hasMatch(c)) && r.length >= 3);
  final header = hi >= 0 ? [for (final c in rows[hi]) c.trim()] : <String>[];
  final map = <String, int>{};
  for (final e in _hints.entries) {
    for (final re in e.value) {
      var i = -1;
      for (var idx = 0; idx < header.length; idx++) {
        if (re.hasMatch(header[idx]) && !map.values.contains(idx)) {
          i = idx;
          break;
        }
      }
      if (i >= 0) {
        map[e.key] = i;
        break;
      }
    }
  }
  return (headerRow: hi, header: header, map: map);
}

/// The rows below the header as statement lines {date, description, amount (+in / -out), balance, reference}.
List<Map<String, dynamic>> statementLines(List<List<String>> rows, int headerRow, Map<String, int> map) {
  String? at(List<String> r, String k) => map[k] != null && map[k]! < r.length ? r[map[k]!] : null;
  final out = <Map<String, dynamic>>[];
  for (final r in rows.skip(headerRow + 1)) {
    final date = parseStatementDate(at(r, 'date'));
    if (date == null) continue;
    num? amount;
    if (map['money_in'] != null || map['money_out'] != null) {
      final i = parseStatementAmount(at(r, 'money_in')), o = parseStatementAmount(at(r, 'money_out'));
      amount = (i != null && i != 0 ? i.abs() : 0) - (o != null && o != 0 ? o.abs() : 0);
    } else if (map['amount'] != null) {
      amount = parseStatementAmount(at(r, 'amount'));
    }
    if (amount == null || amount == 0) continue;
    String cut(String? s, int n) {
      final t = (s ?? '').trim();
      return t.length > n ? t.substring(0, n) : t;
    }

    out.add({
      'date': date,
      // Moniepoint ends its words with "/TRF|2MPT...|1842...", which is the reference again
      'description': cut((at(r, 'description') ?? '').replaceFirst(RegExp(r'\s*\/?[A-Z]{2,5}(\|[^\s|]+){2,}\s*$'), ''), 300),
      'amount': (amount * 100).round() / 100,
      'balance': map['balance'] != null ? parseStatementAmount(at(r, 'balance')) : null,
      'reference': cut(at(r, 'reference'), 100),
    });
  }
  return out;
}
