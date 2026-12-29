import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:zulhaco_admin/core/lock.dart';
import 'package:zulhaco_admin/screens/match.dart';
import 'package:zulhaco_admin/screens/paystack.dart';
import 'package:zulhaco_admin/ui/forms.dart';

import 'flow_fixtures.dart';
import 'money_fixtures.dart';
import 'open_app.dart';

/// The Money section: sending with a second person's yes, refunds, spending, the bank, pay and the division switches.
Future<void> _open(WidgetTester t, String href, {Map<String, Object> over = const {}, double scale = 1, Brightness b = Brightness.light, _Chip? chip}) =>
    openApp(t, href,
        over: {...moneyData, ...over}, scale: scale, b: b, lock: chip == null ? null : (api) => AppLock(api, biometrics: _Finger(), keys: chip));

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

/// A phone with a reader, and the place its secure chip keeps the key.
class _Finger extends Biometrics {
  @override
  Future<bool> ready() async => true;
  @override
  Future<void> hideInRecents(bool hide) async {}
}

class _Chip extends SendKeyStore {
  _Chip([this.key]);
  String? key, refuse; // refuse: what the phone answers instead
  bool strong = true, slow = false;
  @override
  Future<bool> ready() async {
    if (slow) await Future<void>.delayed(const Duration(milliseconds: 300));
    return strong;
  }

  @override
  Future<void> save(String k) async => key = k;
  @override
  Future<String?> read(String title, String text) async => refuse != null ? throw PlatformException(code: refuse!) : key;
  @override
  Future<void> clear() async => key = null;
}

final _alone = _with('review', {'alone': true, 'ready': true, 'needsSecondStep': false, 'name': 'AREWA PAPER SUPPLIES LTD', 'id': 'zgt-1', 'approvers': []});
const _signIn = 'POST /v1/accounts:signInWithPassword';
String get _uid => '${(flowData['/api/app/me'] as Map)['uid']}';

