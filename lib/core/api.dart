import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'config.dart';

/// An error the person can read (the website's own message where it gave one).
class ApiError implements Exception {
  ApiError(this.message, [this.status = 0, this.code]);
  final String message;
  final int status;
  /// No answer of the website's own: what was asked may still have been done.
  bool get noAnswer => status == 0 || message.startsWith('Something went wrong');
  final String? code; // what kind of refusal, when the app acts on it ("reference_used", "part_saved")
  @override
  String toString() => message;
}

enum AuthState { loading, signedOut, needsCode, needsEnroll, signedIn }

/// Talks to the website. The session is the website's own signed session, kept in the phone's encrypted storage and
/// sent as "Authorization: Bearer". It lasts 14 days; "Sign out everywhere" on the website ends it at once.
class Api extends ChangeNotifier {
  Api({http.Client? client, FlutterSecureStorage? storage})
      : _http = client ?? http.Client(),
        _store = storage ?? const FlutterSecureStorage();

  final http.Client _http;
  final FlutterSecureStorage _store;
  static const _kToken = 'session', _kExpires = 'expires', _kState = 'state';
  static const _timeout = Duration(seconds: 25);

  String? _token;
  AuthState state = AuthState.loading;
  Map<String, dynamic>? me;
  String? _firebaseKey;
  int minBuild = 0;

  /// The public Firebase web key (also used to start phone notifications).
  String? get firebaseKey => _firebaseKey;

  /// Phone notification ids from the website ({appId, senderId, projectId}); null until the Android app is set up
  /// in Firebase, and then the app simply has no phone notifications.
  Map<String, dynamic>? pushConfig;

  /// Runs just before signing out (the phone stops getting this person's notifications).
  Future<void> Function()? beforeSignOut;

  String? get token => _token;

  /// Appearance (Light, Dark or follow this device), kept on this phone like the website's ThemeToggle.
  String theme = 'system';
  Future<void> setTheme(String t) async {
    theme = t;
    await _store.write(key: 'theme', value: t);
    notifyListeners();
  }

  Future<void> start() async {
    theme = await _store.read(key: 'theme') ?? 'system';
    _token = await _store.read(key: _kToken);
    final exp = int.tryParse(await _store.read(key: _kExpires) ?? '') ?? 0;
    final saved = await _store.read(key: _kState);
    if (_token == null || exp < DateTime.now().millisecondsSinceEpoch) {
      await _clear();
    } else if (saved == 'pending') {
      state = AuthState.needsCode; // password done, code not yet
    } else {
      try {
        me = await get('/api/app/me');
        state = me?['mustEnroll'] == true ? AuthState.needsEnroll : AuthState.signedIn;
      } on ApiError catch (e) {
        if (e.status == 401) {
          await _clear();
        } else {
          state = AuthState.signedIn; // offline: keep the session, screens show their own errors
        }
      }
    }
    unawaited(_loadConfig());
    notifyListeners();
  }

  Future<void> _loadConfig() async {
    try {
      final c = await _send('GET', '/api/app/config', auth: false);
      _firebaseKey = c['firebaseApiKey'] as String?;
      minBuild = (c['minAppBuild'] as num?)?.toInt() ?? 0;
      pushConfig = c['push'] is Map ? Map<String, dynamic>.from(c['push'] as Map) : null;
      notifyListeners();
    } catch (_) {}
  }

  /// Step 1: email and password with Firebase (the same accounts as the website), then a website session.
  Future<void> signIn(String email, String password) async {
    final s = await _send('POST', '/api/session',
        body: {'idToken': await _password(email, password), 'kind': 'staff', 'client': 'app'}, auth: false);
    final mfa = s['mfa'] as String? ?? 'ok';
    await _save(s, mfa == 'pending' ? 'pending' : 'ok');
    if (mfa == 'pending') {
      state = AuthState.needsCode;
    } else {
      me = await get('/api/app/me');
      state = mfa == 'enroll' || me?['mustEnroll'] == true ? AuthState.needsEnroll : AuthState.signedIn;
    }
    notifyListeners();
  }

