import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/core/api.dart';
import 'package:zulhaco_admin/core/theme.dart';
import 'package:zulhaco_admin/main.dart';
import 'package:zulhaco_admin/screens/order_detail.dart';
import 'package:zulhaco_admin/screens/request_detail.dart';
import 'package:zulhaco_admin/screens/shell.dart';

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
        home: w,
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

  testWidgets('large text and dark mode still fit', (t) async {
    await _pump(t, const Shell(), scale: 1.3, b: Brightness.dark);
    await _pump(t, const RequestDetailScreen(id: 'r1'), scale: 1.3);
    await _pump(t, const OrderDetailScreen(id: 'o1'), scale: 1.3);
  });
}
