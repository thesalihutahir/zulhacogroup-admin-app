import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Short action sounds, the same notes as the website's (lib/sound.js), kept in assets/sounds. They follow the phone's
/// silent mode and never stop the person's music. The switch in Settings is kept on this phone only.
class Sound {
  static const _store = FlutterSecureStorage();
  static final on = ValueNotifier<bool>(true);
  static final _players = <String, AudioPlayer>{};
  static final bool _test = Platform.environment.containsKey('FLUTTER_TEST');

  static Future<void> start() async {
    if (_test) return;
    try {
      on.value = await _store.read(key: 'sound') != 'off';
      await AudioPlayer.global
          .setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers, respectSilence: true).build());
    } catch (_) {/* no sound is never a reason to stop */}
  }

  static Future<void> set(bool v) async {
    on.value = v;
    if (v) play('success');
    if (!_test) await _store.write(key: 'sound', value: v ? 'on' : 'off');
  }

  /// success, payment, scan, notify, open, close, tap or error.
  static void play(String name) {
    if (_test || !on.value) return;
    unawaited(() async {
      try {
        final p = _players[name] ??= AudioPlayer();
        await p.stop();
        await p.play(AssetSource('sounds/$name.wav'));
      } catch (_) {/* no sound is never a reason to stop */}
    }());
  }
}
