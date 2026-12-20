import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/core/api.dart';
import 'package:zulhaco_admin/core/theme.dart';
import 'package:zulhaco_admin/main.dart';
import 'package:zulhaco_admin/screens/me.dart';
import 'package:zulhaco_admin/screens/new_request.dart';
import 'package:zulhaco_admin/screens/scan.dart';
import 'package:zulhaco_admin/screens/order_detail.dart';
import 'package:zulhaco_admin/screens/request_detail.dart';
import 'package:zulhaco_admin/screens/shell.dart';
import 'package:zulhaco_admin/screens/sign_in.dart';
import 'package:zulhaco_admin/screens/tasks.dart';
import 'package:zulhaco_admin/ui/kit.dart';

/// Fake website answers shaped like the real /api/app/* routes, to catch layout errors on a phone-sized screen.
final _data = <String, Object>{
  '/api/admin/inbox': {'unread': 2, 'items': []},
  '/api/app/today': {
    'tiles': [
      {'key': 'new', 'label': 'New requests', 'value': 3, 'tab': 'requests', 'tone': 'info'},
      {'key': 'unpaid', 'label': 'Unpaid invoices', 'value': 1250000, 'money': true},
      {'key': 'overdue', 'label': 'Past due date', 'value': 1, 'tab': 'orders', 'tone': 'danger'},
    ],
    'needsReply': [
      {'id': 'r1', 'ref': 'ZP-0001', 'name': 'Amina Bello', 'divisionLabel': 'Zulhaco Prints', 'service': 'Flex banner', 'status': 'new', 'createdMs': 1}
    ],
    'myTasks': [
      {'id': 't1', 'title': 'Call the printer about stock', 'status': 'todo', 'dueDate': '2026-12-21'}
    ],
  },
  '/api/app/home': {
    'hello': 'Good morning, Ada',
    'date': 'Sunday, 20 December',
    'canCreate': true,
    'lenses': [
      {'id': 'group', 'label': 'Group'},
      {'id': 'prints', 'label': 'Prints'}
    ],
    'current': 'group',
    'figuresTitle': 'Jobs and orders',
    'attention': [
      {'label': 'Requests past the response target', 'n': 2, 'href': '/admin/requests?status=new'},
      {'label': 'Quotes awaiting approval', 'n': 0, 'href': '/admin/approvals'}
    ],
    'notes': [],
    'figures': [
      {'label': 'New requests', 'value': 3, 'text': '3', 'icon': 'list', 'href': '/admin/requests?status=new'},
      {'label': 'Income, 30 days', 'value': 1250000, 'text': '₦1,250,000', 'icon': 'coins', 'tone': 'success'},
      {'label': 'Overdue orders', 'value': 1, 'text': '1', 'icon': 'clock', 'tone': 'danger', 'href': '/admin/orders'}
    ],
    'menu': [
      {'href': '/admin/requests', 'label': 'Requests', 'icon': 'list'},
      {'href': '/admin/finance', 'label': 'Money', 'icon': 'wallet'}
    ],
    'panels': [
      {
        'title': 'Open requests by division',
        'body': {'kind': 'list', 'rows': [{'label': 'Zulhaco Prints', 'value': 4}]}
      },
      {
        'title': 'Due soon',
        'action': {'label': 'All orders', 'href': '/admin/orders'},
        'body': {
          'kind': 'rows',
          'rows': [
            {'ref': 'ZP-0002', 'href': '/admin/orders/o1', 'text': 'Kano Traders Ltd', 'right': {'text': '2d overdue', 'tone': 'danger'}}
          ]
        }
      }
    ],
  },
  '/api/app/requests': {
    'items': [
      {'id': 'r1', 'ref': 'ZP-0001', 'name': 'Amina Bello', 'phone': '08030000000', 'division': 'prints', 'divisionLabel': 'Zulhaco Prints',
       'serviceTitle': 'Flex banner', 'status': 'new', 'createdMs': 1, 'source': 'walk-in', 'waiting': 75, 'target': 60, 'warn': 30}
    ],
    'leads': [{'id': 'l1', 'name': 'Musa', 'phone': '08030000000', 'need': 'Business cards', 'division': 'prints', 'contactBy': 'whatsapp', 'createdMs': 1}],
    'canCreate': true,
    'sources': [{'value': '', 'label': 'All sources'}, {'value': 'walk-in', 'label': 'Walk-in'}],
    'sourceLabels': {'walk-in': 'Walk-in'},
    'statuses': [{'value': 'new', 'label': 'New'}, {'value': 'contacted', 'label': 'Contacted'}],
    'divisions': [{'value': 'prints', 'label': 'Zulhaco Prints'}],
    'divisionNames': {'prints': 'Zulhaco Prints'},
  },
  '/api/app/leads': {'items': [{'id': 'l1', 'name': 'Musa', 'phone': '08030000000', 'need': 'Business cards', 'division': 'prints', 'contactBy': 'whatsapp', 'createdMs': 1}]},
  '/api/app/orders': {
    'items': [
      {'id': 'o1', 'ref': 'ZP-0002', 'name': 'Kano Traders Ltd', 'divisionLabel': 'Zulhaco Prints', 'status': 'in_production', 'total': 450000, 'paid': 315000, 'dueDate': '2026-12-01'}
    ]
  },
  '/api/app/requests/r1': {
    'id': 'r1', 'ref': 'ZP-0001', 'name': 'Amina Bello', 'phone': '08030000000', 'email': 'a@example.com', 'divisionLabel': 'Zulhaco Prints',
    'service': 'Flex banner', 'status': 'new', 'createdMs': 1, 'source': 'walk-in', 'assignedName': '',
    'answers': [{'label': 'Size', 'value': '6 ft x 3 ft'}],
    'history': [{'at': 1, 'by': 'Website', 'to': 'new', 'note': ''}],
    'messages': [{'at': 1, 'from': 'staff', 'by': 'Ada', 'text': 'Hello', 'internal': true}],
    'canEdit': true,
    'statusOptions': [{'value': 'new', 'label': 'New'}, {'value': 'contacted', 'label': 'Contacted'}],
    'details': [{'label': 'Size', 'value': '6 ft x 3 ft'}],
    'files': [{'id': 'f1', 'name': 'proof.pdf', 'status': 'clean', 'tone': 'success', 'source': 'staff', 'shared': true}],
    'staffList': [{'uid': 'u1', 'name': 'Ada'}],
    'quotesShown': true,
    'canCreateQuote': true,
    'tierLimit': 500000,
    'quotes': [
      {'id': 'q1', 'version': 1, 'total': 90000, 'status': 'pending_approval', 'statusLabel': 'Awaiting approval', 'tone': 'warning',
       'createdByName': 'Ada', 'approvals': [], 'overrideNeed': 'none', 'items': [{'description': 'Banner', 'qty': 1, 'unitPrice': 90000}]}
    ],
    'priceList': [{'id': 'p1', 'name': 'Flex banner', 'unit': 'sq ft', 'minQty': 1, 'options': []}],
  },
  '/api/app/orders/o1': {
    'id': 'o1', 'ref': 'ZP-0002', 'name': 'Kano Traders Ltd', 'phone': '08030000000', 'divisionLabel': 'Zulhaco Prints',
    'status': 'in_production', 'total': 450000, 'paid': 315000, 'dueDate': '2026-12-01', 'createdMs': 1,
    'history': [{'at': 1, 'by': 'Ada', 'to': 'confirmed'}], 'canEdit': true,
    'progress': [{'id': 'confirmed', 'label': 'Confirmed'}, {'id': 'in_production', 'label': 'In production'}, {'id': 'ready', 'label': 'Ready'}],
    'payments': [{'at': 1, 'amount': 315000, 'method': 'transfer', 'reference': 'TRF1', 'recordedBy': 'Ada'}],
    'invoicesShown': true,
    'invoices': [{'id': 'i1', 'number': 'INV-1', 'kind': 'deposit', 'total': 315000, 'paid': 315000, 'credited': 0, 'status': 'paid', 'statusLabel': 'Paid', 'tone': 'success', 'open': 0}],
    'defaults': {'depositPercent': 70, 'vatRate': 7.5},
    'statusOptions': [{'value': 'in_production', 'label': 'In production'}, {'value': 'ready', 'label': 'Ready'}],
  },
  '/api/app/tasks': {
    'items': [
      {
        'id': 't1', 'title': 'Call the printer about stock', 'description': '', 'division': 'prints', 'assignedTo': 'me',
        'assignedName': 'Ada Lovelace', 'dueDate': '2026-12-01', 'priority': 'high', 'status': 'todo',
        'checklist': [{'id': 'c1', 'text': 'Ask for prices', 'done': true}, {'id': 'c2', 'text': 'Book', 'done': false}],
        'mine': true, 'overdue': true, 'progress': '1/2', 'subtitle': 'Ada Lovelace · due 2026-12-01 · 1/2',
        'badge': {'tone': 'danger', 'text': 'Overdue'}, 'statusLabel': 'To do', 'statusTone': 'neutral', 'canEdit': true,
      },
      {
        'id': 't2', 'title': 'Send proof for letterheads', 'division': 'prints', 'assignedTo': 'u2', 'assignedName': 'Musa',
        'dueDate': '', 'priority': 'normal', 'status': 'doing', 'checklist': [], 'mine': false, 'overdue': false,
        'subtitle': 'Musa', 'badge': null, 'statusLabel': 'In progress', 'statusTone': 'primary', 'canEdit': true,
      },
    ],
    'staff': [{'uid': 'me', 'name': 'Ada Lovelace', 'divs': ['prints']}, {'uid': 'u2', 'name': 'Musa', 'divs': ['prints']}],
    'divisions': [{'slug': 'prints', 'name': 'Zulhaco Prints'}, {'slug': 'group', 'name': 'Group (general)'}],
    'me': 'me',
    'canAssign': true,
    'assignDivisions': ['prints'],
    'canViewAll': true,
    'columns': [{'id': 'todo', 'label': 'To do'}, {'id': 'doing', 'label': 'In progress'}, {'id': 'done', 'label': 'Done'}],
    'priorities': [{'value': 'low', 'label': 'Low'}, {'value': 'normal', 'label': 'Normal'}, {'value': 'high', 'label': 'High'}],
  },
  '/api/app/requests/new': {
    'divisions': [{'slug': 'prints', 'name': 'Zulhaco Prints'}],
    'services': [{'slug': 'banners', 'title': 'Flex banners', 'division': 'prints'}],
    'lead': {'id': 'l1', 'name': 'Kabir Sani', 'phone': '08030000000', 'need': '500 flyers', 'division': 'prints'},
    'sources': [{'value': 'walk-in', 'label': 'Walk-in'}, {'value': 'website', 'label': 'Website call-back'}],
  },
  '/api/app/me/profile': {
    'me': {'name': 'Ada Lovelace', 'email': 'ada@zulhaco.test', 'title': '', 'roles': ['Sales and Support'], 'photo': null, 'uploaded': false},
    'profile': {'phone': '0803', 'emergencyName': '', 'emergencyPhone': '', 'employmentType': 'Full time', 'employmentDateLabel': ''},
    'managerName': 'Musa',
  },
  '/api/app/me/pay': {
    'totals': {'ytd': 15000000, 'total': 15000000, 'count': 2},
    'slips': [
      {'id': 'p1', 'label': 'November 2026', 'month': '2026-11', 'status': 'paid', 'gross': 16000000, 'deductions': 1000000, 'net': 15000000, 'paidOn': '30 Nov 2026', 'badge': {'tone': 'success', 'text': 'Paid 30 Nov 2026'}},
    ],
  },
  '/api/app/security': {'enabled': true, 'recoveryLeft': 7, 'enrolledOn': '01/12/2026', 'policy': true, 'forced': false},
  '/api/app/verify': {
    'ok': true, 'paper': false, 'title': 'Collection code for ZG-PR-2026-0004', 'sub': "Check the client's name, then confirm the handover.",
    'rows': [['Client', 'Musa Danjuma'], ['Balance', '₦22,500']],
    'collect': {'id': 'o1', 'state': 'ready', 'owed': '₦22,500'},
  },
};

