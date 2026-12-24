// Screenshot tool, not part of CI: renders app screens with the real Inter font from fixtures,
// so they can be compared with the website. Run:
//   flutter test test/shots_tool.dart --dart-define=FIX=/path/to/fixtures --dart-define=OUT=/tmp/appshots
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/core/api.dart';
import 'package:zulhaco_admin/core/theme.dart';
import 'package:zulhaco_admin/main.dart';
import 'package:zulhaco_admin/screens/router.dart';
import 'package:zulhaco_admin/screens/shell.dart';
import 'package:zulhaco_admin/screens/sign_in.dart';

const fix = String.fromEnvironment('FIX', defaultValue: '/tmp/appfix');
const out = String.fromEnvironment('OUT', defaultValue: '/tmp/appshots');
const paths = String.fromEnvironment('PATHS', defaultValue: '/admin');
const height = int.fromEnvironment('H', defaultValue: 844);

Future<void> _fonts() async {
  final l = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final f = File('assets/fonts/Inter-$w.ttf');
    if (f.existsSync()) l.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  }
  await l.load();
}

Map<String, Object> _load() {
  final m = <String, Object>{};
  for (final f in Directory(fix).listSync().whereType<File>()) {
    final path = '/${f.uri.pathSegments.last.replaceAll('.json', '').replaceAll('__', '/')}';
    m[path] = jsonDecode(f.readAsStringSync());
  }
  return m;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets('shots', (t) async {
    await t.runAsync(_fonts);
    final data = _load();
    final runs = [
      for (final b in [Brightness.light, Brightness.dark])
        for (final path in paths.split(',')) (b, path),
    ];
    for (final (b, path) in runs) {
      t.view.physicalSize = Size(390 * 2, height * 2.0);
      t.view.devicePixelRatio = 2;
      final api = Api(
        client: MockClient(
          (r) async => http.Response.bytes(
            utf8.encode(jsonEncode(data[r.url.path] ?? {})),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      );
      api.state = AuthState.signedIn;
      api.me = Map<String, dynamic>.from(data['/api/app/me'] as Map? ?? {});
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ApiScope(
            api: api,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildTheme(b),
              home: switch (path) {
                '/admin/login' => const LoginScreen(),
                '/admin/2fa' => const CodeScreen(),
                _ => const Shell(),
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final side = path.endsWith('#side'); // '#side': shoot with the sidebar menu open
      final p = path.replaceAll('#side', '');
      if (p != '/admin' && p != '/admin/login' && p != '/admin/2fa') {
        openHref(key.currentContext!, p);
        await t.pumpAndSettle();
      }
      if (side) {
        await t.tap(find.byTooltip('Menu').first);
        await t.pumpAndSettle();
      }
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory(out).createSync(recursive: true);
        File('$out/${path.replaceAll('/', '_').replaceAll('#', '-')}_${b.name}.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
  });
}
