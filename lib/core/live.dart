import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'api.dart';
import 'config.dart';

/// Something the company's records changed: which kinds ("requests", "payments", "inbox"), never what they say.
/// [mine]: false when only other people's notifications changed.
typedef LiveChange = ({Set<String> what, bool mine});

/// Opens the socket. Tests put their own here; without one they simply have no live connection.
typedef LiveOpener = Future<WebSocket> Function(Uri url);
LiveOpener? liveOpener = Platform.environment.containsKey('FLUTTER_TEST') ? null : ((url) => WebSocket.connect('$url'));

/// Told about every change while the app is open. Pages load their data again when they hear one.
final liveChanges = StreamController<LiveChange>.broadcast();

/// One live connection to the website (POST /api/live, then /api/live/socket), like lib/live-client.js. It comes back
/// by itself after a lost network, and rests while the app is in the background.
class LiveLine {
  LiveLine(this.api, this.body, {required this.onEvent, this.onCheck, this.checkEvery = const Duration(seconds: 20)}) {
    if (liveOpener == null) return;
    _life = AppLifecycleListener(onShow: _wake, onHide: _rest);
    _tick = Timer.periodic(checkEvery, (_) => _beat());
    _open();
  }

  final Api api;
  final Map<String, dynamic> body;
  final void Function(Map event) onEvent;

  /// Something may have been missed: load again.
  final VoidCallback? onCheck;
  final Duration checkEvery;

  AppLifecycleListener? _life;
  Timer? _tick, _retry;
  WebSocket? _ws;
  String? uid;
  bool _over = false, _asleep = false, _opening = false;
  int _tries = 0, _opened = 0;
  DateTime _heard = DateTime.now();

  Future<void> _open() async {
    if (_over || _asleep || _opening || _ws != null) return;
    _opening = true;
    WebSocket? ws;
    try {
      final j = await api.post('/api/live', body, idempotent: false);
      uid = j['uid'] as String?;
      if (j['live'] == true && !_over) {
        final base = site('/api/live/socket', {'pass': '${j['pass']}'});
        ws = await liveOpener!(base.replace(scheme: base.scheme == 'http' ? 'ws' : 'wss')).timeout(const Duration(seconds: 20));
      }
    } on ApiError catch (e) {
      if (e.status == 401 || e.status == 403) _over = true; // signed out, or not theirs to follow
    } catch (_) {/* tried again below */}
    _opening = false;
    if (_over || _asleep) {
      unawaited(ws?.close());
      return;
    }
    if (ws == null) return _again();
    _ws = ws;
    _tries = 0;
    _heard = DateTime.now();
    if (_opened++ > 0) onCheck?.call();
    ws.listen((m) {
      _heard = DateTime.now();
      if (m is! String || m == 'pong') return;
      try {
        onEvent(jsonDecode(m) as Map);
      } catch (_) {/* not one of ours */}
    }, onDone: () => _lost(ws!), onError: (_) => _lost(ws!), cancelOnError: true);
  }

  void _lost(WebSocket ws) {
    if (_ws != ws) return;
    _ws = null;
    _again();
  }

  // 1 s, 2 s, 4 s … up to half a minute, spread out so that not every phone comes back in the same instant.
  void _again() {
    if (_over || _asleep) return;
    _retry?.cancel();
    final ms = min(30000, 1000 << min(_tries++, 5));
    _retry = Timer(Duration(milliseconds: (ms * (.7 + Random().nextDouble() * .6)).round()), _open);
  }

  void _beat() {
    if (_over || _asleep) return;
    final ws = _ws;
    if (ws == null) return onCheck?.call();
    if (DateTime.now().difference(_heard) > checkEvery * 3) {
      _ws = null; // a dead connection that never said so
      unawaited(ws.close());
      _again();
    } else {
      ws.add('ping');
    }
  }

  void _rest() {
    _asleep = true;
    _retry?.cancel();
    final ws = _ws;
    _ws = null;
    unawaited(ws?.close());
  }

  void _wake() {
    if (!_asleep) return;
    _asleep = false;
    _tries = 0;
    onCheck?.call();
    _open();
  }

  void send(Map event) => _ws?.add(jsonEncode(event));

  void close() {
    _over = true;
    _life?.dispose();
    _tick?.cancel();
    _rest();
  }
}
