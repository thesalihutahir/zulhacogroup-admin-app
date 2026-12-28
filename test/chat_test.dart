import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/core/api.dart';
import 'package:zulhaco_admin/core/live.dart';
import 'package:zulhaco_admin/core/theme.dart';
import 'package:zulhaco_admin/main.dart';
import 'package:zulhaco_admin/screens/chat.dart';
import 'package:zulhaco_admin/screens/page.dart';

/// A live connection the test speaks through.
class _Socket extends Stream<dynamic> implements WebSocket {
  final incoming = StreamController<dynamic>(sync: true);
  final sent = <Map>[];
  bool closed = false;
  @override
  StreamSubscription<dynamic> listen(void Function(dynamic)? onData, {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      incoming.stream.listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  void add(dynamic data) {
    if (data != 'ping') sent.add(jsonDecode('$data') as Map);
  }

  @override
  Future<dynamic> close([int? code, String? reason]) async => closed = true;
  void say(Map m) => incoming.add(jsonEncode(m));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

Map _msg(String id, String text, {String side = 'customer', String by = 'Aisha', bool internal = false, List files = const []}) =>
    {'id': id, 'at': 1798421400000, 'side': side, 'by': by, 'text': text, 'internal': internal, 'files': files};

void main() {
  late List<Map> chat;
  late List<(String, Map)> posts;
  late List<_Socket> sockets;
  var failing = false, loads = 0;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    chat = [_msg('a', 'Hello')];
    posts = [];
    sockets = [];
    failing = false;
    loads = 0;
    liveOpener = (url) async {
      expect('$url', 'wss://zulhacogroup.com/api/live/socket?pass=p1');
      sockets.add(_Socket());
      return sockets.last;
    };
  });
  tearDown(() => liveOpener = null);

  Api api() => Api(client: MockClient((r) async {
        final p = r.url.path;
        Object body = {};
        if (r.method == 'PUT') return http.Response('', 200);
        if (r.method == 'POST') posts.add((p, jsonDecode(r.body) as Map));
        if (p.startsWith('/api/files/')) return http.Response.bytes(_png, 200, headers: {'content-type': 'image/png'});
        if (p == '/api/live') body = {'live': true, 'pass': 'p1', 'uid': 'me'};
        if (p == '/api/chat/upload') body = {'url': 'https://storage.example/x', 'receipt': 'R1', 'contentType': 'image/png'};
        if (p == '/api/page') body = {'n': ++loads};
        if (p == '/api/chat') {
          if (r.method == 'POST') {
            if (failing) return http.Response('{"error":"Try again."}', 500);
            final b = posts.last.$2;
            chat = [...chat, _msg('staff-${b['sendId']}', '${b['body']}', side: 'staff', by: 'Test Desk', internal: b['internal'] == true)];
          }
          body = {'messages': chat};
        }
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});
      }))
        ..state = AuthState.signedIn;

  Future<void> open(WidgetTester t, Widget child, {double scale = 1}) async {
    t.view.physicalSize = const Size(360 * 3, 740 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(ApiScope(
        api: api(),
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
          home: Scaffold(body: child),
        )));
    await t.pumpAndSettle();
  }

  testWidgets('A new message and "is typing" show by themselves', (t) async {
    await open(t, const ChatView(requestId: 'r1'));
    expect(find.text('Hello'), findsOneWidget);
    sockets.single.say({'t': 'typing', 'id': 'x', 'name': 'Aisha', 'side': 'customer', 'on': true});
    await t.pump();
    expect(find.text('Aisha is typing'), findsOneWidget);
    chat = [...chat, _msg('b', 'Is it ready?')];
    sockets.single.say({'t': 'messages'});
    await t.pumpAndSettle();
    expect(find.text('Is it ready?'), findsOneWidget);
    expect(find.text('Aisha is typing'), findsNothing);
  });

  testWidgets('Typing is told to the customer, but not while writing a team note', (t) async {
    await open(t, const ChatView(requestId: 'r1'));
    await t.enterText(find.byType(TextField), 'One moment');
    await t.pump();
    expect(sockets.single.sent, [
      {'t': 'typing', 'on': true}
    ]);
    await t.pump(const Duration(seconds: 5));
    expect(sockets.single.sent.last, {'t': 'typing', 'on': false});
    await t.tap(find.text('Team only'));
    await t.pump();
    await t.enterText(find.byType(TextField), 'Call the printer');
    await t.pump(const Duration(seconds: 5));
    expect(sockets.single.sent.length, 2);
    await t.tap(find.byTooltip('Send'));
    await t.pumpAndSettle();
    expect(posts.last.$2['internal'], true);
    expect(find.text('Test Desk (team only)'), findsOneWidget);
  });

  testWidgets('A picture is sent, and a message that did not go can be sent again', (t) async {
    await open(t, ChatView(requestId: 'r1', pick: (_) async => [ChatFile('sign.png', Uint8List.fromList(_png), 'image/png', w: 1, h: 1)]));
    await t.tap(find.byTooltip('Attach pictures or files'));
    await t.pumpAndSettle();
    await t.tap(find.text('Pictures'));
    await t.pumpAndSettle();
    failing = true;
    await t.tap(find.byTooltip('Send'));
    await t.pumpAndSettle();
    expect(find.text('Not sent. Tap to try again'), findsOneWidget);
    failing = false;
    await t.tap(find.text('Not sent. Tap to try again'));
    await t.pumpAndSettle();
    expect(find.text('Not sent. Tap to try again'), findsNothing);
    final sends = posts.where((p) => p.$1 == '/api/chat').toList();
    expect(sends.length, 2);
    expect(sends[0].$2['sendId'], sends[1].$2['sendId']);
    expect((sends[1].$2['files'] as List).single['receipt'], 'R1');
    expect(posts.where((p) => p.$1 == '/api/chat/upload').length, 1); // not uploaded twice
    await t.pump(const Duration(seconds: 8)); // the error note leaves
  });

  testWidgets('A picture opens full screen; a file being checked does not open', (t) async {
    chat = [
      _msg('a', '', files: [
        {'id': 'f1', 'name': 'shop.png', 'size': 9, 'picture': true, 'small': false, 'w': 3, 'h': 2, 'status': 'clean'},
        {'id': 'f2', 'name': 'brief.pdf', 'size': 9, 'picture': false, 'status': 'pending'},
      ])
    ];
    await open(t, const ChatView(requestId: 'r1'), scale: 1.6);
    expect(find.text('Being checked, please wait'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Open shop.png'));
    await t.pumpAndSettle();
    expect(find.byType(PictureViewer), findsOneWidget);
    expect(find.byTooltip('Save to this phone'), findsOneWidget);
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
  });

  testWidgets('An open page loads again after a change, and not for other people\'s notifications', (t) async {
    await open(t, DataPage(
        path: '/x',
        load: (c) async => Map<String, dynamic>.from(await ApiScope.read(c).get('/api/page') as Map),
        builder: (_, d, _) => [Text('Load ${d['n']}')]));
    expect(find.text('Load 1'), findsOneWidget);
    liveChanges.add((what: {'payments'}, mine: true));
    liveChanges.add((what: {'invoices'}, mine: true));
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('Load 2'), findsOneWidget);
    liveChanges.add((what: {'inbox'}, mine: false));
    await t.pump(const Duration(seconds: 10));
    expect(find.text('Load 2'), findsOneWidget);
  });
}
