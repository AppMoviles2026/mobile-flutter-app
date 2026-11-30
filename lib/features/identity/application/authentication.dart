import 'dart:convert';
import 'dart:async';

import '../../../core/application/private_store.dart';
import '../../../core/domain/failure.dart';
import '../domain/identity.dart';

class Authentication {
  Authentication(this.identity, this.store);
  final IdentityRepository identity;
  final PrivateStore store;
  static const _key = 'collabpro.session';
  String? verifyingToken;
  Future<void> _storageWork = Future.value();

  Future<T> _stored<T>(Future<T> Function() work) {
    final next = _storageWork.then((_) => work());
    _storageWork = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return next;
  }

  void _verify(bool Function()? isCurrent) {
    if (isCurrent != null && !isCurrent()) {
      throw const Failure('La sesión cambió.', code: 'SESSION_CHANGED');
    }
  }

  Future<Session?> restore({bool Function()? isCurrent}) async {
    final saved = await _stored(() => store.read(_key));
    _verify(isCurrent);
    if (saved == null) return null;
    final String token;
    final DateTime expires;
    try {
      final data = jsonDecode(saved) as Map<String, dynamic>;
      token = data['token'] as String;
      expires = DateTime.parse(data['expiresAt'] as String);
    } on Object {
      await signOut(isCurrent: isCurrent);
      return null;
    }
    if (!expires.isAfter(DateTime.now())) {
      await signOut(isCurrent: isCurrent);
      return null;
    }
    try {
      verifyingToken = token;
      final account = await identity.account(token);
      _verify(isCurrent);
      return Session(account, token, expires);
    } on Failure catch (error) {
      if (error.status != 401 && error.status != 403) rethrow;
      await signOut(isCurrent: isCurrent);
      return null;
    } finally {
      if (verifyingToken == token) verifyingToken = null;
    }
  }

  Future<Session> signIn(
    String email,
    String password, {
    bool Function()? isCurrent,
  }) async {
    _validateEmail(email);
    if (password.trim().isEmpty || password.length > 128) {
      throw const Failure('Ingresa tu contraseña.');
    }
    final session = await identity.signIn(email.trim(), password);
    await _stored(() async {
      _verify(isCurrent);
      await store.write(
        _key,
        jsonEncode({
          'token': session.token,
          'expiresAt': session.expiresAt.toIso8601String(),
        }),
      );
    });
    _verify(isCurrent);
    return session;
  }

  Future<void> register(
    AccountType type,
    String name,
    String email,
    String password,
  ) {
    _validateEmail(email);
    _validatePassword(password);
    if (name.trim().isEmpty || name.trim().length > 150) {
      throw const Failure('Ingresa el nombre de la cuenta.');
    }
    return identity.register(type, name.trim(), email.trim(), password);
  }

  Future<String> recover(String email) {
    _validateEmail(email);
    return identity.recover(email.trim());
  }

  Future<void> reset(String token, String password, String confirmation) {
    _validatePassword(password);
    if (password != confirmation) {
      throw const Failure('Las contraseñas deben coincidir.');
    }
    return identity.reset(token, password);
  }

  Future<void> signOut({bool Function()? isCurrent}) => _stored(() {
    _verify(isCurrent);
    return store.delete(_key);
  });

  void _validateEmail(String email) {
    final value = email.trim();
    if (value.length > 254 || !RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(value)) {
      throw const Failure('Ingresa un correo electrónico válido.');
    }
  }

  void _validatePassword(String password) {
    if (password.trim().isEmpty ||
        password.length < 8 ||
        password.length > 128) {
      throw const Failure('Usa entre 8 y 128 caracteres para la contraseña.');
    }
  }
}

String? passwordResetToken(Uri link) {
  if (!isCollabProLink(link, 'password-reset')) return null;
  final values = link.queryParametersAll['token'];
  if (link.queryParametersAll.length != 1 ||
      values == null ||
      values.length != 1) {
    return null;
  }
  final token = values.single;
  return token.isNotEmpty &&
          token.length <= 128 &&
          !RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(token)
      ? token
      : null;
}

bool isCollabProLink(Uri link, String host) =>
    link.scheme == 'collabpro' &&
    link.host == host &&
    !link.hasPort &&
    link.userInfo.isEmpty &&
    !link.hasFragment &&
    (link.path.isEmpty || link.path == '/');
