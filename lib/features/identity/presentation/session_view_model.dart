import 'dart:async';

import 'package:flutter/foundation.dart';

import '../application/authentication.dart';
import '../domain/identity.dart';

class SessionViewModel extends ChangeNotifier {
  SessionViewModel(this.authentication);
  final Authentication authentication;
  Session? session;
  Object? verificationError;
  bool restoring = true;
  String? notice;
  Timer? _expiration;
  bool _disposed = false;
  int _generation = 0;
  int get generation => _generation;

  bool _current(int owner) => !_disposed && owner == _generation;
  bool acceptsToken(String token) =>
      !_disposed &&
      (session?.token == token ||
          (restoring && authentication.verifyingToken == token));

  Future<void> restore() async {
    final owner = ++_generation;
    restoring = true;
    verificationError = null;
    if (!_disposed) notifyListeners();
    try {
      final value = await authentication.restore(
        isCurrent: () => _current(owner),
      );
      if (_current(owner)) _setSession(value);
    } on Object catch (error) {
      if (_current(owner)) verificationError = error;
    } finally {
      if (_current(owner)) {
        restoring = false;
        notifyListeners();
      }
    }
  }

  Future<void> signIn(String email, String password) async {
    final owner = ++_generation;
    final value = await authentication.signIn(
      email,
      password,
      isCurrent: () => _current(owner),
    );
    if (!_current(owner)) return;
    notice = null;
    verificationError = null;
    restoring = false;
    _setSession(value);
    notifyListeners();
  }

  Future<void> signOut({String? message}) async {
    final owner = ++_generation;
    notice = message;
    verificationError = null;
    restoring = false;
    _setSession(null);
    if (!_disposed) notifyListeners();
    await authentication.signOut(isCurrent: () => _current(owner));
  }

  Future<void> invalidateIfCurrent(String token) async {
    if (_disposed || session?.token != token) return;
    await signOut(
      message: 'Tu sesión ya no es válida. Vuelve a iniciar sesión.',
    );
  }

  Future<void> refreshAccount() async {
    final current = session;
    final owner = _generation;
    if (current == null) return;
    final account = await authentication.identity.account(current.token);
    if (_current(owner) && identical(session, current)) {
      _setSession(Session(account, current.token, current.expiresAt));
      notifyListeners();
    }
  }

  void _setSession(Session? value) {
    _expiration?.cancel();
    if (_disposed) return;
    session = value;
    if (value != null) {
      final owner = _generation;
      _expiration = Timer(value.expiresAt.difference(DateTime.now()), () {
        if (!_current(owner)) return;
        unawaited(
          signOut(message: 'Tu sesión venció. Vuelve a iniciar sesión.')
              .catchError((Object error) {
                if (!_disposed) {
                  notice = 'La sesión venció, pero no se pudo eliminar la credencial local. Cierra sesión de nuevo.';
                  notifyListeners();
                }
              }),
        );
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _expiration?.cancel();
    super.dispose();
  }
}
