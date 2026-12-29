import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/screens/company_settings.dart';
import 'package:zulhaco_admin/ui/forms.dart';
import 'package:zulhaco_admin/ui/kit.dart';
import 'package:zulhaco_admin/ui/rows.dart';

import 'finance_fixtures.dart';
import 'open_app.dart';

Map<String, Object> _data({Map<String, dynamic> settings = const {}, bool biz = true, bool tech = true}) {
  final d = systemData['/api/app/settings'] as Map;
  return {
    '/api/app/settings': {
      ...d,
      'allow': {'biz': biz, 'tech': tech},
      'settings': {...d['settings'] as Map, ...settings},
    },
    'POST /api/admin/settings': {'ok': true},
  };
}

Map _pay({Map methods = const {}, bool divided = false}) => {
      'methods': {'transfer': true, 'ussd': true, 'card': true, 'account': false, 'bank': false, 'googlePay': false, ...methods},
      'useSubaccounts': divided,
      'feeBearer': 'account',
      'subaccounts': {'prints': 'ACCT_1'},
    };
Finder _sw(String title) => find.descendant(of: find.widgetWithText(Item, title), matching: find.byType(ZSwitch));
Future<void> _edit(WidgetTester t, String part) async {
  await t.scrollUntilVisible(find.text(part), 200, scrollable: find.byType(Scrollable).last);
  final whole = find.ancestor(of: find.text(part), matching: find.byType(Column)).first;
  await tapOn(t, find.descendant(of: whole, matching: find.widgetWithText(ZButton, 'Edit')));
}
Future<void> _type(WidgetTester t, String label, String text) async {
  final box = find.descendant(of: find.widgetWithText(Field, label), matching: find.byType(EditableText));
  await t.ensureVisible(box);
  await t.enterText(box, text);
}

Future<void> _save(WidgetTester t) async {
  await tapOn(t, find.widgetWithText(ZButton, 'Save'));
  await t.pump(const Duration(seconds: 5)); // the toast
  await t.pumpAndSettle();
}

