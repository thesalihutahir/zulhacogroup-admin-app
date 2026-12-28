import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zulhaco_admin/screens/scan_box.dart';

import 'fake_camera.dart';
import 'open_app.dart';

/// The scanner: a code found, refused, and a camera that does not start.
void main() {
  late FakeCamera cam;
  const code = 'https://zulhacogroup.com/v/o/ZG-AP-2026-0001/3LYZTKEK';
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    MobileScannerPlatform.instance = cam = FakeCamera();
  });

  int lookUps() => posts.where((p) => p.$1 == '/api/admin/handover').length;

  testWidgets('a scanned code is looked up once, says so, then shows its job', (t) async {
    await openApp(t, '/admin/scan');
    cam.show(code);
    await t.pump();
    cam.show(code); // still in view
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Code matches'), findsOneWidget);
    expect(find.text('20 T-shirts. Code matches.'), findsNothing); // the tick first
    await t.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.text('20 T-shirts. Code matches.'), findsOneWidget);
    expect(lookUps(), 1);
  });

  testWidgets('a refused code says why, and can be tried again once it has been away', (t) async {
    await openApp(t, '/admin/scan', over: {'POST /api/admin/handover': (400, {'error': 'No job has that code.'})});
    cam.show(code);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('That one did not work'), findsOneWidget);
    expect(find.text('No job has that code.'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1200));
    await t.pumpAndSettle();
    expect(find.text('Point at the code on the receipt'), findsOneWidget);
    cam.show(code); // it never left
    await t.pumpAndSettle();
    expect(lookUps(), 1);
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 1600)));
    cam.show(code);
    await t.pump();
    expect(lookUps(), 2);
    await t.pump(const Duration(milliseconds: 1200));
  });

  testWidgets('after a job label opened its page, going back scans again', (t) async {
    await openApp(t, '/admin/scan');
    cam.show('https://zulhacogroup.com/admin/jobs/designJob');
    await t.pumpAndSettle(const Duration(milliseconds: 700));
    expect(find.textContaining('Job ZG-PR-2026-0004'), findsOneWidget);
    cam.show(code); // the camera is under the page now
    await t.pumpAndSettle();
    expect(lookUps(), 0);
    Navigator.of(t.element(find.textContaining('Job ZG-PR-2026-0004'))).pop();
    await t.pumpAndSettle();
    expect(find.text('Point at the code on the receipt'), findsOneWidget);
    cam.show(code);
    await t.pumpAndSettle(const Duration(milliseconds: 700));
    expect(find.text('20 T-shirts. Code matches.'), findsOneWidget);
  });

  testWidgets('leaving while a code is being answered does nothing more', (t) async {
    await openApp(t, '/admin/scan');
    cam.show(code);
    await t.pump();
    await t.tap(find.text('Type code'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('Find the job'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a blocked camera says so, and Try again opens it once it is allowed', (t) async {
    cam.refuse = MobileScannerErrorCode.permissionDenied;
    await openApp(t, '/admin/scan');
    expect(find.textContaining('The camera is blocked'), findsOneWidget);
    expect(find.text('Type the code'), findsOneWidget);
    cam.refuse = null;
    await tapOn(t, find.text('Try again'));
    expect(find.text('Point at the code on the receipt'), findsOneWidget);
  });

  testWidgets('with animations on it moves, and stops when it leaves the screen', (t) async {
    await t.pumpWidget(MaterialApp(home: Center(child: SizedBox(width: 340, child: ScanBox(onCode: (_) async => null, onType: () {})))));
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(seconds: 1));
    expect(t.hasRunningAnimations, isTrue);
    cam.show(code);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    expect(t.hasRunningAnimations, isFalse);
  });

  test('the corners close in on the code and stay inside the picture (website tests/scan-frame.test.mjs)', () {
    const picture = Size(720, 1280), box = Size(360, 400);
    List<Offset> square(double x, double y, double s) => [Offset(x, y), Offset(x + s, y), Offset(x + s, y + s), Offset(x, y + s)];
    final mid = lockOn(square(260, 540, 200), picture, box)!;
    expect(mid.center, const Offset(180, 200));
    expect(mid.width, 124); // 200 at half size, and 12 on each side
    for (final (x, y, s) in [(0.0, 0.0, 60.0), (640.0, 1200.0, 80.0), (0.0, 0.0, 720.0)]) {
      final r = lockOn(square(x, y, s), picture, box)!;
      expect(r.left >= 13.9 && r.top >= 13.9 && r.right <= 346.1 && r.bottom <= 386.1, isTrue, reason: '$r');
    }
    expect(lockOn(square(360, 640, 4), picture, box)!.width, 68);
    expect(lockOn(const [], picture, box), isNull);
  });
}