  /// The password typed again before money is sent. The sign-in on this phone stays as it is; what it returns counts for
  /// three minutes.
  Future<String> provePassword(String email, String password) async {
    try {
      return await _password(email, password);
    } on ApiError catch (e) {
      throw ApiError(e.message == 'Email or password is incorrect.' ? 'That password is not right.' : e.message, e.status, 'bad_password');
    } catch (_) {
      throw ApiError('No connection. Nothing was sent.', 0, 'bad_password');
    }
  }

  /// Checks a password with Firebase and returns its short-lived proof.
  Future<String> _password(String email, String password) async {
    if (_firebaseKey == null) await _loadConfig();
    final key = _firebaseKey;
    if (key == null) throw ApiError('Could not reach the website. Check your connection.');
    final r = await _http
        .post(
          Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$key'),
          headers: {'content-type': 'application/json', 'referer': '$siteUrl/'},
          body: jsonEncode({'email': email.trim().toLowerCase(), 'password': password, 'returnSecureToken': true}),
        )
        .timeout(_timeout);
    final body = _decode(utf8.decode(r.bodyBytes, allowMalformed: true));
    if (r.statusCode != 200) {
      final code = (body['error']?['message'] ?? '').toString();
      if (code.startsWith('TOO_MANY_ATTEMPTS')) throw ApiError('Too many attempts. Wait a few minutes and try again.');
      if (code.startsWith('USER_DISABLED')) throw ApiError('This account is disabled.');
      throw ApiError('Email or password is incorrect.');
    }
    return '${body['idToken']}';
  }

  /// Step 2: the code from the authenticator app, or a recovery code.
  Future<Map<String, dynamic>> verifyCode(String code, {bool recovery = false}) async {
    final r = await post('/api/session/mfa', recovery ? {'recovery': code.trim()} : {'code': code.replaceAll(' ', '')},
        idempotent: false);
    await _save(r, 'ok');
    me = await get('/api/app/me');
    state = AuthState.signedIn;
    notifyListeners();
    return r;
  }

  /// The website emails a link to its own page. Firebase sends its own email only when the website cannot.
  Future<void> sendPasswordReset(String email) async {
    try {
      await _send('POST', '/api/account/email-link', body: {'kind': 'reset', 'email': email.trim().toLowerCase(), 'staff': true}, auth: false);
      return;
    } on ApiError catch (e) {
      if (e.status != 404 && e.status < 500) rethrow;
    }
    if (_firebaseKey == null) await _loadConfig();
    final key = _firebaseKey;
    if (key == null) throw ApiError('Could not reach the website. Check your connection.');
    await _http
        .post(Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$key'),
            headers: {'content-type': 'application/json', 'referer': '$siteUrl/'},
            body: jsonEncode({'requestType': 'PASSWORD_RESET', 'email': email.trim().toLowerCase()}))
        .timeout(_timeout);
  }

  Future<void> signOut() async {
    try {
      await beforeSignOut?.call().timeout(const Duration(seconds: 5));
    } catch (_) {/* signing out never waits on the network */}
    await _clear();
    notifyListeners();
  }

  Future<void> refreshMe() async {
    me = await get('/api/app/me');
    notifyListeners();
  }

  Future<dynamic> get(String path, [Map<String, String>? query]) => _send('GET', path, query: query);

  /// Raw bytes in the body (the profile picture upload takes the image itself, as on the website).
  Future<dynamic> postBytes(String path, List<int> bytes, String contentType) =>
      _send('POST', path, bytes: bytes, contentType: contentType);

  Future<dynamic> delete(String path) => _send('DELETE', path);

