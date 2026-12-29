// Commas and kobo in every money box: what is shown while typing, and exactly what is saved.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/core/format.dart';
import 'package:zulhaco_admin/ui/forms.dart';

TextEditingValue at(String marked) {
  final i = marked.indexOf('|');
  return TextEditingValue(text: marked.replaceFirst('|', ''), selection: TextSelection.collapsed(offset: i));
}

String typed(String before, String after) {
  final v = const MoneyTyping().formatEditUpdate(at(before), at(after));
  return v.text.replaceRange(v.selection.end, v.selection.end, '|');
}

void main() {
  test('amounts are written with commas, and both kobo digits when there are any', () {
    expect(naira(23004756.75), '₦23,004,756.75');
    expect(naira(1250.5), '₦1,250.50');
    expect(naira(45000), '₦45,000');
    expect(naira(-500.5), '−₦500.50');
    expect(naira(0.1 + 0.2), '₦0.30');
    expect(naira(1999.999), '₦2,000');
    expect(naira(null), '₦0');
    expect(naira2(45000), '₦45,000.00');
  });

  test('commas appear while typing and the cursor stays where the person is', () {
    expect(typed('230|', '2300|'), '2,300|');
    expect(typed('23,004,756.7|', '23,004,756.75|'), '23,004,756.75|');
    expect(typed('23,004,756.75|', '23,004,756.759|'), '23,004,756.75|');
    expect(typed('23,004|,756', '23,0048|,756'), '230,048|,756');
    expect(typed('1|,000', '|,000'), '|000');
    expect(typed('|', '.|'), '0.|');
    expect(typed('0|', '05|'), '5|');
    expect(typed('|', '₦1,234,567.8|'), '1,234,567.8|');
  });

  test('typed kobo is read back exactly', () {
    for (final (t, kobo) in [('23,004,756.75', 2300475675), ('0.29', 29), ('1,001.15', 100115), ('8.95', 895), ('9,999,999,999.99', 999999999999)]) {
      expect((moneyOf(t) * 100).round(), kobo);
      expect(naira(kobo / 100), '₦$t');
    }
  });

  testWidgets('a money box shows a saved amount, a typed one and a filled-in one the same way', (tester) async {
    final t = TextEditingController(text: '1250.5');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [ZInput(controller: t, money: true), const TextField(key: Key('other'))]))));
    expect(t.text, '1,250.50');
    await tester.enterText(find.byType(TextField).first, '23004756.7');
    expect(t.text, '23,004,756.7');
    await tester.tap(find.byKey(const Key('other')));
    await tester.pump();
    expect(t.text, '23,004,756.70');
    t.text = '88200';
    expect(t.text, '88,200');
  });

  test('every box with ₦ in its label or hint is a money box', () {
    final bad = <String>[];
    for (final f in Directory('lib/screens').listSync().whereType<File>()) {
      for (final line in f.readAsStringSync().split('\n')) {
        if (line.contains('ZInput(') && line.contains('₦') && !line.contains('money: true')) bad.add('${f.path}: ${line.trim()}');
        if (RegExp(r"₦'? ?\+|₦\$\{").hasMatch(line)) bad.add('${f.path}: use naira(): ${line.trim()}');
      }
    }
    expect(bad, isEmpty);
  });
}
