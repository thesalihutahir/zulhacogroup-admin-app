import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/core/api.dart';
import 'package:zulhaco_admin/core/lock.dart';
import 'package:zulhaco_admin/core/theme.dart';
import 'package:zulhaco_admin/main.dart';
import 'package:zulhaco_admin/screens/lock_screen.dart';
import 'package:zulhaco_admin/screens/router.dart';
import 'package:zulhaco_admin/screens/shell.dart';
import 'package:zulhaco_admin/ui/kit.dart';

import 'flow_fixtures.dart';

/// What the app sent, as (path, body).
final posts = <(String, Map)>[];

/// Opens the whole app at [href]. [over]: other answers, by path ("POST /…" for a post).
Future<void> openApp(WidgetTester t, String href, {double scale = 1, Brightness b = Brightness.light, Map<String, Object> over = const {}, AppLock Function(Api)? lock}) async {
  t.view.physicalSize = const Size(360 * 3, 740 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  posts.clear();
  final data = {...flowData, ...over};
  final api = Api(client: MockClient((r) async {
    final path = Uri.decodeComponent(r.url.path), post = r.method == 'POST';
    if (post) posts.add((path, jsonDecode(r.body) as Map));
    final a = data[post ? 'POST $path' : path] ?? {};
    final (code, body) = a is (int, Object) ? a : (200, a); // (400, {'error': …}): the website refuses
    return http.Response.bytes(utf8.encode(jsonEncode(body)), code, headers: {'content-type': 'application/json; charset=utf-8'});
  }))
    ..state = AuthState.signedIn
    ..me = Map<String, dynamic>.from(data['/api/app/me'] as Map);
  await t.pumpWidget(const SizedBox());
  final app = MaterialApp(
        theme: buildTheme(b),
        // The scanner keeps moving while it looks, so tests that wait for everything to settle open it with animations off.
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: href.startsWith('/admin/scan')), child: child!),
        home: const Shell(),
      );
  final l = lock?.call(api);
  if (l != null) {
    addTearDown(l.dispose);
    await l.start();
  }
  await t.pumpWidget(ApiScope(api: api, child: l == null ? app : LockScope(lock: l, child: app)));
  await t.pumpAndSettle();
  if (href != '/admin') {
    openHref(t.element(find.byType(Shell)), href);
    await t.pumpAndSettle();
  }
}

Future<void> tapOn(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

ZButton buttonOf(WidgetTester t, String label) => t.widget<ZButton>(find.widgetWithText(ZButton, label));
