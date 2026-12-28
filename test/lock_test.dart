import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/core/api.dart';
import 'package:zulhaco_admin/core/lock.dart';
import 'package:zulhaco_admin/main.dart';
import 'package:zulhaco_admin/screens/lock_screen.dart';
import 'package:zulhaco_admin/screens/shell.dart';
import 'package:zulhaco_admin/screens/sign_in.dart';
import 'package:zulhaco_admin/ui/forms.dart';

import 'flow_fixtures.dart';

class _Finger extends Biometrics {
  bool has = true;
  int asked = 0;
  Future<bool> Function() answer = () async => true;
  @override
  Future<bool> ready() async => has;
  @override
  Future<bool> ask(String why) {
    asked++;
    return answer();
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> hideInRecents(bool hide) async {}
}

late _Finger _finger;
late AppLock _lock;
late Api _api;
var _now = DateTime(2026, 12, 28, 9);

/// The whole app from a cold start, with [stored] already on the phone.
Future<void> _start(WidgetTester t, Map<String, String> stored, {int status = 200}) async {
  t.view.physicalSize = const Size(360 * 3, 740 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  FlutterSecureStorage.setMockInitialValues(stored);
  _api = Api(client: MockClient((r) async {
    return http.Response.bytes(utf8.encode(jsonEncode(flowData[Uri.decodeComponent(r.url.path)] ?? {})), status,
        headers: {'content-type': 'application/json; charset=utf-8'});
  }));
  _lock = AppLock(_api, biometrics: _finger, clock: () => _now);
  addTearDown(_lock.dispose);
  await _lock.start();
  await t.pumpWidget(ApiScope(api: _api, child: LockScope(lock: _lock, child: const ZulhacoAdmin())));
  await _api.start();
  await t.pumpAndSettle();
}

String get _me => '${(flowData['/api/app/me'] as Map)['uid']}';
Map<String, String> _session({bool lock = true, String? uid}) => {
      'session': 'token',
      'state': 'ok',
      'expires': '${DateTime.now().millisecondsSinceEpoch + 86400000}',
      'lockAsked': _me,
      if (lock) 'lock': uid ?? _me,
    };

Future<void> _leaveFor(WidgetTester t, Duration d) async {
  for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
    t.binding.handleAppLifecycleStateChanged(s);
  }
  _now = _now.add(d);
  for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
    t.binding.handleAppLifecycleStateChanged(s);
  }
  await t.pumpAndSettle();
}

void main() {
  setUp(() => _finger = _Finger());

  testWidgets('opens with a fingerprint', (t) async {
    await _start(t, _session());
    expect(_finger.asked, 1, reason: 'it asks by itself');
    expect(find.byType(LockScreen), findsNothing);
    expect(find.byType(Shell), findsOneWidget);
  });

  testWidgets('a refused finger keeps the app covered, and it can be tried again', (t) async {
    _finger.answer = () async => throw const LocalAuthException(code: LocalAuthExceptionCode.userCanceled);
    await _start(t, _session());
    expect(find.byType(LockScreen), findsOneWidget);
    expect(find.text('Not unlocked yet.'), findsOneWidget);
    // Nothing underneath can be touched or read aloud, and the back button does not get past.
    expect(find.byTooltip('Menu').hitTestable(), findsNothing);
    final left = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      left.add(c.method);
      return null;
    });
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
    expect(left, contains('SystemNavigator.pop'));
    expect(find.byType(LockScreen), findsOneWidget);
    _finger.answer = () async => true;
    await t.tap(find.text('Unlock with fingerprint'));
    await t.pumpAndSettle();
    expect(find.byType(LockScreen), findsNothing);
  });

  testWidgets('the password is the other way in: it signs out', (t) async {
    _finger.answer = () async => false;
    await _start(t, _session());
    await t.tap(find.text('Use password instead'));
    await t.pumpAndSettle();
    expect(find.byType(LockScreen), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(_api.token, null);
    expect(_lock.on, true, reason: 'still on for the next time they sign in');
  });

  testWidgets('locks after a minute away, not before, and keeps the open page', (t) async {
    await _start(t, _session());
    await _leaveFor(t, const Duration(seconds: 40));
    expect(_finger.asked, 1);
    final wait = Completer<bool>();
    _finger.answer = () => wait.future;
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    _now = _now.add(const Duration(minutes: 2));
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump();
    expect(find.byType(LockScreen), findsOneWidget, reason: 'covered in the very first frame');
    await t.pump(const Duration(milliseconds: 50));
    expect(_finger.asked, 2);
    wait.complete(true);
    await t.pumpAndSettle();
    expect(find.byType(LockScreen), findsNothing);
  });

  testWidgets('another person’s choice does not lock this one', (t) async {
    _finger.answer = () async => false;
    await _start(t, _session(uid: 'someone-else'));
    expect(_lock.on, false);
    expect(find.byType(LockScreen), findsNothing);
  });

  testWidgets('no sign-in, nothing to lock; an ended sign-in goes to the password', (t) async {
    await _start(t, {'lock': _me});
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(LockScreen), findsNothing);
    expect(_finger.asked, 0);
    await t.pumpWidget(const SizedBox());
    _finger.answer = () async => false;
    await _start(t, _session(), status: 401);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(LockScreen), findsNothing);
  });

  testWidgets('offered once after signing in; Settings turns it off', (t) async {
    await _start(t, _session(lock: false)..remove('lockAsked'));
    expect(find.text('Open with your fingerprint?'), findsOneWidget);
    await t.tap(find.text('Turn on'));
    await t.pumpAndSettle();
    expect(_finger.asked, 1, reason: 'one fingerprint to confirm');
    expect(_lock.on, true);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Menu').first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('side:settings')));
    await t.pumpAndSettle();
    await t.dragUntilVisible(find.text('Fingerprint unlock'), find.byType(ListView).last, const Offset(0, -200));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.ancestor(of: find.text('Fingerprint unlock'), matching: find.byType(Row)).first, matching: find.byType(ZSwitch)));
    await t.pumpAndSettle();
    expect(_lock.on, false);
    expect(await _lock.shouldOffer(), false, reason: 'not asked twice');
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('a phone with no fingerprint is told what to do', (t) async {
    _finger.has = false;
    await _start(t, _session(lock: false)..remove('lockAsked'));
    expect(find.text('Open with your fingerprint?'), findsNothing);
    expect(await _lock.turnOn(), contains('phone’s settings'));
    expect(_lock.on, false);
  });

  testWidgets('the eye shows and hides the password, keeping what was typed', (t) async {
    await _start(t, {});
    final box = find.descendant(of: find.byType(ZInput).last, matching: find.byType(TextField));
    await t.enterText(box, 'secret-1');
    expect(t.widget<TextField>(box).obscureText, true);
    await t.tap(find.bySemanticsLabel('Show password'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(box).obscureText, false);
    expect(find.text('secret-1'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Hide password'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(box).obscureText, true);
  });
}
