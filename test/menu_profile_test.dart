import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/main.dart';
import 'package:zulhaco_admin/screens/router.dart';
import 'package:zulhaco_admin/screens/shell.dart';
import 'package:zulhaco_admin/ui/kit.dart';

import 'flow_fixtures.dart';
import 'open_app.dart';

final _me = Map<String, dynamic>.from(flowData['/api/app/me'] as Map);
const _profile = {
  'me': {'name': 'Test Director', 'email': 'boss@x.com', 'title': 'Director', 'roles': ['CEO', 'CFO'], 'photo': null, 'uploaded': false},
  'profile': {'phone': '0803 000 0111', 'emergencyName': 'Halima', 'emergencyPhone': '', 'employmentType': '', 'employmentDateLabel': '1 Dec 2023'},
  'managerName': '',
};
const _over = <String, Object>{
  '/api/app/me/profile': _profile,
  '/api/app/me/pay': {
    'totals': {'ytd': 15000000, 'total': 30000000, 'count': 1},
    'slips': [
      {'id': 's1', 'label': 'December 2026', 'gross': 17000000, 'deductions': 2000000, 'net': 15000000, 'status': 'paid', 'badge': {'text': 'Paid', 'tone': 'success'}}
    ],
  },
  '/api/app/security': {'enabled': true, 'recoveryLeft': 7, 'enrolledOn': '01/12/2026', 'policy': false, 'forced': false},
  'POST /api/admin/me': {'ok': true},
};

/// The one row of the menu that is lit.
Future<String> _lit(WidgetTester t) async {
  await t.tap(find.byTooltip('Menu').hitTestable().first);
  await t.pumpAndSettle();
  return t.widget<SideMenu>(find.byType(SideMenu)).current;
}

Future<void> _pick(WidgetTester t, String id) async {
  await t.tap(find.byKey(ValueKey('side:$id')));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('the menu points at the page that is open, from section to section', (t) async {
    await openApp(t, '/admin', over: _over);
    // From one section straight to the next: the one before it closes under the new one.
    for (final id in ['customers', 'money', 'prices', 'jobs', 'me', 'settings', 'money']) {
      expect(await _lit(t), isNotNull);
      await _pick(t, id);
      expect(await _lit(t), id);
      await t.tapAt(const Offset(350, 400)); // close the menu
      await t.pumpAndSettle();
    }
    expect(await _lit(t), 'money');
    await _pick(t, 'home');
    expect(await _lit(t), 'home');
  });

  testWidgets('deeper pages and going back keep the right section', (t) async {
    await openApp(t, '/admin/customers', over: _over);
    final shell = t.element(find.byType(Shell));
    SideMenu menu() => t.widget<SideMenu>(find.byType(SideMenu, skipOffstage: false));
    openHref(shell, '/admin/finance/ledger');
    await t.pumpAndSettle();
    expect(menu().current, 'money');
    showDialog<void>(context: shellNav.currentContext!, useRootNavigator: false, builder: (_) => const SizedBox());
    await t.pumpAndSettle();
    expect(menu().current, 'money');
    shellNav.currentState!.pop();
    await t.pumpAndSettle();
    expect(menu().current, 'money');
    shellNav.currentState!.pop();
    await t.pumpAndSettle();
    expect(menu().current, 'customers');
  });

  testWidgets('Sign out asks first, and staying keeps the person signed in', (t) async {
    await openApp(t, '/admin', over: _over);
    final api = ApiScope.read(t.element(find.byType(Shell)));
    var left = 0;
    api.beforeSignOut = () async => left++;
    await _lit(t);
    await _pick(t, 'out');
    expect(find.text('Sign out?'), findsOneWidget);
    await t.tap(find.text('Stay signed in'));
    await t.pumpAndSettle();
    expect(left, 0);
    expect(find.byType(Shell), findsOneWidget);
    await _pick(t, 'out');
    await t.tap(find.widgetWithText(ZButton, 'Sign out'));
    await t.pumpAndSettle();
    expect(left, 1);
  });

  testWidgets('every position shows under the greeting, clear of the page', (t) async {
    const all = 'CEO, CFO, COO, CMO, Front Desk, Finance Officer, Production';
    await openApp(t, '/admin', over: {..._over, '/api/app/me': {..._me, 'roles': all}}, scale: 1.3);
    await _lit(t);
    final roles = find.text(all);
    expect(t.getRect(roles).right, lessThan(272));
    expect(t.renderObject<RenderBox>(roles).size.height, greaterThan(40));
    expect(t.takeException(), isNull);
  });

  testWidgets('My Profile: read first, then edit, with pay and the second step on the same page', (t) async {
    await openApp(t, '/admin/me', over: _over);
    expect(find.text('0803 000 0111'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Add photo'), findsNothing);
    await tapOn(t, find.text('Edit my info'));
    expect(find.text('Add photo'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '0805');
    await tapOn(t, find.widgetWithText(ZButton, 'Cancel'));
    expect(find.text('0803 000 0111'), findsOneWidget); // nothing kept
    await tapOn(t, find.text('Edit my info'));
    await t.enterText(find.byType(TextField).first, '0805');
    await tapOn(t, find.widgetWithText(ZButton, 'Save'));
    expect(posts.last.$1, '/api/admin/me');
    expect(posts.last.$2, {'phone': '0805', 'emergencyName': 'Halima', 'emergencyPhone': ''});
    expect(find.byType(TextField), findsNothing);
    final list = find.byType(Scrollable).first;
    for (final x in ['My pay', 'December 2026', 'Password and second step', 'Change password', 'Second step', 'Change or turn off', 'Sign out everywhere']) {
      await t.scrollUntilVisible(find.text(x), 200, scrollable: list);
      expect(find.text(x), findsOneWidget);
    }
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('My Profile without payroll has no pay part', (t) async {
    await openApp(t, '/admin/me', over: {..._over, '/api/app/me/pay': (403, {'error': 'Payroll is not switched on'})}, b: Brightness.dark);
    expect(find.text('0803 000 0111'), findsOneWidget);
    expect(find.text('My pay'), findsNothing);
  });

  testWidgets('My Profile still shows when pay does not load', (t) async {
    await openApp(t, '/admin/me', over: {..._over, '/api/app/me/pay': (500, {'error': 'Something went wrong'})});
    expect(find.text('0803 000 0111'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Your pay did not load. Pull down to try again.'), 200, scrollable: find.byType(Scrollable).first);
    await t.scrollUntilVisible(find.text('Change password'), 200, scrollable: find.byType(Scrollable).first);
  });
}
