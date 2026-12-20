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
  '/api/app/requests': {
    'items': [
      {'id': 'r1', 'ref': 'ZP-0001', 'name': 'Amina Bello', 'divisionLabel': 'Zulhaco Prints', 'service': 'Flex banner', 'status': 'new', 'createdMs': 1, 'source': 'online'}
    ]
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
  },
  '/api/app/orders/o1': {
    'id': 'o1', 'ref': 'ZP-0002', 'name': 'Kano Traders Ltd', 'phone': '08030000000', 'divisionLabel': 'Zulhaco Prints',
    'status': 'in_production', 'total': 450000, 'paid': 315000, 'dueDate': '2026-12-01', 'createdMs': 1,
    'history': [{'at': 1, 'by': 'Ada', 'to': 'confirmed'}], 'canEdit': true,
    'statusOptions': [{'value': 'in_production', 'label': 'In production'}, {'value': 'ready', 'label': 'Ready'}],
  },
};

Api _api() {
  final api = Api(client: MockClient((r) async => http.Response(jsonEncode(_data[r.url.path] ?? {}), 200)));
  api.state = AuthState.signedIn;
  api.me = {
    'name': 'Ada Lovelace',
    'can': {'requests:view': true, 'requests:create': true, 'orders:view': true, 'tasks:view_own': true},
    'menu': [{'href': '/admin/finance', 'label': 'Money', 'icon': 'wallet', 'section': 'Money'}],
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

  testWidgets('Today shows figures, requests waiting and tasks', (t) async {
    await _pump(t, const Shell());
    expect(find.text('New requests'), findsOneWidget);
    expect(find.text('₦1,250,000'), findsOneWidget);
    expect(find.text('Amina Bello'), findsOneWidget);
    expect(find.text('Call the printer about stock'), findsOneWidget);
    expect(find.text('Requests'), findsWidgets); // bottom bar
  });

  testWidgets('Requests, call-backs, orders and profile tabs render', (t) async {
    await _pump(t, const Shell());
    await t.tap(find.text('Requests').last);
    await t.pumpAndSettle();
    expect(find.text('ZP-0001'), findsOneWidget);
    await t.tap(find.text('Call-backs'));
    await t.pumpAndSettle();
    expect(find.text('Record as request'), findsOneWidget);
    await t.tap(find.text('Orders').last);
    await t.pumpAndSettle();
    expect(find.text('Kano Traders Ltd'), findsOneWidget);
    await t.tap(find.text('Profile').last);
    await t.pumpAndSettle();
    expect(find.text('Money'), findsWidgets);
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('Request and order details render', (t) async {
    await _pump(t, const RequestDetailScreen(id: 'r1'));
    expect(find.text('6 ft x 3 ft'), findsOneWidget);
    expect(find.text('Change status'), findsOneWidget);
    await _pump(t, const OrderDetailScreen(id: 'o1'));
    expect(find.text('₦135,000'), findsOneWidget);
  });

  testWidgets('large text and dark mode still fit', (t) async {
    await _pump(t, const Shell(), scale: 1.3, b: Brightness.dark);
    await _pump(t, const RequestDetailScreen(id: 'r1'), scale: 1.3);
    await _pump(t, const OrderDetailScreen(id: 'o1'), scale: 1.3);
  });
}