  /// A file the website sends as a download (CSV books, PDFs): its bytes and the file name it suggests.
  Future<({Uint8List bytes, String name, String type})> download(String path, [Map<String, String>? query]) async {
    final headers = <String, String>{if (_token != null) 'authorization': 'Bearer $_token'};
    http.Response r;
    try {
      r = await http.Response.fromStream(
          await _http.send(http.Request('GET', site(path, query))..headers.addAll(headers)).timeout(_timeout));
    } on TimeoutException {
      throw ApiError('The website took too long to answer. Try again.');
    } catch (_) {
      throw ApiError('No connection. Check your internet and try again.');
    }
    if (r.statusCode >= 400) {
      final data = _decode(utf8.decode(r.bodyBytes, allowMalformed: true));
      throw ApiError((data is Map ? data['error'] : null)?.toString() ?? 'Something went wrong (${r.statusCode}).', r.statusCode);
    }
    final cd = r.headers['content-disposition'] ?? '';
    final name = RegExp(r'filename="?([^";]+)"?').firstMatch(cd)?.group(1) ?? path.split('/').last;
    return (bytes: r.bodyBytes, name: name, type: (r.headers['content-type'] ?? 'application/octet-stream').split(';').first);
  }

  /// Two-factor was just turned on from the app: the website hands back an upgraded session token.
  Future<void> adoptSession(Map r) async {
    if (r['token'] is! String) return;
    await _save(r, 'ok');
    me = await get('/api/app/me');
    state = AuthState.signedIn;
    notifyListeners();
  }


  /// Sends a picked file straight to Cloud Storage through a one-off upload URL from the website
  /// (POST /api/app/upload), in the same staff folder the website uses. Returns the stored path.
  Future<String> uploadFile({required String name, required int size, required Stream<List<int>> bytes, String? contentType,
      void Function(int pct)? onProgress}) async =>
      '${(await _upload({'name': name, 'size': size, 'contentType': contentType ?? 'application/octet-stream'}, size, bytes, onProgress))['path']}';

  /// A public website picture for the content editor (purpose "content", under public/{type}). Returns its address.
  Future<String> uploadContentImage(String type,
          {required String name, required int size, required Stream<List<int>> bytes, required String contentType, void Function(int pct)? onProgress}) async =>
      '${(await _upload({'purpose': 'content', 'type': type, 'name': name, 'size': size, 'contentType': contentType}, size, bytes, onProgress))['publicUrl']}';

  Future<Map<String, dynamic>> _upload(Map<String, dynamic> body, int size, Stream<List<int>> bytes, void Function(int pct)? onProgress) async {
    final s = await post('/api/app/upload', body, idempotent: false);
    final req = http.StreamedRequest('PUT', Uri.parse('${s['url']}'))
      ..headers['content-type'] = '${s['contentType']}'
      ..contentLength = size;
    var sent = 0;
    bytes.listen((chunk) {
      sent += chunk.length;
      onProgress?.call((sent * 100 / size).round());
      req.sink.add(chunk);
    }, onDone: req.sink.close, onError: req.sink.addError, cancelOnError: true);
    final r = await _http.send(req).timeout(const Duration(minutes: 10));
    if (r.statusCode >= 300) throw ApiError('The upload did not finish (${r.statusCode}). Try again.');
    return s;
  }

  /// Sends a file for an email straight to storage. Returns the receipt the email then carries.
  Future<({String key, String receipt})> uploadToMail(String name, List<int> bytes, {String type = '', void Function(double done)? onProgress}) async {
    final s = await post('/api/admin/mail/upload', {'name': name, 'size': bytes.length, 'contentType': type}, idempotent: false);
    await _put('${s['url']}', '${s['contentType']}', bytes, onProgress);
    return (key: '${s['key']}', receipt: '${s['receipt']}');
  }

  /// Sends a picture or file for a job's chat straight to storage (POST /api/chat/upload gives the one-off address).
  /// Returns the receipt the message then carries.
  Future<String> uploadToChat(String requestId, String name, String type, List<int> bytes, {List<int>? small, void Function(double done)? onProgress}) async {
    final s = await post('/api/chat/upload',
        {'id': requestId, 'name': name, 'size': bytes.length, 'contentType': type, 'small': small?.length ?? 0}, idempotent: false);
    await _put('${s['url']}', '${s['contentType']}', bytes, onProgress);
    if (small != null && s['smallUrl'] is String) await _put('${s['smallUrl']}', 'image/jpeg', small, null);
    return '${s['receipt']}';
  }

