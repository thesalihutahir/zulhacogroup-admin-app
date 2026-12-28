import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';

import 'api.dart';

/// The phone's own fingerprint check (replaced in tests). The app never sees the fingerprint, only yes or no.
class Biometrics {
  Biometrics();
  late final _auth = LocalAuthentication();

  /// The phone has a reader and at least one fingerprint (or face) saved.
  Future<bool> ready() async => (await _auth.getAvailableBiometrics()).isNotEmpty;

  /// Never falls back to the phone's PIN: a person who knows only the PIN must use the Zulhaco password.
  Future<bool> ask(String why) => _auth.authenticate(
        localizedReason: why,
        biometricOnly: true,
        sensitiveTransaction: false,
        authMessages: const [AndroidAuthMessages(signInTitle: 'Zulhaco Admin', cancelButton: 'Cancel')],
      );
  Future<void> stop() => _auth.stopAuthentication();

  /// Leaves the app's picture out of the phone's recent apps (Android 13 and later). Screenshots still work.
  Future<void> hideInRecents(bool hide) => const MethodChannel('zulhaco/screen').invokeMethod('hideInRecents', hide);
}

/// The phone did not give the key for sending money. [gone]: there is no key any more, so the password is needed.
class SendKeyError implements Exception {
  SendKeyError(this.message, {this.gone = false});
  final String message;
  final bool gone;
}

/// The key for sending money, kept by the phone's secure chip (SendKey.kt; replaced in tests). Saving and reading it
/// each take one fingerprint, and adding a fingerprint to the phone destroys it.
class SendKeyStore {
  const SendKeyStore();
  static const _ch = MethodChannel('zulhaco/send');

  /// The phone has a strong enough reader. A simple face unlock is not: it cannot open the secure chip.
  Future<bool> ready() async => await _ch.invokeMethod<bool>('ready') ?? false;
  Future<void> save(String key) => _ch.invokeMethod('save', key);
  /// The phone's prompt says [title] and [text]; its other button is "Use my password".
  Future<String?> read(String title, String text) => _ch.invokeMethod<String>('read', {'title': title, 'text': text});
  Future<void> clear() => _ch.invokeMethod('clear');
}

/// Fingerprint unlock. When a person turns it on, this phone asks for their fingerprint each time the app opens and
/// when it comes back after a minute away. Their sign-in stays as it was underneath, so it works without internet; the
/// password is always the other way in. The choice is kept on this phone, for that person only.
class AppLock extends ChangeNotifier with WidgetsBindingObserver {
  AppLock(this._api, {Biometrics? biometrics, FlutterSecureStorage? storage, this._keys = const SendKeyStore(), DateTime Function()? clock})
      : _bio = biometrics ?? Biometrics(),
        _store = storage ?? const FlutterSecureStorage(),
        _now = clock ?? DateTime.now {
    WidgetsBinding.instance.addObserver(this);
    _api.addListener(_signIn);
  }
  static const _kUid = 'lock', _kAsked = 'lockAsked', _kSends = 'sendUid';
  static const away = Duration(minutes: 1);

  final Api _api;
  final Biometrics _bio;
  final FlutterSecureStorage _store;
  final SendKeyStore _keys;
  final DateTime Function() _now;
  String? _sends; // who confirms transfers with this phone's fingerprint
  String? _uid; // who turned it on
  DateTime? _left;

  bool get on => _uid != null;
  bool locked = false;
  bool busy = false; // the phone is asking right now
  String message = ''; // why it did not open

  /// Reads the choice before anything shows, so a locked app never flashes its pages.
  Future<void> start() async {
    try {
      _sends = await _store.read(key: _kSends);
      _uid = await _store.read(key: _kUid);
      if (_uid == null) return;
      unawaited(_quiet(() => _bio.hideInRecents(true)));
      // Only a finished sign-in is worth locking; without one the sign-in page shows anyway.
      if (await _store.read(key: 'session') != null && await _store.read(key: 'state') == 'ok') {
        locked = true;
        notifyListeners();
      }
    } catch (_) {/* storage could not be read: the sign-in cannot be read either, so the sign-in page shows */}
  }

  Future<bool> available() async {
    try {
      return await _bio.ready();
    } catch (_) {
      return false;
    }
  }

  /// Turns it on after one successful fingerprint. Returns null, or why not.
  Future<String?> turnOn() async {
    final uid = '${_api.me?['uid'] ?? ''}';
    if (uid.isEmpty) return 'Connect to the internet once, then try again.';
    if (!await available()) return 'Add a fingerprint in your phone’s settings first, then come back.';
    final no = await _ask('Confirm your fingerprint to turn on unlock');
    if (no != null) return no;
    await _store.write(key: _kUid, value: uid);
    _uid = uid;
    unawaited(_quiet(() => _bio.hideInRecents(true)));
    notifyListeners();
    return null;
  }

  Future<void> turnOff() async {
    await _store.delete(key: _kUid);
    _uid = null;
    locked = false;
    unawaited(_quiet(() => _bio.hideInRecents(false)));
    notifyListeners();
  }