void main() {
  test('opening hours in words', () {
    const w = [540, 1020];
    expect(hoursRows({'0': null, '1': w, '2': w, '3': w, '4': w, '5': [540, 750], '6': w}), [
      ('Monday to Thursday', '9:00 AM to 5:00 PM'),
      ('Friday', '9:00 AM to 12:30 PM'),
      ('Saturday', '9:00 AM to 5:00 PM'),
      ('Sunday', 'Closed'),
    ]);
    expect(hoursRows({}), [('Monday to Sunday', 'Closed')]);
  });

  testWidgets('Company details: read first, and each part saves only itself', (t) async {
    await openApp(t, '/admin/settings/company', over: _data());
    expect(find.text('09061753717, 07036030662'), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    await _edit(t, 'Contacts');
    await _type(t, 'Phone numbers (one per line)', '0801\n\n0802 ');
    await _save(t);
    expect(posts.single.$1, '/api/admin/settings');
    expect(posts.single.$2.keys, unorderedEquals(['phones', 'whatsapp', 'email', 'address']));
    expect(posts.single.$2['phones'], ['0801', '0802']);
    expect(find.byType(EditableText), findsNothing);
    posts.clear();
    await _edit(t, 'Opening hours');
    await tapOn(t, find.byType(ZSwitch).last); // Sunday
    await _save(t);
    expect(posts.single.$2.keys, unorderedEquals(['schedule', 'hoursText']));
    expect(posts.single.$2['schedule']['0'], [540, 1020]);
    expect(posts.single.$2['schedule']['5'], [540, 750]);
  });

  testWidgets('Ways to pay: a switch sends itself alone', (t) async {
    await openApp(t, '/admin/settings/payments', over: _data(settings: {'payments': _pay()}));
    await tapOn(t, _sw('Own account number'));
    expect(posts.single.$2, {'payments': {'methods': {'account': true}}});
    await tapOn(t, _sw('Donations'));
    expect(posts.last.$2, {'donationsEnabled': true});
    expect(t.widget<ZSwitch>(_sw('Google Pay')).onChanged, isNotNull);
    await openApp(t, '/admin/settings/payments', over: _data(settings: {'payments': _pay(methods: {'card': false, 'account': true}, divided: true)}));
    expect(t.widget<ZSwitch>(_sw('Google Pay')).onChanged, isNull); // it charges a card
    expect(t.widget<ZSwitch>(_sw('Own account number')).onChanged, isNull); // one number cannot say which division it pays
    expect(t.widget<ZSwitch>(_sw('Own account number')).value, isFalse);
    await t.scrollUntilVisible(find.text('ACCT_1'), 200, scrollable: find.byType(Scrollable).last);
    await _edit(t, 'Division accounts');
    await _type(t, 'Zulhaco Apparel', ' ACCT_2 ');
    await _save(t);
    expect(posts.single.$2, {
      'payments': {
        'feeBearer': 'account',
        'subaccounts': {'prints': 'ACCT_1', 'apparel': 'ACCT_2'},
      }
    });
  });

  testWidgets('a refused switch goes back', (t) async {
    await openApp(t, '/admin/settings/payments', over: {
      ..._data(settings: {'payments': _pay()}),
      'POST /api/admin/settings': (403, {'error': 'You cannot change: payments.'}),
    });
    await tapOn(t, _sw('Own account number'));
    expect(t.widget<ZSwitch>(_sw('Own account number')).value, isFalse);
    expect(find.text('You cannot change: payments.'), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('Bank accounts, VAT and deposit', (t) async {
    await openApp(t, '/admin/settings/payments', over: _data());
    await t.scrollUntilVisible(find.text('None yet'), 200, scrollable: find.byType(Scrollable).last);
    await _edit(t, 'Bank accounts on invoices');
    await tapOn(t, find.text('Add an account'));
    final boxes = find.byType(EditableText);
    expect(boxes, findsNWidgets(6));
    await tapOn(t, find.widgetWithText(ZButton, 'Remove').first);
    expect(boxes, findsNWidgets(3));
    for (final (i, x) in ['Moniepoint', 'Test Prints', '0001112223'].indexed) {
      await t.enterText(boxes.at(i), x);
    }
    await _save(t);
    expect(posts.single.$2, {
      'bankDetails': [
        {'bank': 'Moniepoint', 'accountName': 'Test Prints', 'accountNumber': '0001112223'}
      ]
    });
    posts.clear();
    await _edit(t, 'VAT and deposit');
    await _type(t, 'VAT (%)', '7.5');
    await _save(t);
    expect(posts.single.$2, {'vatRate': 7.5, 'vatNumber': '', 'depositPercent': null});
  });

  testWidgets('Rules and limits: the technical parts show to the technical account only', (t) async {
    await openApp(t, '/admin/settings/rules', over: _data(tech: false));
    expect(find.text('Up to ₦250,000'), findsOneWidget);
    expect(find.text('Second step at sign-in'), findsNothing);
    expect(find.text('Parts in use'), findsNothing);
    await _edit(t, 'Spending without asking');
    await _type(t, 'CFO, up to (₦)', '300,000');
    await _save(t);
    expect(posts.single.$2, {
      'spendLimits': {'staffUpTo': 20000, 'eitherDirectorUpTo': 50000, 'cfoUpTo': 300000}
    });
    await openApp(t, '/admin/settings/rules', over: _data(biz: false));
    expect(find.text('Only the CEO or CFO can change this.'), findsNWidgets(2));
    await t.scrollUntilVisible(_sw('Payroll'), 200, scrollable: find.byType(Scrollable).last);
    await tapOn(t, _sw('Payroll'));
    expect(posts.single.$2, {'modules': {'payroll': false}});
  });

  testWidgets('Low money warning: typed with commas, saved as a number, absent on an older website', (t) async {
    await openApp(t, '/admin/settings/rules', over: _data());
    expect(find.text('Low money warning'), findsNothing);
    await openApp(t, '/admin/settings/rules', over: _data(settings: {'lowMoneyBelow': 0}));
    await _edit(t, 'Low money warning');
    await _type(t, 'Warn when the total is under (₦)', '1500000.50');
    expect(find.text('1,500,000.50'), findsOneWidget);
    await _save(t);
    expect(posts.single.$2, {'lowMoneyBelow': 1500000.5});
    await openApp(t, '/admin/settings/rules', over: _data(settings: {'lowMoneyBelow': 500000}));
    await t.scrollUntilVisible(find.text('₦500,000'), 200, scrollable: find.byType(Scrollable).last);
  });

  testWidgets('Gmail copies of company emails are switched on', (t) async {
    await openApp(t, '/admin/settings/rules', over: _data(settings: {'mailCopies': false}));
    await t.scrollUntilVisible(_sw('Send copies to Gmail'), 200, scrollable: find.byType(Scrollable).last);
    await tapOn(t, _sw('Send copies to Gmail'));
    expect(posts.single.$2, {'mailCopies': true});
  });

  testWidgets('the short lists lead on, and Staff leads to Staff details', (t) async {
    await openApp(t, '/admin/settings');
    await tapOn(t, find.text('Records'));
    expect(find.text('Who did what'), findsOneWidget);
    await openApp(t, '/admin/users');
    await t.scrollUntilVisible(find.text('Staff details'), 200, scrollable: find.byType(Scrollable).last);
  });

  testWidgets('large text and dark mode still fit', (t) async {
    for (final p in ['company', 'payments', 'rules']) {
      await openApp(t, '/admin/settings/$p', over: _data(settings: {'payments': _pay(divided: true)}), scale: 1.4, b: Brightness.dark);
      expect(t.takeException(), isNull, reason: p);
      await _edit(t, const {'company': 'Opening hours', 'payments': 'Division accounts', 'rules': 'Reply times'}[p]!);
      expect(t.takeException(), isNull, reason: '$p, editing');
    }
  });
}
