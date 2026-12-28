import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/screens/match.dart';
import 'package:zulhaco_admin/screens/paystack.dart';
import 'package:zulhaco_admin/ui/forms.dart';

import 'money_fixtures.dart';
import 'open_app.dart';

/// The Money section: sending with a second person's yes, refunds, spending, the bank, pay and the division switches.
Future<void> _open(WidgetTester t, String href, {Map<String, Object> over = const {}, double scale = 1, Brightness b = Brightness.light}) =>
    openApp(t, href, over: {...moneyData, ...over}, scale: scale, b: b);

Map _with(String key, Map<String, Object?> change) => {...moneyData[key] as Map, ...change};

Future<void> _type(WidgetTester t, int field, String text) async {
  await t.enterText(find.byType(TextField).at(field), text);
  await t.pumpAndSettle();
}

Future<void> _pick(WidgetTester t, String shown, String option) async {
  await tapOn(t, find.text(shown).last);
  await tapOn(t, find.text(option).last);
}

/// Pages build only what is near the screen, so scroll down to it first.
Future<void> _see(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 150, scrollable: find.byType(Scrollable).first);
  await t.pumpAndSettle();
  expect(f, findsOneWidget);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('Money: the total, where it is, one search over every payment', (t) async {
    await _open(t, '/admin/money');
    expect(find.text('Send money'), findsOneWidget);
    expect(find.byTooltip('Refresh'), findsOneWidget);
    await _open(t, '/admin/money/where');
    expect(find.text('Cash box'), findsOneWidget);
    expect(find.text('Difference'), findsOneWidget);
    await _open(t, '/admin/money/transactions');
    await _type(t, 0, '59,000');
    expect(find.text('Yakubu Musa'), findsOneWidget);
    expect(find.text('Amina Bello'), findsNothing);
  });

  testWidgets('Send money: the bank names the account, the check page, then a second person is asked', (t) async {
    await _open(t, '/admin/money/send', over: {
      'POST /api/admin/transfers': _with('review', {'name': 'AREWA PAPER SUPPLIES LTD', 'id': 'zgt-1'}),
      '/api/app/money/transfer': moneyData['mine']!,
    });
    expect(buttonOf(t, 'Review').onPressed, isNull);
    await _pick(t, 'Choose who', 'AREWA PAPER SUPPLIES LTD');
    expect(find.text('0123 456 789'), findsOneWidget);
    expect(find.text('Name confirmed by the bank'), findsOneWidget);
    expect(posts.single.$2, {'action': 'name', 'accountNumber': '0123456789', 'bankCode': '058'});
    await _type(t, 1, '45000');
    await _type(t, 2, 'Vinyl and ink');
    await tapOn(t, find.text('Review'));
    expect(posts.last.$2['action'], 'review');
    expect(find.text('Check and confirm'), findsOneWidget);
    await _see(t, find.textContaining('so this is not a repeat'));
    await tapOn(t, find.text('Ask for approval'));
    expect(posts.last.$2, {
      'action': 'prepare',
      'accountNumber': '0123456789',
      'bankCode': '058',
      'bankName': 'GTBank',
      'amount': 45000,
      'purpose': 'Vinyl and ink',
      'category': 'Materials and supplies',
      'bill': null,
      'again': false,
    });
    expect(find.text('₦45,000 is waiting for approval'), findsOneWidget);
    expect(find.text('Approve and send'), findsNothing); // never by the person who prepared it
  });

  testWidgets('Send money: a repeat needs a tick, and an unknown account stops it', (t) async {
    await _open(t, '/admin/money/send', over: {
      'POST /api/admin/transfers': _with('review', {
        'name': 'AREWA PAPER SUPPLIES LTD',
        'repeat': {'when': 'yesterday', 'number': 'TR-2026-0009'}
      }),
    });
    await _pick(t, 'Choose who', 'AREWA PAPER SUPPLIES LTD');
    await _type(t, 1, '45000');
    await _type(t, 2, 'Vinyl and ink');
    await tapOn(t, find.text('Review'));
    await _see(t, find.textContaining('already asked to be paid ₦45,000 yesterday (TR-2026-0009)'));
    expect(buttonOf(t, 'Ask for approval').onPressed, isNull);
    await tapOn(t, find.text('This is a different payment'));
    await tapOn(t, find.text('Ask for approval'));
    expect(posts.last.$2['again'], true);

    await _open(t, '/admin/money/send', over: {
      'POST /api/admin/transfers': (400, <String, Object>{'error': 'The bank does not know this account.'}),
    });
    await _pick(t, 'Choose who', 'AREWA PAPER SUPPLIES LTD');
    await _type(t, 1, '45000');
    await _type(t, 2, 'Vinyl and ink');
    expect(find.text('The bank does not know this account.'), findsOneWidget);
    expect(buttonOf(t, 'Review').onPressed, isNull);
  });

  testWidgets('Approving: nothing without the second step, then the code goes with the yes', (t) async {
    await _open(t, '/admin/money/transfer/x', over: {'/api/app/money/transfer': _with('approve', {'needsSecondStep': true})});
    expect(find.text('Approve transfer?'), findsOneWidget);
    expect(buttonOf(t, 'Approve and send').onPressed, isNull);
    await _see(t, find.text('Turn it on'));

    await _open(t, '/admin/money/transfer/x', over: {
      '/api/app/money/transfer': _with('approve', {'needsSecondStep': false, 'canApprove': true, 'completes': true, 'ready': true}),
      'POST /api/admin/transfers': (400, <String, Object>{'error': 'That code is not right.', 'code': 'bad_code'}),
    });
    await tapOn(t, find.text('Approve and send'));
    expect(posts, isEmpty); // asking for the code sends nothing
    await t.enterText(find.byType(TextField).last, '123456');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Approve and send').last);
    expect(posts.last.$2, {'action': 'approve', 'id': 'x', 'code': '123456'});
    expect(find.text('That code is not right.'), findsOneWidget);
  });

  testWidgets('A transfer Paystack has not confirmed is never called received', (t) async {
    await _open(t, '/admin/money/transfer/x', over: {
      '/api/app/money/transfer': _with('mine', {
        'status': 'pending', 'title': '₦45,000 is on its way', 'statusText': 'Being sent', 'canWithdraw': false, 'canCheck': true, 'checked': 'Today, 8:20 AM',
        'steps': [{'title': 'Prepared', 'sub': 'Salihu', 'state': 'done'}, {'title': 'Received', 'sub': 'Only when Paystack confirms it', 'state': 'todo'}],
      }),
    });
    expect(find.text('Being sent'), findsOneWidget);
    await tapOn(t, find.text('Check again'));
    expect(posts.last.$2, {'action': 'check', 'id': 'x'});
    await t.pump(const Duration(seconds: 6)); // the toast
    await t.pumpWidget(const SizedBox()); // stops the page asking again by itself
  });

  testWidgets('Paystack and a refund: never more than was paid, with a reason', (t) async {
    await _open(t, '/admin/finance/payments');
    expect(find.text('Test mode: no real money moves'), findsOneWidget);
    expect(find.text('Zainab Aliyu'), findsOneWidget);
    await _open(t, '/admin/money/refund?payment=ps-ZG8K21', over: {
      '/api/app/money/refund': moneyData['refundOne']!,
      'POST /api/admin/payments': {'message': 'Asked.'},
    });
    await _type(t, 0, '40000');
    await _pick(t, 'Choose a reason', 'Paid twice');
    expect(find.text('Only ₦35,000 can be returned'), findsOneWidget);
    expect(buttonOf(t, 'Ask for approval').onPressed, isNull);
    await _type(t, 0, '20000');
    await tapOn(t, find.text('Ask for approval'));
    expect(posts.single.$2, {'action': 'refund', 'paymentId': 'ps-ZG8K21', 'amount': 20000, 'reason': 'Paid twice'});
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Add an expense: the type comes from the words; approving one', (t) async {
    await _open(t, '/admin/finance/expenses/new', over: {'POST /api/admin/expenses': {'message': 'Saved.'}});
    await _type(t, 0, '7200');
    await _type(t, 1, 'Diesel for the generator');
    expect(find.text('Power and fuel'), findsOneWidget);
    expect(find.text('Chosen from what you typed'), findsOneWidget);
    await tapOn(t, find.text('Save expense'));
    expect(posts.single.$2['expense'],
        {'amount': 7200, 'description': 'Diesel for the generator', 'category': 'Utilities', 'paidFrom': 'cash', 'bill': null});
    await t.pump(const Duration(seconds: 6));

    await _open(t, '/admin/finance/expenses');
    await tapOn(t, find.text('Ten reams of card paper'));
    await tapOn(t, find.text('Approve'));
    expect((posts.single.$2['action'], posts.single.$2['id']), ('approve', 'wait1'));
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Match with the bank: the likely match, and a bank charge recorded', (t) async {
    await _open(t, '/admin/finance/match');
    await tapOn(t, find.text('Match'));
    expect(posts.last.$2, {'action': 'bank.link', 'lineId': '1000-2026-12-26-glge62', 'journalId': 'kano1'});
    await tapOn(t, find.text('Bank charge'));
    await tapOn(t, find.text('Record it').last);
    expect(posts.last.$2,
        {'action': 'bank.post', 'lineId': '1000-2026-12-25-dlzq29', 'account': '6160', 'division': 'group', 'memo': 'Bank charge'});
    await t.pump(const Duration(seconds: 6));
    await _open(t, '/admin/finance/match', over: {'/api/app/finance/match': _with('/api/app/finance/match', {'empty': true, 'left': []})});
    expect(find.text('No bank statement yet'), findsOneWidget);
  });

  testWidgets('Pay for the month: the second step first, then approve with a code', (t) async {
    await _open(t, '/admin/payroll/2026-12-1');
    expect(find.text('Halima Yusuf'), findsOneWidget);
    expect(buttonOf(t, 'Approve').onPressed, isNull);
    await _open(t, '/admin/payroll/2026-12-1', over: {
      '/api/app/payroll/2026-12-1': _with('/api/app/payroll/2026-12-1', {'needsSecondStep': false}),
      'POST /api/admin/payroll': {'message': 'Paystack is paying 3 people.'},
    });
    await tapOn(t, find.text('Approve'));
    expect(find.text('Pay ₦180,000 now?'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '654321');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Approve').last);
    expect(posts.single.$2, {'id': '2026-12-1', 'action': 'run.approve', 'code': '654321'});
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Payroll: the months, who is paid how, a run being prepared', (t) async {
    await _open(t, '/admin/payroll');
    expect(find.text('December pay'), findsOneWidget);
    expect(find.text('Needs approval'), findsOneWidget);
    await tapOn(t, find.text('People'));
    expect(find.text('GTBank, name confirmed'), findsOneWidget);
    expect(find.text('Add pay'), findsWidgets);
    await tapOn(t, find.text('Rules'));
    expect(t.takeException(), isNull);
    final run = (moneyData['/api/app/payroll/2026-12-1'] as Map)['run'] as Map;
    Map<String, Object> as(String status) => {
          '/api/app/payroll/2026-12-1':
              _with('/api/app/payroll/2026-12-1', {'meUid': 'hauwa', 'canPrepare': true, 'canApprove': true, 'run': {...run, 'status': status}}),
          'POST /api/admin/payroll': {'ok': true},
        };
    await _open(t, '/admin/payroll/2026-12-1', over: as('draft'));
    await tapOn(t, find.text('Ask for approval'));
    expect(posts, isEmpty); // it asks "are you sure" first
    await tapOn(t, find.text('Ask for approval').last);
    expect(posts.single.$2, {'id': '2026-12-1', 'action': 'run.submit'});
    await t.pump(const Duration(seconds: 6));
    await _open(t, '/admin/payroll/2026-12-1', over: as('pending_approval'));
    expect(find.text('Approve'), findsNothing); // whoever prepared it cannot approve it, even with the switch
    expect(find.text('Take it back'), findsOneWidget);
  });

  testWidgets('Request form: a division is switched on', (t) async {
    await _open(t, '/admin/settings/divisions');
    await tapOn(t, find.byType(ZSwitch).at(1));
    expect(posts.single.$2, {'division': 'multimedia', 'on': true});
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Every Money screen fits a small phone with large text, light and dark', (t) async {
    for (final (path, b) in [
      ('/admin/money', Brightness.light),
      ('/admin/money/where', Brightness.dark),
      ('/admin/money/send', Brightness.light),
      ('/admin/finance/payments', Brightness.dark),
      ('/admin/finance', Brightness.light),
      ('/admin/finance/invoices', Brightness.dark),
      ('/admin/finance/expenses/new', Brightness.light),
      ('/admin/finance/match', Brightness.dark),
      ('/admin/finance/books', Brightness.light),
      ('/admin/payroll', Brightness.dark),
      ('/admin/payroll/2026-12-1', Brightness.light),
      ('/admin/settings/divisions', Brightness.dark),
    ]) {
      await _open(t, path, scale: 1.4, b: b);
      expect(t.takeException(), isNull, reason: path);
      expect(find.text('Page not found'), findsNothing, reason: path);
    }
  });

  test('account numbers in threes and fours, and the cursor stays with its digit', () {
    expect(AccountNumberFormatter.spaced('0123456789'), '0123 456 789');
    expect(AccountNumberFormatter.spaced('0123-45678901'), '0123 456 789');
    expect(AccountNumberFormatter.spaced('01'), '01');
    final v = AccountNumberFormatter().formatEditUpdate(
        TextEditingValue.empty, const TextEditingValue(text: '01234', selection: TextSelection.collapsed(offset: 5)));
    expect((v.text, v.selection.baseOffset), ('0123 4', 6));
  });

  test('the days a statement covers', () {
    expect(spanOf([{'date': '2026-12-28'}, {'date': '2026-12-05'}]), '5 Dec to 28 Dec');
    expect(spanOf([{'date': '2026-12-05'}]), '5 Dec');
    expect(spanOf([{'date': '2025-12-05'}, {'date': '2026-01-02'}]), '5 Dec 2025 to 2 Jan 2026');
  });
}