  Future<void> _put(String url, String type, List<int> bytes, void Function(double done)? onProgress) async {
    const step = 64 * 1024;
    Stream<List<int>> parts() async* {
      for (var i = 0; i < bytes.length; i += step) {
        yield bytes.sublist(i, min(bytes.length, i + step));
        onProgress?.call(min(bytes.length, i + step) / bytes.length);
      }
    }

    final req = http.StreamedRequest('PUT', Uri.parse(url))
      ..headers['content-type'] = type
      ..contentLength = bytes.length;
    try {
      unawaited(req.sink.addStream(parts()).then((_) => req.sink.close(), onError: (_) => req.sink.close()));
      final r = await _http.send(req).timeout(const Duration(minutes: 10));
      if (r.statusCode >= 300) throw ApiError('The upload did not finish (${r.statusCode}). Try again.');
    } on ApiError {
      rethrow;
    } catch (_) {
      throw ApiError('The upload did not finish. Check your connection.');
    }
  }

  /// Writes carry an Idempotency-Key, so a double tap or a retry on a bad network never records anything twice.
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body, {bool idempotent = true}) async =>
      Map<String, dynamic>.from(await _send('POST', path, body: body, idempotent: idempotent) as Map);

  Future<dynamic> _send(String method, String path,
      {Map<String, String>? query,
      Map<String, dynamic>? body,
      List<int>? bytes,
      String? contentType,
      bool auth = true,
      bool idempotent = false}) async {
    final headers = <String, String>{'accept': 'application/json'};
    if (auth && _token != null) headers['authorization'] = 'Bearer $_token';
    if (body != null) headers['content-type'] = 'application/json';
    if (bytes != null) headers['content-type'] = contentType ?? 'application/octet-stream';
    if (idempotent) headers['idempotency-key'] = _key();
    http.Response r;
    try {
      final req = http.Request(method, site(path, query))..headers.addAll(headers);
      if (body != null) req.body = jsonEncode(body);
      if (bytes != null) req.bodyBytes = bytes;
      r = await http.Response.fromStream(await _http.send(req).timeout(_timeout));
    } on TimeoutException {
      throw ApiError('The website took too long to answer. Try again.');
    } catch (_) {
      throw ApiError('No connection. Check your internet and try again.');
    }
    final data = _decode(utf8.decode(r.bodyBytes, allowMalformed: true));
    if (r.statusCode == 401 && auth && path != '/api/session/mfa') {
      await _clear();
      notifyListeners();
      throw ApiError('Your sign-in has ended. Please sign in again.', 401);
    }
    if (r.statusCode >= 400) {
      throw ApiError((data is Map ? data['error'] : null)?.toString() ?? 'Something went wrong (${r.statusCode}).',
          r.statusCode, (data is Map ? data['code'] : null)?.toString());
    }
    return data;
  }

  dynamic _decode(String s) {
    try {
      return jsonDecode(s);
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _save(Map r, String st) async {
    _token = r['token'] as String?;
    final secs = (r['expiresIn'] as num?)?.toInt() ?? 0;
    await _store.write(key: _kToken, value: _token);
    await _store.write(
        key: _kExpires, value: '${DateTime.now().millisecondsSinceEpoch + secs * 1000 - 60000}');
    await _store.write(key: _kState, value: st);
  }

  Future<void> _clear() async {
    _token = null;
    me = null;
    state = AuthState.signedOut;
    for (final k in [_kToken, _kExpires, _kState]) {
      await _store.delete(key: k);
    }
  }

  static final _rnd = Random.secure();
  /// A new random id for one message or one write.
  static String newKey() => _key();
  static String _key() => List.generate(16, (_) => _rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

  bool can(String cap) => me?['can']?[cap] == true;
}
