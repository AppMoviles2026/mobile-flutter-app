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

  Future<void> restore() async {
    restoring = true;
    verificationError = null;
    if (!_disposed) notifyListeners();
    try {
      _setSession(await authentication.restore());
    } on Object catch (error) {
      verificationError = error;
    } finally {
      restoring = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> signIn(String email, String password) async {
    final value = await authentication.signIn(email, password);
    notice = null;
    _setSession(value);
    if (!_disposed) notifyListeners();
  }

  Future<void> signOut({String? message}) async {
    await authentication.signOut();
    notice = message;
    verificationError = null;
    _setSession(null);
    if (!_disposed) notifyListeners();
  }

  Future<void> refreshAccount() async {
    final current = session;
    if (current == null) return;
    final account = await authentication.identity.account(current.token);
    if (identical(session, current)) {
      _setSession(Session(account, current.token, current.expiresAt));
      if (!_disposed) notifyListeners();
    }
  }

  void _setSession(Session? value) {
    _expiration?.cancel();
    if (_disposed) return;
    session = value;
    if (value != null) {
      _expiration = Timer(value.expiresAt.difference(DateTime.now()), () {
        notice = 'Tu sesión venció. Vuelve a iniciar sesión.';
        _setSession(null);
        if (!_disposed) notifyListeners();
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _expiration?.cancel();
    super.dispose();
  }
}
