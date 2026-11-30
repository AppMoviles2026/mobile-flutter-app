import 'dart:async';
import 'dart:convert';

import 'package:collabpro/core/application/private_store.dart';
import 'package:collabpro/core/domain/failure.dart';
import 'package:collabpro/core/infrastructure/api.dart';
import 'package:collabpro/core/infrastructure/session_client.dart';
import 'package:collabpro/features/identity/application/authentication.dart';
import 'package:collabpro/features/identity/domain/identity.dart';
import 'package:collabpro/features/identity/infrastructure/remote_identity.dart';
import 'package:collabpro/features/identity/presentation/profile_screens.dart';
import 'package:collabpro/features/identity/presentation/session_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class MemoryStore implements PrivateStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

Session exampleSession(String token) => Session(
  Account(token, 'profile-$token', token, AccountType.creator, 'ACTIVE'),
  token,
  DateTime.utc(2099),
);

class IdentityStub implements IdentityRepository {
  Future<Session> Function()? login;
  Future<Account> Function(String)? readAccount;
  Future<SocialAuthorizationResult> Function(String)? readAuthorization;
  int checks = 0;
  @override
  Future<Session> signIn(String email, String password) async =>
      login == null ? exampleSession(email) : login!();
  @override
  Future<Account> account(String token) async =>
      readAccount == null ? exampleSession(token).account : readAccount!(token);
  @override
  Future<SocialAuthorization> authorize(
    String token,
    SocialPlatform platform,
  ) async =>
      SocialAuthorization('attempt', Uri.https(platform.host, '/authorize'));
  @override
  Future<SocialAuthorizationResult> authorizationStatus(
    String token,
    String id,
  ) {
    checks++;
    return readAuthorization!(id);
  }

  @override
  Future<List<SocialAccount>> socialAccounts(String token) async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late MemoryStore store;
  late IdentityStub identity;
  late SessionViewModel model;
  setUp(() {
    store = MemoryStore();
    identity = IdentityStub();
    model = SessionViewModel(Authentication(identity, store));
  });
  tearDown(() => model.dispose());

  Future<void> login(String name) =>
      model.signIn('$name@example.com', 'password');
  Api protectedApi(http.Client inner) => Api(
    Uri.parse('https://example.com/api/v1/'),
    SessionClient(
      inner,
      generation: () => model.generation,
      acceptsToken: model.acceptsToken,
      invalidate: model.invalidateIfCurrent,
    ),
  );

  test('authenticated 401 clears memory and stored credentials and retains error code', () async {
    await login('first');
    final api = protectedApi(
      MockClient(
        (_) async => http.Response(
          '{"code":"SESSION_REVOKED","message":"Session rejected","fieldErrors":{}}',
          401,
        ),
      ),
    );
    await expectLater(
      api.request('accounts/me', token: model.session!.token),
      throwsA(isA<Failure>().having((e) => e.code, 'code', 'SESSION_REVOKED')),
    );
    expect(model.session, isNull);
    expect(store.values, isEmpty);
    expect(model.notice, contains('Vuelve a iniciar'));
  });

  test(
    'public login 401 does not invalidate an authenticated session',
    () async {
      await login('first');
      final token = model.session!.token;
      final api = protectedApi(
        MockClient((_) async => http.Response('{}', 401)),
      );
      await expectLater(
        api.request('auth/sessions', method: 'POST'),
        throwsA(isA<Failure>()),
      );
      expect(model.session!.token, token);
    },
  );

  test('forbidden resource does not sign the user out', () async {
    await login('first');
    final api = protectedApi(MockClient((_) async => http.Response('{}', 403)));
    await expectLater(
      api.request('campaigns', token: model.session!.token),
      throwsA(isA<Failure>()),
    );
    expect(model.session, isNotNull);
  });

  for (final status in [200, 401]) {
    test('late $status cannot affect the new session', () async {
      await login('first');
      final oldToken = model.session!.token;
      final response = Completer<http.Response>();
      final started = Completer<void>();
      final api = protectedApi(
        MockClient((_) {
          started.complete();
          return response.future;
        }),
      );
      final request = api.request('accounts/me', token: oldToken);
      final expectation = expectLater(
        request,
        throwsA(
          isA<Failure>().having((e) => e.code, 'code', 'SESSION_CHANGED'),
        ),
      );
      await started.future;
      await model.signOut();
      await login('second');
      response.complete(http.Response('{}', status));
      await expectation;
      expect(model.session!.token, 'second@example.com');
      expect(store.values.values.single, contains('second@example.com'));
    });
  }

  test(
    'old repository is blocked before sending an authenticated request',
    () async {
      await login('first');
      final token = model.session!.token;
      await model.signOut();
      var sent = false;
      final api = protectedApi(
        MockClient((_) async {
          sent = true;
          return http.Response('{}', 200);
        }),
      );
      await expectLater(
        api.request('campaigns', token: token),
        throwsA(isA<Failure>()),
      );
      expect(sent, isFalse);
    },
  );

  test('multipart authorization failure shares the session boundary', () async {
    await login('first');
    final api = protectedApi(MockClient((_) async => http.Response('{}', 401)));
    final upload = http.MultipartRequest(
      'POST',
      Uri.parse('https://example.com/api/v1/assets'),
    )..headers['Authorization'] = 'Bearer ${model.session!.token}';
    final response = await api.client.send(upload);
    expect(response.statusCode, 401);
    expect(model.session, isNull);
    expect(store.values, isEmpty);
  });

