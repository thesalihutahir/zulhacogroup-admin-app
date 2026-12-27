import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zulhaco_admin/core/api.dart';
import 'package:zulhaco_admin/core/theme.dart';
import 'package:zulhaco_admin/main.dart';
import 'package:zulhaco_admin/screens/hand_over.dart';
import 'package:zulhaco_admin/screens/router.dart';
import 'package:zulhaco_admin/screens/scan.dart';
import 'package:zulhaco_admin/screens/shell.dart';
import 'package:zulhaco_admin/ui/forms.dart';
import 'package:zulhaco_admin/ui/kit.dart';
import 'package:zulhaco_admin/ui/rows.dart';

import 'fake_camera.dart';
import 'flow_fixtures.dart';

/// The six sections and a counter sale from start to finish, on the real website answers in flow_fixtures.dart.
final _posts = <(String, Map)>[];

/// Opens the whole app at [href]. [over]: other answers, by path ("POST /…" for a post).
Future<void> _open(WidgetTester t, String href, {double scale = 1, Brightness b = Brightness.light, Map<String, Object> over = const {}}) async {
  t.view.physicalSize = const Size(360 * 3, 740 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  _posts.clear();
  final data = {...flowData, ...over};
  final api = Api(client: MockClient((r) async {
    final path = Uri.decodeComponent(r.url.path), post = r.method == 'POST';
    if (post) _posts.add((path, jsonDecode(r.body) as Map));
    return http.Response.bytes(utf8.encode(jsonEncode(data[post ? 'POST $path' : path] ?? {})), 200,
        headers: {'content-type': 'application/json; charset=utf-8'});
  }))
    ..state = AuthState.signedIn
    ..me = Map<String, dynamic>.from(data['/api/app/me'] as Map);
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(ApiScope(
      api: api,
      child: MaterialApp(
        theme: buildTheme(b),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: const Shell(),
      )));
  await t.pumpAndSettle();
  if (href != '/admin') {
    openHref(t.element(find.byType(Shell)), href);
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

ZButton _button(WidgetTester t, String label) => t.widget<ZButton>(find.widgetWithText(ZButton, label));

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    MobileScannerPlatform.instance = FakeCamera();
  });

  testWidgets('Home for a director: the total, what needs them, the jobs now', (t) async {
    await _open(t, '/admin');
    expect(find.text('Good evening, Test'), findsOneWidget);
    expect(find.textContaining('₦115,000', findRichText: true), findsOneWidget);
    expect(find.text('Nothing is waiting for you'), findsOneWidget);
    expect(find.text('1 new request'), findsOneWidget);
    expect(find.byTooltip('Hand over a job'), findsOneWidget);
  });

  testWidgets('Home for the front desk: four big actions and no totals', (t) async {
    await _open(t, '/admin', over: {'/api/app/home': flowData['desk'] as Object});
    for (final x in ['New job', 'Take payment', 'Hand over', 'Find customer', 'Waiting for you']) {
      expect(find.text(x), findsOneWidget);
    }
    expect(find.text('Total money, all accounts and cash'), findsNothing);
    await _tap(t, find.text('New job'));
    expect(find.text('What do they need?'), findsOneWidget);
  });

  testWidgets('The side menu: six sections, by button and by swipe, and an unknown link', (t) async {
    await _open(t, '/admin');
    await _tap(t, find.byTooltip('Menu').first);
    for (final id in ['home', 'jobs', 'customers', 'prices', 'money', 'settings']) {
      expect(find.byKey(ValueKey('side:$id')), findsOneWidget);
    }
    await t.tap(find.byKey(const ValueKey('side:money')));
    await t.pumpAndSettle();
    expect(find.text('Transactions'), findsOneWidget);
    await t.dragFrom(const Offset(40, 400), const Offset(260, 0)); // swipe right opens it
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('side:customers')));
    await t.pumpAndSettle();
    expect(find.text('Name, phone or business'), findsOneWidget);
    openHref(t.element(find.byType(Shell)), '/admin/not-a-page');
    await t.pumpAndSettle();
    expect(find.text('Page not found'), findsOneWidget);
  });

  testWidgets('Jobs: one list, seven steps, search', (t) async {
    await _open(t, '/admin/jobs');
    expect(find.text('6 open'), findsOneWidget);
    expect(find.text('Zainab Aliyu'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'yakubu');
    await t.pumpAndSettle();
    expect(find.text('Yakubu Musa'), findsOneWidget);
    expect(find.text('Zainab Aliyu'), findsNothing);
    await _tap(t, find.text('Yakubu Musa'));
    expect(find.textContaining('Job ZG-PR-2026-0004'), findsOneWidget);
  });

  testWidgets('A job: its step, what is owed, taking the money and the receipt', (t) async {
    await _open(t, '/admin/jobs/designJob');
    expect(find.text('Design'), findsWidgets);
    expect(find.text('Add the proof'), findsNothing); // a front desk person does not design
    await _tap(t, find.text('Take payment'));
    expect(find.text('Yakubu Musa, 500 Flyers. Owes ₦15,000.'), findsOneWidget);
    expect(_button(t, 'Save payment').onPressed, isNull); // a transfer needs its reference
    await _tap(t, find.text('Cash'));
    await _tap(t, find.text('Save ₦15,000'));
    expect(_posts.last.$1, '/api/admin/orders/designOrder');
    expect(_posts.last.$2, {'action': 'payment', 'amount': 15000, 'method': 'cash', 'reference': ''});
    expect(find.text('₦15,000 received'), findsOneWidget);
    expect(find.text('UV8K TPA9'), findsOneWidget); // the collection code
    expect(find.text('WhatsApp'), findsOneWidget);
  });

  testWidgets('Taking more than they owe is refused before it is sent', (t) async {
    await _open(t, '/admin/jobs/designJob');
    await _tap(t, find.text('Take payment'));
    await _tap(t, find.text('Cash'));
    await t.enterText(find.byType(TextField).first, '20000');
    await t.pumpAndSettle();
    expect(find.text('That is more than they owe. The most is ₦15,000.'), findsOneWidget);
    expect(_button(t, 'Save payment').onPressed, isNull);
    expect(_posts, isEmpty);
  });

  testWidgets('New job: find the customer, price from the list, both ways on', (t) async {
    await _open(t, '/admin/jobs/new', over: {
      'POST /api/admin/jobs': {'ok': true, 'id': 'payJob', 'ref': 'ZG-PR-2026-0003', 'orderId': 'payOrder', 'owed': 90000}
    });
    expect(_button(t, 'Save job').onPressed, isNull);
    await t.enterText(find.byType(TextField).first, 'Amina');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await _tap(t, find.text('Amina Bello'));
    expect(find.text('Already a customer. Details filled in.'), findsOneWidget);
    await _tap(t, find.text('Choose from the price list'));
    await _tap(t, find.text('A5 flyers').last);
    await t.enterText(find.byType(TextField).first, '500');
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('₦71,500'), findsWidgets);
    expect(find.text('Send quote'), findsOneWidget);
    await _tap(t, find.text('Take payment'));
    final (path, body) = _posts.last;
    expect(path, '/api/admin/jobs');
    expect(body['next'], 'pay');
    expect(body['contact']['name'], 'Amina Bello');
  });

  testWidgets('Hand over by typed code: the job, what is owed, done', (t) async {
    await _open(t, '/admin/scan');
    expect(find.text('Point at the code on the receipt'), findsOneWidget);
    await _tap(t, find.text('Type code'));
    await t.enterText(find.byType(TextField).first, '3LYZTKEK');
    await t.pumpAndSettle();
    await _tap(t, find.text('Find the job'));
    expect(find.text('20 T-shirts. Code matches.'), findsOneWidget);
    await _tap(t, find.text('Hand over').last);
    expect(_posts.last.$1, '/api/admin/orders/readyOrder');
    expect(_posts.last.$2['action'], 'close');
    expect(find.text('Handed over'), findsOneWidget);
  });

  testWidgets('Customers: who owes, one customer, a new one', (t) async {
    await _open(t, '/admin/customers');
    expect(find.text('Owes us'), findsOneWidget);
    expect(find.text('Bashir Garba'), findsOneWidget);
    await _tap(t, find.text('Owes us'));
    expect(find.text('Bashir Garba'), findsNothing);
    await _tap(t, find.text('Ibrahim Lawal'));
    expect(find.text('20 T-shirts'), findsOneWidget);
    await _open(t, '/admin/customers/new');
    expect(_button(t, 'Save and start a job').onPressed, isNull);
  });

  testWidgets('Prices, Money and Settings', (t) async {
    await _open(t, '/admin/pricing');
    expect(find.text('A5 flyers'), findsOneWidget);
    expect(find.text('From 100'), findsOneWidget);
    await _open(t, '/admin/money');
    expect(find.text('Income and expenses'), findsOneWidget);
    await _open(t, '/admin/money/where');
    expect(find.text('Moniepoint'), findsOneWidget);
    expect(find.text('Cash box'), findsOneWidget);
    await _open(t, '/admin/settings');
    expect(find.text('Staff and positions'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Action sounds'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Dark screen'), findsOneWidget);
  });

  test('scanned and typed codes', () {
    expect(readCode('zg-pr-2026-0004 · ab12 cd34'), 'o');
    expect(readCode('https://zulhacogroup.com/v/o/ZG-PR-2026-0004/AB12CD34'), 'o');
    expect(readCode('3LYZ TKEK'), '');
    expect(readCode('hello'), isNull);
    expect(scanTarget('https://evil.example/admin/orders/1'), isNull);
    expect(scanTarget('/admin/orders/1'), '/admin/orders/1');
    expect(scanTarget('/elsewhere'), isNull);
  });

  testWidgets('large text and dark mode still fit', (t) async {
    for (final href in [
      '/admin', '/admin/jobs', '/admin/jobs/new', '/admin/jobs/requestJob', '/admin/jobs/quoteJob', '/admin/jobs/designJob',
      '/admin/jobs/readyJob', '/admin/scan', '/admin/customers', '/admin/customers/new', '/admin/customers/phone:08030000177',
      '/admin/pricing', '/admin/money', '/admin/money/where', '/admin/settings', //
    ]) {
      await _open(t, href, scale: 1.4, b: Brightness.dark);
      expect(t.takeException(), isNull, reason: href);
    }
  });

  testWidgets('Staff: a position sets the switches, one is changed, and it is saved', (t) async {
    await _open(t, '/admin/users');
    expect(find.text('CEO, CMO'), findsOneWidget);
    await _tap(t, find.text('Halima Yusuf'));
    expect(find.text('Can do'), findsOneWidget);
    ZSwitch sw(String label) => t.widget<ZSwitch>(find.descendant(of: find.widgetWithText(Item, label), matching: find.byType(ZSwitch)));
    expect(sw('Take payments and give receipts').value, isTrue);
    expect(sw('Change prices').value, isFalse);
    expect(sw('Change the website’s text').onChanged, isNull); // Salihu does not hold it, so cannot give it
    await _tap(t, find.descendant(of: find.widgetWithText(Item, 'Change prices'), matching: find.byType(ZSwitch)));
    await _tap(t, find.text('Save'));
    final (path, body) = _posts.single;
    expect(path, '/api/admin/users');
    expect(body['assignments'], [
      {'roleId': 'sales_support', 'divisions': ['prints']}
    ]);
    expect((body['switches'] as Map)['prices'], isTrue);
    expect((body['switches'] as Map)['take'], isTrue);
    expect(find.text('Staff and positions'), findsOneWidget); // back on the list
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Staff: someone above you can only be looked at', (t) async {
    await _open(t, '/admin/users/abdul');
    expect(find.text('You cannot change this person.'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
  });

  testWidgets('Staff: a new person gets a link to choose a password', (t) async {
    await _open(t, '/admin/users/new', over: {'POST /api/admin/users': {'ok': true, 'resetLink': 'https://zulhaco.test/set'}});
    expect(_button(t, 'Save').onPressed, isNull);
    await t.enterText(find.byType(TextField).at(0), 'Musa Bello');
    await t.enterText(find.byType(TextField).at(1), 'musa@x.com');
    await _tap(t, find.text('Choose a position'));
    await _tap(t, find.text('Front Desk'));
    await t.tapAt(const Offset(180, 20));
    await t.pumpAndSettle();
    await _tap(t, find.text('Save'));
    expect(find.text('https://zulhaco.test/set'), findsOneWidget);
    expect((_posts.single.$2['switches'] as Map)['take'], isTrue);
    expect(_posts.single.$2['assignments'], [
      {'roleId': 'sales_support', 'divisions': ['*']}
    ]);
  });

  testWidgets('Cash box: from Home, a difference needs a reason', (t) async {
    await _open(t, '/admin', over: {
      '/api/app/home': flowData['desk'] as Object,
      'POST /api/admin/cash-count': {'id': 'c', 'diff': -500, 'says': '₦500 short'},
    });
    await t.scrollUntilVisible(find.text('₦15,000 in the box'), 200, scrollable: find.byType(Scrollable).first);
    await _tap(t, find.text('₦15,000 in the box'));
    await t.enterText(find.byType(TextField).first, '15000');
    await t.pumpAndSettle();
    expect(find.text('It matches the books.'), findsOneWidget);
    expect(_button(t, 'Save count').onPressed, isNotNull);
    await t.enterText(find.byType(TextField).first, '14500');
    await t.pumpAndSettle();
    expect(find.textContaining('₦500 short. This goes to Finance'), findsOneWidget);
    expect(_button(t, 'Save count').onPressed, isNull);
    await t.enterText(find.byType(TextField).last, 'Gave change');
    await t.pumpAndSettle();
    await _tap(t, find.text('Save count'));
    expect(_posts.single.$1, '/api/admin/cash-count');
    expect(_posts.single.$2, {'counted': 14500, 'reason': 'Gave change'});
    await t.pump(const Duration(seconds: 6));
  });
}
