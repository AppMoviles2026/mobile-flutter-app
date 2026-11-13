import 'dart:convert';

import '../../../core/application/private_store.dart';
import '../../../core/domain/failure.dart';
import '../domain/identity.dart';

class Authentication {
  Authentication(this.identity, this.store);
  final IdentityRepository identity;
  final PrivateStore store;
  static const _key = 'collabpro.session';

  Future<Session?> restore() async {
    final saved = await store.read(_key);
    if (saved == null) return null;
    final String token;
    final DateTime expires;
    try {
      final data = jsonDecode(saved) as Map<String, dynamic>;
      token = data['token'] as String;
      expires = DateTime.parse(data['expiresAt'] as String);
    } on Object {
      await signOut();
      return null;
    }
    if (!expires.isAfter(DateTime.now())) {
      await signOut();
      return null;
    }
    try {
      return Session(await identity.account(token), token, expires);
    } on Failure catch (error) {
      if (error.status != 401 && error.status != 403) rethrow;
      await signOut();
      return null;
    }
  }

  Future<Session> signIn(String email, String password) async {
    _validateEmail(email);
    if (password.trim().isEmpty || password.length > 128) {
      throw const Failure('Ingresa tu contraseña.');
    }
    final session = await identity.signIn(email.trim(), password);
    await store.write(
      _key,
      jsonEncode({
        'token': session.token,
        'expiresAt': session.expiresAt.toIso8601String(),
      }),
    );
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

  Future<void> signOut() => store.delete(_key);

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