  test('late login after logout cannot persist or reopen a session', () async {
    final result = Completer<Session>();
    identity.login = () => result.future;
    final pending = login('first');
    final expectation = expectLater(pending, throwsA(isA<Failure>()));
    await model.signOut();
    result.complete(exampleSession('stale'));
    await expectation;
    expect(model.session, isNull);
    expect(store.values, isEmpty);
  });

  test('late restore cannot overwrite a newer login', () async {
    store.values['collabpro.session'] = jsonEncode({
      'token': 'old',
      'expiresAt': '2099-01-01T00:00:00Z',
    });
    final started = Completer<void>();
    final result = Completer<Account>();
    identity.readAccount = (_) {
      started.complete();
      return result.future;
    };
    final restore = model.restore();
    await started.future;
    await login('second');
    result.complete(exampleSession('old').account);
    await restore;
    expect(model.session!.token, 'second@example.com');
    expect(store.values.values.single, contains('second@example.com'));
  });

  test('social result retains provider error and rejects a different authorization', () async {
    final api = Api(
      Uri.parse('https://example.com/api/v1/'),
      MockClient(
        (_) async => http.Response(
          '{"authorizationId":"attempt","platform":"TIKTOK","status":"FAILED","errorCode":"ACCESS_DENIED"}',
          200,
        ),
      ),
    );
    final repository = RemoteIdentity(api);
    final result = await repository.authorizationStatus('token', 'attempt');
    expect(result.errorCode, 'ACCESS_DENIED');
    await expectLater(
      repository.authorizationStatus('token', 'different'),
      throwsA(isA<Failure>()),
    );
  });

  SocialViewModel social({bool Function()? active}) => SocialViewModel(
    identity,
    'token',
    isActive: active,
    openBrowser: (_) async {},
    wait: (_) async {},
  );

  test('resume without deep link finishes a pending social attempt with bounded retries', () async {
    final vm = social();
    addTearDown(vm.dispose);
    identity.readAuthorization = (id) async => SocialAuthorizationResult(
      id,
      'TIKTOK',
      identity.checks < 3 ? 'PENDING' : 'SUCCEEDED',
      null,
    );
    await vm.authorize(SocialPlatform.tiktok);
    await vm.resumePending();
    expect(identity.checks, 3);
    expect(vm.pending, isEmpty);
    expect(vm.status, contains('correctamente'));
  });

  test(
    'pending social result stops after three checks and remains recoverable',
    () async {
      final vm = social();
      addTearDown(vm.dispose);
      identity.readAuthorization = (id) async =>
          SocialAuthorizationResult(id, 'TIKTOK', 'PENDING', null);
      await vm.authorize(SocialPlatform.tiktok);
      await vm.resumePending();
      expect(identity.checks, 3);
      expect(vm.pending, isNotEmpty);
    },
  );

  test('simultaneous deep link and resume share the same check', () async {
    final vm = social();
    addTearDown(vm.dispose);
    final result = Completer<SocialAuthorizationResult>();
    identity.readAuthorization = (_) => result.future;
    await vm.authorize(SocialPlatform.tiktok);
    final first = vm.check('attempt');
    final second = vm.resumePending();
    result.complete(
      const SocialAuthorizationResult('attempt', 'TIKTOK', 'SUCCEEDED', null),
    );
    await Future.wait([first, second]);
    expect(identity.checks, 1);
  });

  test(
    'provider rejection is shown and clears the completed attempt',
    () async {
      final vm = social();
      addTearDown(vm.dispose);
      identity.readAuthorization = (id) async =>
          SocialAuthorizationResult(id, 'TIKTOK', 'FAILED', 'ACCESS_DENIED');
      await vm.authorize(SocialPlatform.tiktok);
      await vm.resumePending();
      expect(vm.errorCode, 'ACCESS_DENIED');
      expect(vm.errorMessage, contains('permiso'));
      expect(vm.pending, isEmpty);
    },
  );

  test('late social response cannot update a disposed model', () async {
    final vm = social();
    final result = Completer<SocialAuthorizationResult>();
    identity.readAuthorization = (_) => result.future;
    await vm.authorize(SocialPlatform.tiktok);
    final check = vm.check('attempt');
    vm.dispose();
    result.complete(
      const SocialAuthorizationResult('attempt', 'TIKTOK', 'SUCCEEDED', null),
    );
    await check;
    expect(vm.status, isNull);
  });

  test('a session change prevents social actions and results', () async {
    var active = true;
    final vm = social(active: () => active);
    addTearDown(vm.dispose);
    final result = Completer<SocialAuthorizationResult>();
    identity.readAuthorization = (_) => result.future;
    await vm.authorize(SocialPlatform.tiktok);
    final check = vm.check('attempt');
    active = false;
    result.complete(
      const SocialAuthorizationResult('attempt', 'TIKTOK', 'SUCCEEDED', null),
    );
    await check;
    await vm.resumePending();
    expect(vm.status, isNull);
    expect(identity.checks, 1);
  });
}