Api _api() {
  final api = Api(client: MockClient((r) async => http.Response.bytes(utf8.encode(jsonEncode(_data[r.url.path] ?? {})), 200,
      headers: {'content-type': 'application/json; charset=utf-8'})));
  api.state = AuthState.signedIn;
  api.me = {
    'name': 'Ada Lovelace',
    'can': {'requests:view': true, 'requests:create': true, 'orders:view': true, 'tasks:view_own': true},
    'roles': 'Sales and Support',
    'menu': [
      {'href': '/admin/requests', 'label': 'Requests', 'icon': 'list', 'section': 'Work', 'hub': 'work'},
      {'href': '/admin/orders', 'label': 'Orders', 'icon': 'box', 'section': 'Work', 'hub': 'work'},
      {'href': '/admin/finance', 'label': 'Money', 'icon': 'wallet', 'section': 'Money', 'hub': 'money'}
    ],
    'hubs': [{'id': 'work', 'label': 'Work'}, {'id': 'money', 'label': 'Money'}],
    'labels': {'request': {'new': 'New'}, 'order': {'in_production': 'In production'}},
  };
  return api;
}

Future<void> _pump(WidgetTester t, Widget w, {double scale = 1, Brightness b = Brightness.light}) async {
  t.view.physicalSize = const Size(360 * 3, 740 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(ApiScope(
      api: _api(),
      child: MaterialApp(
        theme: buildTheme(b),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: Material(child: w),
      )));
  await t.pumpAndSettle();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('Home shows the website blocks: attention, figures, menu, panels', (t) async {
    await _pump(t, const Shell());
    expect(find.text('Good morning, Ada'), findsOneWidget);
    expect(find.text('Requests past the response target'), findsOneWidget);
    expect(find.text('Quotes awaiting approval'), findsNothing); // zero rows hidden, as on the website
    expect(find.text('New requests'), findsOneWidget);
    expect(find.text('₦1,250,000'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Money'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Money'), findsOneWidget); // menu tile
    await t.scrollUntilVisible(find.textContaining('ZP-0002', findRichText: true), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('2d overdue'), findsOneWidget);
    expect(find.text('Requests'), findsWidgets); // bottom bar
  });

  testWidgets('A module not built yet opens the native placeholder', (t) async {
    await _pump(t, const Shell());
    await t.scrollUntilVisible(find.text('Money'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Money'));
    await t.pumpAndSettle();
    expect(find.text('This page is being built'), findsOneWidget);
  });

  testWidgets('Requests page: hub chips, call-backs, filters, cards, board; profile menu', (t) async {
    await _pump(t, const Shell());
    await t.tap(find.text('Requests').last);
    await t.pumpAndSettle();
    expect(find.text('Work'), findsOneWidget); // top bar shows the hub
    expect(find.text('Call-back requests'), findsOneWidget);
    expect(find.text('Record as request'), findsOneWidget);
    await t.scrollUntilVisible(find.text('ZP-0001'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('75 min'), findsOneWidget); // waiting badge
    expect(find.text('Walk-in'), findsOneWidget); // source badge
    await t.enterText(find.byType(TextField).first, 'nobody');
    await t.pumpAndSettle();
    expect(find.text('No requests match'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '');
    await t.tap(find.text('Board'));
    await t.pumpAndSettle();
    expect(find.text('75 min waiting'), findsOneWidget);
    await t.tap(find.text('Orders').last);
    await t.pumpAndSettle();
    expect(find.text('Kano Traders Ltd'), findsOneWidget);
    await t.tap(find.text('Profile').last);
    await t.pumpAndSettle();
    expect(find.text('Sales and Support'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('Request and order details render', (t) async {
    await _pump(t, const RequestDetailScreen(id: 'r1'));
    expect(find.text('6 ft x 3 ft'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Handle this request'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Send to customer'), findsOneWidget);
    await _pump(t, const OrderDetailScreen(id: 'o1'));
    expect(find.textContaining('Balance ₦135,000', findRichText: true), findsOneWidget);
    await t.scrollUntilVisible(find.text('Delivery and timing'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Record a payment'), findsNothing); // only with payments:record
  });

  testWidgets('Tasks: tabs with count, board, list, task drawer', (t) async {
    await _pump(t, const TasksScreen());
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('1'), findsWidgets); // open tasks on My tasks
    expect(find.text('Overdue'), findsOneWidget); // board badge
    expect(find.text('Send proof for letterheads'), findsNothing); // not mine
    await t.ensureVisible(find.text('All tasks')); // the tabs scroll sideways when they do not fit
    await t.pumpAndSettle();
    await t.tap(find.text('All tasks'));
    await t.pumpAndSettle();
    await t.tap(find.text('List'));
    await t.pumpAndSettle();
    expect(find.text('Send proof for letterheads'), findsOneWidget);
    await t.tap(find.text('Call the printer about stock'));
    await t.pumpAndSettle();
    expect(find.text('Checklist'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('New request: call-back prefill, button waits for the required fields', (t) async {
    await _pump(t, const NewRequestScreen(leadId: 'l1'));
    await t.scrollUntilVisible(find.textContaining('Customer name', findRichText: true), 300, scrollable: find.byType(Scrollable).first);
    expect(t.widgetList<TextField>(find.byType(TextField)).any((f) => f.controller?.text == 'Kabir Sani'), isTrue);
    expect(find.text('Website call-back'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Create request'), 300, scrollable: find.byType(Scrollable).first);
    final btn = t.widget<ZButton>(find.widgetWithText(ZButton, 'Create request'));
    expect(btn.onPressed, isNotNull);
  });

  testWidgets('My profile, My pay, Security, a collection code', (t) async {
    await _pump(t, const MyProfilePage());
    expect(find.text('No title set'), findsOneWidget);
    expect(find.text('Musa'), findsOneWidget); // reports to
    expect(find.text('Add photo'), findsOneWidget);
    await _pump(t, const MyPayPage());
    expect(find.text('₦150,000'), findsWidgets);
    expect(find.text('Export as CSV'), findsOneWidget);
    await _pump(t, const SecurityPage());
    expect(find.text('Since 01/12/2026 · 7 recovery codes left'), findsOneWidget);
    expect(find.text('Turn off'), findsNothing); // the role requires two-factor
    await _pump(t, const VerifyScreen(kind: 'o', keyRef: 'ZG-PR-2026-0004', sig: 'AB12CD34'));
    expect(find.text('There is still ₦22,500 to pay. Collect it before handing over.'), findsOneWidget);
    expect(find.text('Mark as collected'), findsOneWidget);
  });

  testWidgets('Sign in and code screens', (t) async {
    await _pump(t, const LoginScreen());
    expect(find.text('Staff sign in'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    await _pump(t, const CodeScreen());
    await t.tap(find.text('I can’t use my phone'));
    await t.pumpAndSettle();
    expect(find.text('Recovery code'), findsOneWidget);
  });

  test('scanned and typed codes', () {
    expect(typedCode('zg-pr-2026-0004 · ab12cd34'), '/v/o/ZG-PR-2026-0004/AB12CD34');
    expect(typedCode('hello'), isNull);
    expect(scanTarget('https://evil.example/admin/orders/1'), isNull);
    expect(scanTarget('/admin/orders/1'), '/admin/orders/1');
    expect(scanTarget('/elsewhere'), isNull);
  });

  testWidgets('large text and dark mode still fit', (t) async {
    await _pump(t, const Shell(), scale: 1.3, b: Brightness.dark);
    await _pump(t, const RequestDetailScreen(id: 'r1'), scale: 1.3);
    await _pump(t, const OrderDetailScreen(id: 'o1'), scale: 1.3);
    await _pump(t, const TasksScreen(), scale: 1.3, b: Brightness.dark);
    await _pump(t, const NewRequestScreen(), scale: 1.3);
    await _pump(t, const SecurityPage(), scale: 1.3, b: Brightness.dark);
    await _pump(t, const MyPayPage(), scale: 1.3);
    await _pump(t, const ScanScreen(), scale: 1.3);
  });
}