  /// Asks for the fingerprint and opens the app.
  Future<void> unlock() async {
    if (busy || !locked) return;
    final no = await _ask('Unlock with your fingerprint');
    if (!locked) return;
    if (no == null) {
      locked = false;
      _left = null;
    }
    message = no ?? '';
    notifyListeners();
  }

  /// Whether to offer it to this person now: the phone can do it, it is off, and they were not asked before here.
  Future<bool> shouldOffer() async {
    final uid = '${_api.me?['uid'] ?? ''}';
    if (on || uid.isEmpty || !await available()) return false;
    if (await _store.read(key: _kAsked) == uid) return false;
    await _store.write(key: _kAsked, value: uid);
    return true;
  }

  /// This person confirms their transfers with this phone's fingerprint.
  bool get sends => _sends != null && _sends == '${_api.me?['uid'] ?? ''}';

  Future<bool> canSend() async {
    try {
      return await _keys.ready();
    } catch (_) {
      return false;
    }
  }

  /// After the password was typed ([idToken] is its proof): the website trusts this phone, and the phone keeps the key
  /// behind the fingerprint. Returns null, or why not.
  Future<String?> setUpSending(String idToken) async {
    try {
      final r = await _api.post('/api/admin/trusted-phone', {'idToken': idToken}, idempotent: false);
      await _guard(() => _keys.save('${r['phoneKey']}'));
      _sends = '${_api.me?['uid'] ?? ''}';
      await _store.write(key: _kSends, value: _sends);
      notifyListeners();
      return null;
    } catch (_) {
      await stopSending();
      return 'Your fingerprint was not set up for sending money. You can try again next time.';
    }
  }

  /// One fingerprint, and the key that proves it to the website. Throws [SendKeyError].
  Future<String> sendKey(String title, String text) async {
    const gone = 'This phone’s fingerprint is no longer set up for sending money. Use your password.';
    try {
      final k = await _guard(() => _keys.read(title, text));
      if (k != null) return k;
    } on PlatformException catch (e) {
      if (e.code == 'cancelled') throw SendKeyError(''); // they would rather type the password
      if (e.code == 'locked') throw SendKeyError('Too many tries. Nothing was sent. Use your password.');
    } on MissingPluginException {/* treated as gone */}
    await forgetSending();
    throw SendKeyError(gone, gone: true);
  }

  /// The key leaves this phone.
  Future<void> forgetSending() async {
    _sends = null;
    await _quiet(_keys.clear);
    await _quiet(() => _store.delete(key: _kSends));
    notifyListeners();
  }

  /// The key leaves this phone and the website stops trusting it.
  Future<void> stopSending() async {
    await forgetSending();
    await _quiet(() => _api.post('/api/admin/trusted-phone', {'off': true}, idempotent: false));
  }

  /// While the phone asks, coming back to the app does not lock it.
  Future<R> _guard<R>(Future<R> Function() f) async {
    busy = true;
    notifyListeners();
    try {
      return await f();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<String?> _ask(String why) async {
    if (busy) return 'Your phone is already asking.';
    busy = true;
    notifyListeners();
    try {
      return await _bio.ask(why) ? null : 'That was not recognised. Try again.';
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.userRequestedFallback =>
          'Not unlocked yet.',
        LocalAuthExceptionCode.temporaryLockout => 'Too many tries. Wait 30 seconds, or use your password.',
        LocalAuthExceptionCode.biometricLockout => 'Too many tries. Unlock your phone with its PIN first, or use your password.',
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.noBiometricHardware =>
          'There is no fingerprint on this phone. Use your password.',
        _ => 'The fingerprint reader did not answer. Try again, or use your password.',
      };
    } catch (_) {
      return 'The fingerprint reader did not answer. Try again, or use your password.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Signed out: nothing left to lock. Someone else signed in: the last person's choice does not apply to them.
  void _signIn() {
    if (_api.state == AuthState.signedOut || _api.state == AuthState.needsCode) {
      if (!locked) return;
      locked = false;
      message = '';
      if (busy) unawaited(_quiet(_bio.stop));
      notifyListeners();
      return;
    }
    final uid = _api.me?['uid'];
    if (on && uid != null && uid != _uid) unawaited(turnOff());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      if (!locked) _left ??= _now();
    } else if (state == AppLifecycleState.resumed) {
      final left = _left;
      _left = null;
      if (left == null || !on || locked || busy || _api.state != AuthState.signedIn) return;
      final gone = _now().difference(left);
      if (gone < away && !gone.isNegative) return;
      locked = true;
      message = '';
      notifyListeners();
    }
  }

  /// While locked, the back button leaves the app instead of moving the hidden page.
  @override
  Future<bool> didPopRoute() async {
    if (!locked) return false;
    await SystemNavigator.pop();
    return true;
  }

  Future<void> _quiet(Future<void> Function() f) async {
    try {
      await f();
    } catch (_) {/* an older phone, or nothing to stop */}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _api.removeListener(_signIn);
    super.dispose();
  }
}