/// The CEO's or CFO's own transfer, up to the check that it is them.
Future<void> _toProof(WidgetTester t, {Map<String, Object> over = const {}, _Chip? chip, bool asks = true}) async {
  await const FlutterSecureStorage().write(key: 'lockAsked', value: _uid); // the offer to unlock with a fingerprint was answered
  await _open(t, '/admin/money/send', chip: chip, over: {
    'POST /api/admin/transfers': _alone,
    '/api/app/money/transfer': moneyData['mine']!,
    '/api/app/config': {'firebaseApiKey': 'k'},
    _signIn: {'idToken': 'fresh'},
    ...over,
  });
  await _pick(t, 'Choose who', 'AREWA PAPER SUPPLIES LTD');
  await _type(t, 1, '45000');
  await _type(t, 2, 'Vinyl and ink');
  await tapOn(t, find.text('Review'));
  expect(find.text('Ask for approval'), findsNothing);
  await tapOn(t, find.text('Send'));
  expect(find.text('Send ₦45,000?'), asks ? findsOneWidget : findsNothing);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('the money card says when the money is low', (t) async {
    await _open(t, '/admin/money');
    expect(find.textContaining('Low:'), findsNothing);
    final totals = (moneyData['/api/app/money'] as Map)['totals'] as Map;
    final low = {'/api/app/money': _with('/api/app/money', {'totals': {...totals, 'low': 'Low: under ₦500,000'}})};
    await _open(t, '/admin/money', over: low);
    expect(find.text('Low: under ₦500,000'), findsOneWidget);
    await _open(t, '/admin/money', over: low, scale: 1.4, b: Brightness.dark);
    expect(t.takeException(), isNull);
  });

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

  testWidgets('Send money: the number suggests its banks, and the list still works', (t) async {
    await _open(t, '/admin/money/send', over: {
      'POST /api/admin/transfers': {
        'name': 'MUSA BELLO',
        'banks': [{'code': '301', 'name': 'Jaiz Bank'}, {'code': '999992', 'name': 'OPay Digital Services Limited (OPay)'}],
      },
    });
    await _type(t, 0, '8012345678');
    expect(posts.single.$2, {'action': 'banks', 'accountNumber': '8012345678'});
    expect(find.text('It may be one of these'), findsOneWidget);
    await tapOn(t, find.text('OPay'));
    expect(posts.last.$2, {'action': 'name', 'accountNumber': '8012345678', 'bankCode': '999992'});
    expect(find.text('MUSA BELLO'), findsOneWidget);
    // Another number: the suggested bank no longer counts.
    await _type(t, 0, '801234567');
    expect(find.text('It may be one of these'), findsNothing);
    expect(find.text('MUSA BELLO'), findsNothing);
    // A bank the person picks from the list is kept, and nothing is suggested over it.
    await _pick(t, 'Choose', 'GTBank');
    await _type(t, 0, '8012345679');
    expect(posts.last.$2, {'action': 'name', 'accountNumber': '8012345679', 'bankCode': '058'});
    expect(find.text('It may be one of these'), findsNothing);
  });

  testWidgets('Send money: one bank that knows the number is chosen by itself', (t) async {
    await _open(t, '/admin/money/send', over: {
      'POST /api/admin/transfers': {'name': 'MUSA BELLO', 'banks': [{'code': '301', 'name': 'Jaiz Bank', 'holder': 'MUSA BELLO'}]},
    });
    await _type(t, 0, '0012345678');
    expect(posts.last.$2, {'action': 'name', 'accountNumber': '0012345678', 'bankCode': '301'});
    expect(find.text('Name confirmed by the bank'), findsOneWidget);
    expect(find.text('It may be this bank'), findsNothing);
  });

  testWidgets('The CEO or CFO sends alone: never without the password', (t) async {
    await _toProof(t);
    expect(find.text('Use my fingerprint next time'), findsNothing); // no reader on this phone
    expect(buttonOf(t, 'Send now').onPressed, isNull);
    await t.enterText(find.byType(TextField).first, 'secret');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Send now'));
    expect(posts.last.$2, {
      'action': 'send',
      'accountNumber': '0123456789',
      'bankCode': '058',
      'bankName': 'GTBank',
      'amount': 45000,
      'purpose': 'Vinyl and ink',
      'category': 'Materials and supplies',
      'bill': null,
      'again': false,
      'idToken': 'fresh',
    });
    expect(find.text('₦45,000 is waiting for approval'), findsOneWidget); // the transfer's own page
  });

  testWidgets('A wrong password sends nothing', (t) async {
    await _toProof(t, over: {_signIn: (400, <String, Object>{'error': {'message': 'INVALID_LOGIN_CREDENTIALS'}})});
    await t.enterText(find.byType(TextField).first, 'wrong');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Send now'));
    expect(find.text('That password is not right.'), findsOneWidget);
    expect(posts.any((p) => p.$2['action'] == 'send'), false);
  });

  testWidgets('The fingerprint: set up after a password, then used instead of it', (t) async {
    final chip = _Chip();
    await _toProof(t, chip: chip, over: {'POST /api/admin/trusted-phone': {'phoneKey': 'a.b'}});
    await t.enterText(find.byType(TextField).first, 'secret');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Use my fingerprint next time'));
    await tapOn(t, find.text('Send now'));
    expect(posts.last.$1, '/api/admin/trusted-phone');
    expect(posts.last.$2, {'idToken': 'fresh'});
    expect(chip.key, 'a.b');
    expect(await const FlutterSecureStorage().read(key: 'sendUid'), _uid);

    // The next time nothing is typed: pressing Send asks for the fingerprint, and the money goes.
    await _toProof(t, chip: chip, asks: false);
    expect(posts.last.$2['action'], 'send');
    expect(posts.last.$2['phoneKey'], 'a.b');
    expect(posts.last.$2.containsKey('idToken'), false);
    expect(posts.last.$2.containsKey('code'), false);
    expect(find.text('₦45,000 is waiting for approval'), findsOneWidget); // the transfer's own page
  });

  testWidgets('The fingerprint: cancelled goes to the password with nothing sent, and back; gone stays with the password', (t) async {
    bool sent() => posts.any((p) => p.$2['action'] == 'send');
    FlutterSecureStorage.setMockInitialValues({'sendUid': _uid});
    final chip = _Chip('a.b')..refuse = 'cancelled';
    await _toProof(t, chip: chip);
    expect(find.text('Your password'), findsOneWidget);
    expect(sent(), false);
    chip.refuse = null;
    await tapOn(t, find.text('Use my fingerprint instead'));
    expect(posts.last.$2['phoneKey'], 'a.b');

    await _toProof(t, chip: chip..refuse = 'gone');
    expect(find.text('Your password'), findsOneWidget);
    expect(find.textContaining('no longer set up'), findsOneWidget);
    expect(sent(), false);

    // A phone with only a simple face unlock is not offered it.
    await _toProof(t, chip: _Chip()..strong = false);
    expect(find.text('Use my fingerprint next time'), findsNothing);

    // Someone else's phone key is never used.
    FlutterSecureStorage.setMockInitialValues({'sendUid': 'another'});
    await _toProof(t, chip: _Chip('a.b'));
    expect(find.text('Your password'), findsOneWidget);
  });

  testWidgets('Their own waiting transfer: withdraw or send, with the same check', (t) async {
    await _open(t, '/admin/money/transfer/x', over: {
      '/api/app/money/transfer':
          _with('approve', {'alone': true, 'needsSecondStep': false, 'canApprove': true, 'completes': true, 'ready': true, 'email': 'a@x.com'}),
      '/api/app/config': {'firebaseApiKey': 'k'},
      _signIn: {'idToken': 'fresh'},
      'POST /api/admin/transfers': (502, <String, Object>{}),
    });
    expect(find.text('You are sending'), findsOneWidget);
    expect(find.text('Withdraw'), findsOneWidget);
    expect(find.text('Refuse'), findsNothing);
    await tapOn(t, find.text('Send'));
    await t.enterText(find.byType(TextField).first, 'secret');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Send now'));
    expect(posts.last.$2, {'action': 'approve', 'id': 'x', 'idToken': 'fresh'});
    // No answer of the website's own: never invite a second try.
    expect(find.textContaining('may already be on its way'), findsOneWidget);
    expect(buttonOf(t, 'Send now').onPressed, isNull);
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

  testWidgets('The CEO or CFO refunds alone, with the password', (t) async {
    await const FlutterSecureStorage().write(key: 'lockAsked', value: _uid);
    const said = {'message': 'Sent to Paystack.'};
    final chip = _Chip();
    await _open(t, '/admin/money/refund?payment=ps-ZG8K21', over: {
      '/api/app/money/refund': {...moneyData['refundOne']! as Map, 'alone': true, 'email': 'a@x.com', 'approvers': <String>[]},
      '/api/app/config': {'firebaseApiKey': 'k'},
      _signIn: {'idToken': 'fresh'},
      'POST /api/admin/payments': said,
    }, chip: chip);
    await _type(t, 0, '20000');
    await _pick(t, 'Choose a reason', 'Paid twice');
    expect(find.text('Ask for approval'), findsNothing);
    // Two quick taps, before the phone has said whether it has a fingerprint, ask once.
    chip.slow = true;
    await t.tap(find.text('Refund'));
    await t.tap(find.text('Refund'));
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    chip.slow = false;
    expect(find.text('Refund ₦20,000?'), findsOneWidget);
    expect(buttonOf(t, 'Refund now').onPressed, isNull);
    await t.enterText(find.byType(TextField).last, 'secret');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Refund now'));
    expect(posts.last.$2, {'action': 'refund.send', 'paymentId': 'ps-ZG8K21', 'amount': 20000, 'reason': 'Paid twice', 'idToken': 'fresh'});
    await t.pump(const Duration(seconds: 6));

    // One they asked for before: finished from the Paystack page.
    final page = Map<String, dynamic>.from(moneyData['/api/app/finance/payments']! as Map);
    await _open(t, '/admin/finance/payments', over: {
      '/api/app/finance/payments': {
        ...page,
        'email': 'a@x.com',
        'needs': [
          {
            'id': 'zgr-1', 'icon': 'refresh', 'title': 'Waiting refund', 'sub': 'Refund', 'lines': <List>[], 'note': '',
            'actions': [
              {
                'label': 'Refund now', 'main': true,
                'body': {'action': 'refund.approve', 'id': 'zgr-1'},
                'prove': {'title': 'Refund ₦1,000?', 'text': 'It goes back to the customer.'},
              },
            ],
          },
        ],
      },
      '/api/app/config': {'firebaseApiKey': 'k'},
      _signIn: {'idToken': 'fresh'},
      'POST /api/admin/payments': said,
    });
    await tapOn(t, find.text('Waiting refund'));
    await tapOn(t, find.text('Refund now'));
    expect(posts, isEmpty);
    await t.enterText(find.byType(TextField).last, 'secret');
    await t.pumpAndSettle();
    await tapOn(t, find.text('Refund now'));
    expect(posts.last.$2, {'action': 'refund.approve', 'id': 'zgr-1', 'idToken': 'fresh'});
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

  testWidgets('Paystack set-up shows what works above the five steps, and still opens on an older website', (t) async {
    const old = {'ready': false, 'mode': 'test', 'approvalUrl': 'https://x.test/ask'};
    await _open(t, '/admin/money/send/setup', over: {'/api/app/money/send-setup': old});
    expect(find.text('Sending money is off'), findsOneWidget);
    expect(find.text('Works'), findsNothing);
    await _open(t, '/admin/money/send/setup', over: {
      '/api/app/money/send-setup': {
        ...old,
        'ready': true,
        'webhookUrl': 'https://x.test/hook',
        'checks': [
          {'id': 'payments', 'label': 'Key for customer payments', 'ok': true, 'note': 'Test money'},
          {'id': 'question', 'label': 'Paystack asks us before money leaves', 'ok': false, 'note': 'Not asked yet.'},
        ],
      },
    });
    expect(find.text('Sending money is on'), findsOneWidget);
    expect(find.text('Works'), findsOneWidget);
    expect(find.text('Not yet'), findsOneWidget);
    await _see(t, find.text('https://x.test/hook'));
    await _see(t, find.text('Send a small amount first'));
  });
}
