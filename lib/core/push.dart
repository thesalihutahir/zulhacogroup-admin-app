import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../screens/router.dart' show routeFor, shellNav;
import 'api.dart';
import 'widgets.dart' show toast;

/// Phone notifications through Firebase Cloud Messaging. Starts once someone is signed in and the website gives
/// the Firebase ids (GET /api/app/config "push"); registers this phone's token with POST /api/app/push, and takes
/// it off again on sign-out. Android shows the notifications with the Zulhaco sounds (channels in MainActivity);
/// tapping one opens its page. While the app is open, a toast shows instead and the bell count refreshes.
class PhonePush {
  PhonePush(this.api) {
    api.addListener(_check);
    api.beforeSignOut = _off;
  }

  final Api api;
  bool _busy = false, _on = false;
  String? _token;
  final _subs = <StreamSubscription>[];

  /// Something arrived while the app was open: the shell refreshes its bell count.
  static final received = ValueNotifier<int>(0);

  /// A page to open once the admin frame is up (the app was started by tapping a notification).
  static String? pending;

  Future<void> _check() async {
    final cfg = api.pushConfig, key = api.firebaseKey;
    if (_on || _busy || api.state != AuthState.signedIn || cfg == null || key == null) return;
    _busy = true;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: key,
            appId: '${cfg['appId']}',
            messagingSenderId: '${cfg['senderId']}',
            projectId: '${cfg['projectId']}',
          ),
        );
        _listen();
      }
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      // The registration-token API is deprecated in favour of installation ids (register/onRegistered), which
      // need a new manifest switch and turn tokens off; tokens are what the server's FCM v1 send uses today.
      // ignore: deprecated_member_use
      final t = await fm.getToken();
      if (t != null) await _register(t);
      _on = true;
    } catch (e) {
      debugPrint('push: $e'); // tried again the next time the sign-in state changes
    } finally {
      _busy = false;
    }
  }

  void _listen() {
    final fm = FirebaseMessaging.instance;
    // ignore: deprecated_member_use
    _subs.add(fm.onTokenRefresh.listen((t) {
      if (api.state == AuthState.signedIn) unawaited(_register(t).catchError((_) {}));
    }));
    _subs.add(FirebaseMessaging.onMessage.listen((m) {
      received.value++;
      final ctx = shellNav.currentContext;
      final n = m.notification;
      if (ctx != null && ctx.mounted && n != null) toast(ctx, [n.title, n.body].whereType<String>().where((s) => s.isNotEmpty).join(': '), info: true);
    }));
    _subs.add(FirebaseMessaging.onMessageOpenedApp.listen(_open));
    unawaited(fm.getInitialMessage().then((m) {
      if (m != null) _open(m);
    }));
  }

  Future<void> _register(String t) async {
    await api.post('/api/app/push', {'token': t}, idempotent: false);
    _token = t;
  }

  static void _open(RemoteMessage m) {
    final href = '${m.data['href'] ?? ''}';
    if (!href.startsWith('/admin')) return;
    final nav = shellNav.currentState;
    if (nav == null) {
      pending = href;
    } else {
      nav.push(routeFor(href));
    }
  }

  /// Opens the page a notification asked for, if the app was started by one.
  static String? takePending() {
    final h = pending;
    pending = null;
    return h;
  }

  Future<void> _off() async {
    final t = _token;
    _on = false;
    _token = null;
    if (t == null) return;
    await api.post('/api/app/push', {'token': t, 'action': 'off'}, idempotent: false);
  }
}
