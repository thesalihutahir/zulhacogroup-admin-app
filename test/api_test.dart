import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zulhaco_admin/core/api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  http.Response j(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  test('password sign-in with two-factor: token kept, code step, then signed in', () async {
    final seen = <String, http.Request>{};
    final api = Api(client: MockClient((r) async {
      seen[r.url.path] = r;
      switch (r.url.path) {
        case '/api/app/config':
          return j({'firebaseApiKey': 'k', 'minAppBuild': 0});
        case '/v1/accounts:signInWithPassword':
          return j({'idToken': 'firebase-id-token'});
        case '/api/session':
          return j({'ok': true, 'mfa': 'pending', 'token': 'pending-token-xxxxxxxxxxxx', 'expiresIn': 1209600});
        case '/api/session/mfa':
          return j({'ok': true, 'token': 'full-token-xxxxxxxxxxxxxxxx', 'expiresIn': 1209600});
        case '/api/app/me':
          return j({'uid': 'u1', 'name': 'Ada', 'can': {'requests:view': true}});
      }
      return j({'error': 'nope'}, 404);
    }));
    await api.start();
    expect(api.state, AuthState.signedOut);

    await api.signIn(' Ada@Example.com ', 'pw');
    expect(api.state, AuthState.needsCode);
    expect(jsonDecode(seen['/v1/accounts:signInWithPassword']!.body)['email'], 'ada@example.com');
    final s = jsonDecode(seen['/api/session']!.body);
    expect(s['client'], 'app');
    expect(s['kind'], 'staff');

    await api.verifyCode('123 456');
    expect(seen['/api/session/mfa']!.headers['authorization'], 'Bearer pending-token-xxxxxxxxxxxx');
    expect(jsonDecode(seen['/api/session/mfa']!.body)['code'], '123456');
    expect(api.state, AuthState.signedIn);
    expect(api.token, 'full-token-xxxxxxxxxxxxxxxx');
    expect(api.can('requests:view'), isTrue);
    expect(api.can('orders:view'), isFalse);
  });

  test('a password reset is emailed by the website; Firebase only stands in when the website cannot', () async {
    var status = 200;
    final asked = <String>[];
    Map? sent;
    final api = Api(client: MockClient((r) async {
      asked.add(r.url.path);
      if (r.url.path == '/api/app/config') return j({'firebaseApiKey': 'k'});
      if (r.url.path == '/api/account/email-link') {
        sent = jsonDecode(r.body) as Map;
        return j(status == 200 ? {'ok': true} : {'error': 'Not now'}, status);
      }
      return j({});
    }));
    await api.sendPasswordReset(' Ada@Example.com ');
    expect(sent, {'kind': 'reset', 'email': 'ada@example.com', 'staff': true});
    expect(asked, isNot(contains('/v1/accounts:sendOobCode')));
    status = 429;
    await expectLater(api.sendPasswordReset('a@x.com'), throwsA(isA<ApiError>()));
    expect(asked, isNot(contains('/v1/accounts:sendOobCode')));
    status = 503;
    await api.sendPasswordReset('a@x.com');
    expect(asked.last, '/v1/accounts:sendOobCode');
  });

  test('a 401 from the website ends the app session', () async {
    FlutterSecureStorage.setMockInitialValues({
      'session': 'old-token-xxxxxxxxxxxxxxxxxx',
      'expires': '${DateTime.now().millisecondsSinceEpoch + 100000}',
      'state': 'ok',
    });
    final api = Api(client: MockClient((r) async => r.url.path == '/api/app/config' ? j({}) : j({'error': 'Not signed in'}, 401)));
    await api.start();
    expect(api.state, AuthState.signedOut);
    expect(api.token, isNull);
  });

  test('writes carry an idempotency key; the website error message is shown', () async {
    http.Request? last;
    final api = Api(client: MockClient((r) async {
      last = r;
      return j({'error': 'You do not have permission for this action'}, 403);
    }));
    await expectLater(
      api.post('/api/admin/requests/x', {'action': 'status'}),
      throwsA(isA<ApiError>().having((e) => e.message, 'message', 'You do not have permission for this action')),
    );
    expect(last!.headers['idempotency-key'], hasLength(32));
  });

  test('wrong password gives a plain message', () async {
    final api = Api(client: MockClient((r) async => r.url.path == '/api/app/config'
        ? j({'firebaseApiKey': 'k'})
        : j({'error': {'message': 'INVALID_LOGIN_CREDENTIALS'}}, 400)));
    await expectLater(api.signIn('a@b.c', 'x'),
        throwsA(isA<ApiError>().having((e) => e.message, 'message', 'Email or password is incorrect.')));
  });
}
