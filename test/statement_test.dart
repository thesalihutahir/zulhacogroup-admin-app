import 'package:flutter_test/flutter_test.dart';
import 'package:zulhaco_admin/core/statement.dart';
import 'package:zulhaco_admin/screens/records.dart';
import 'package:zulhaco_admin/screens/records_more.dart';

void main() {
  test('reads a Moniepoint-style CSV with money in and out', () {
    const csv = 'Account statement\r\n"Date","Narration","Debit","Credit","Balance"\r\n'
        '01/12/2026,"Transfer from Musa, deposit",,"22,500.00","22,500.00"\r\n'
        '03-Dec-2026,Bank charge,50.00,,"22,450.00"\r\n'
        'Total,,,,\r\n';
    final rows = parseCsv(csv);
    expect(rows[2][1], 'Transfer from Musa, deposit');
    final d = detectColumns(rows);
    expect(d.headerRow, 1);
    expect(d.map, {'date': 0, 'description': 1, 'money_in': 3, 'money_out': 2, 'balance': 4});
    final lines = statementLines(rows, d.headerRow, d.map);
    expect(lines.length, 2);
    expect(lines[0], {'date': '2026-12-01', 'description': 'Transfer from Musa, deposit', 'amount': 22500, 'balance': 22500, 'reference': ''});
    expect(lines[1]['date'], '2026-12-03');
    expect(lines[1]['amount'], -50);
  });

  test('Moniepoint: the balance after, and no repeated reference in the words', () {
    const csv = 'Date,Narration,Reference,Debit,Credit,Balance Before,Balance After\n'
        '2026-12-01T09:00:00,Transfer from Musa /TRF|2MPTabc|1842001,REF1,0.00,"22,500.00",0.00,"22,500.00"\n';
    final rows = parseCsv(csv), d = detectColumns(rows);
    expect(d.map['balance'], 6);
    final l = statementLines(rows, d.headerRow, d.map).single;
    expect((l['description'], l['amount'], l['balance'], l['reference']), ('Transfer from Musa', 22500, 22500, 'REF1'));
  });

  test('dates and amounts the way Nigerian banks write them', () {
    expect(parseStatementDate('2026-12-05 10:00'), '2026-12-05');
    expect(parseStatementDate('5/1/26'), '2026-01-05');
    expect(parseStatementDate('Dec 7, 2026'), '2026-12-07');
    expect(parseStatementDate('hello'), isNull);
    expect(parseStatementAmount('(500.00)'), -500);
    expect(parseStatementAmount('1,000.00 DR'), -1000);
    expect(parseStatementAmount('₦1,250.50'), 1250.5);
    expect(parseStatementAmount('-'), isNull);
  });

  test('records money and the Murabaha schedule', () {
    expect(kn(123456), '₦1,234.56');
    expect(nn(-50), '−₦50.00');
    expect(nn('2500'), '₦2,500.00');
    final s = murabahaSchedule(cost: 1000000, profit: 150000, count: 12, firstDue: '2027-01-31');
    expect(s.length, 12);
    expect(s.first.due, '2027-01-31');
    expect(s.last.due, '2027-12-31');
    expect(s.fold<int>(0, (t, x) => t + x.amountKobo), 115000000);
  });
}
