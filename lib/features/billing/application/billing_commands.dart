import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/application/private_store.dart';
import '../../../core/domain/failure.dart';
import '../domain/sandbox_billing.dart';
import 'paypal_links.dart';

enum BillingAction { link, subscribe, fund, confirm }

class PendingBillingCommand {
  PendingBillingCommand(
    this.action,
    this.target, {
    String? requestId,
    this.method,
    this.plan,
    this.version,
    this.resource,
  }) : requestId = requestId ?? const Uuid().v4();
  final BillingAction action;
  final String target, requestId;
  final String? method, plan, resource;
  final int? version;

  PendingBillingCommand withResource(String id) => PendingBillingCommand(
    action,
    target,
    requestId: requestId,
    method: method,
    plan: plan,
    version: version,
    resource: id,
  );
  Map<String, Object?> toJson() => {
    'action': action.name,
    'target': target,
    'requestId': requestId,
    'method': method,
    'plan': plan,
    'version': version,
    'resource': resource,
  };
  factory PendingBillingCommand.fromJson(Map<String, dynamic> row) {
    final command = PendingBillingCommand(
      BillingAction.values.byName(row['action'] as String),
      row['target'] as String,
      requestId: row['requestId'] as String,
      method: row['method'] as String?,
      plan: row['plan'] as String?,
      version: row['version'] as int?,
      resource: row['resource'] as String?,
    );
    command.validate();
    return command;
  }
  void validate() {
    if (target.isEmpty ||
        requestId.isEmpty ||
        (action == BillingAction.subscribe &&
            (method == null ||
                method!.isEmpty ||
                plan == null ||
                plan!.isEmpty)) ||
        ([BillingAction.fund, BillingAction.confirm].contains(action) &&
            (version == null || version! < 0))) {
      throw const Failure('La operación financiera pendiente no es válida.');
    }
  }
}

class BillingOutcome {
  const BillingOutcome({
    this.authorization,
    this.subscription,
    this.compensation,
  });
  final BillingAuthorization? authorization;
  final Subscription? subscription;
  final BillingCompensation? compensation;
}

/// One journal per authenticated session. The command is saved before HTTP;
/// retries use its original target, version, method and idempotency key.
class BillingCommands extends ChangeNotifier {
  BillingCommands(
    this.repository,
    this.store,
    this.owner,
    this.expiresAt, {
    required this.brand,
    required this.isActive,
  });
  final SandboxBillingRepository repository;
  final PrivateStore store;
  final String owner;
  final DateTime expiresAt;
  final bool brand;
  final bool Function() isActive;
  String get storageKey =>
      'collabpro.billing.pending.$owner.${expiresAt.microsecondsSinceEpoch}';
  PendingBillingCommand? pending;
  String? authorizationId;
  PayPalReturn? browser;
  BillingOutcome? lastOutcome;
  bool loaded = false, busy = false;
  Future<void>? _restoring;
  Completer<void>? _idle;
  Future<BillingOutcome?>? _checking;

  void _current() {
    if (!isActive() || !expiresAt.isAfter(DateTime.now())) {
      throw const Failure('La sesión cambió.', code: 'SESSION_CHANGED');
    }
  }

  Future<void> restore() {
    _current();
    if (loaded) return Future.value();
    return _restoring ??= _restore().whenComplete(() => _restoring = null);
  }

  Future<void> _restore() async {
    final saved = await store.read(storageKey);
    _current();
    try {
      if (saved != null) {
        final row = jsonDecode(saved) as Map<String, dynamic>;
        if (row['owner'] != owner ||
            row['expiry'] != expiresAt.toUtc().toIso8601String()) {
          throw const FormatException('Session mismatch');
        }
        final command = row['pending'];
        final ticket = row['browser'];
        pending = command == null
            ? null
            : PendingBillingCommand.fromJson(command as Map<String, dynamic>);
        if (!brand &&
            pending != null &&
            pending!.action != BillingAction.link) {
          throw const FormatException('Unexpected account type');
        }
        authorizationId = row['authorizationId'] as String?;
        browser = ticket == null
            ? null
            : PayPalReturn(ticket['host'] as String, ticket['id'] as String);
      }
      loaded = true;
      notifyListeners();
    } on Object {
      pending = null;
      authorizationId = null;
      browser = null;
      throw const Failure(
        'No se pudo leer la operación financiera guardada. Reintenta la carga.',
      );
    }
  }

  Future<void> _save(
    PendingBillingCommand? command,
    String? authorization,
    PayPalReturn? ticket,
  ) async {
    _current();
    await store.write(
      storageKey,
      jsonEncode({
        'owner': owner,
        'expiry': expiresAt.toUtc().toIso8601String(),
        'pending': command?.toJson(),
        'authorizationId': authorization,
        'browser': ticket == null
            ? null
            : {'host': ticket.host, 'id': ticket.id},
      }),
    );
    _current();
    pending = command;
    authorizationId = authorization;
    browser = ticket;
    notifyListeners();
  }

  Future<T> _guard<T>(Future<T> Function() work) async {
    _current();
    if (busy) {
      throw const Failure('Espera a que termine la consulta financiera.');
    }
    busy = true;
    final idle = Completer<void>();
    _idle = idle;
    notifyListeners();
    try {
      await restore();
      _current();
      return await work();
    } finally {
      busy = false;
      idle.complete();
      if (isActive()) notifyListeners();
    }
  }

  Future<BillingOutcome> start(PendingBillingCommand command) =>
      _guard(() async {
        command.validate();
        if ((!brand && command.action != BillingAction.link) ||
            ([
                  BillingAction.link,
                  BillingAction.subscribe,
                ].contains(command.action) &&
                command.target != owner)) {
          throw const Failure('Esta operación no corresponde a tu cuenta.');
        }
        if (pending != null) {
          throw const Failure(
            'Recupera la operación pendiente antes de iniciar otra.',
          );
        }
        // Keep the intent in memory even if local persistence fails. No HTTP is
        // issued until the journal has been written successfully.
        pending = command;
        await _save(command, authorizationId, browser);
        return _execute(command);
      });
  Future<BillingOutcome> retry() => _guard(() async {
    final command = pending;
    if (command == null) throw const Failure('No hay una operación pendiente.');
    await _save(command, authorizationId, browser);
    return _execute(command);
  });
  Future<BillingOutcome> _execute(PendingBillingCommand command) async {
    BillingOutcome result;
    try {
      result = switch (command.action) {
        BillingAction.link => BillingOutcome(
          authorization: await repository.beginLink(command.requestId),
        ),
        BillingAction.subscribe => BillingOutcome(
          subscription: await repository.beginSubscription(
            command.plan!,
            command.method!,
            command.requestId,
          ),
        ),
        BillingAction.fund => BillingOutcome(
          compensation: await repository.beginPayment(
            command.target,
            command.version!,
            command.method,
            command.requestId,
          ),
        ),
        BillingAction.confirm => BillingOutcome(
          compensation: await repository.confirmPayment(
            command.target,
            command.version!,
            command.requestId,
          ),
        ),
      };
      _current();
      if (result.compensation != null &&
          result.compensation!.collaboration != command.target) {
        throw const Failure(
          'La respuesta no corresponde a la colaboración.',
          uncertain: true,
        );
      }
      final subscription = result.subscription;
      final authorization = result.authorization;
      final compensation = result.compensation;
      if ((subscription != null &&
              (subscription.planId != command.plan ||
                  subscription.methodId != command.method ||
                  subscription.provider != 'PAYPAL' ||
                  subscription.environment != 'SANDBOX')) ||
          (authorization != null &&
              (authorization.purpose != (brand ? 'PAYMENT' : 'PAYOUT') ||
                  authorization.provider != 'PAYPAL' ||
                  authorization.environment != 'SANDBOX')) ||
          (compensation != null &&
              (compensation.provider != 'PAYPAL' ||
                  compensation.environment != 'SANDBOX'))) {
        throw const Failure(
          'No se pudo verificar la respuesta de PayPal Sandbox.',
          uncertain: true,
        );
      }
      if (result.subscription != null && result.subscription!.id == null) {
        throw const Failure(
          'No se pudo confirmar la suscripción.',
          uncertain: true,
        );
      }
    } on Object catch (error) {
      _current();
      final definite =
          error is Failure &&
          (error.code == 'PROVIDER_NOT_CONFIGURED' ||
              (!error.uncertain &&
                  error.status != null &&
                  error.status! < 500 &&
                  ![408, 429].contains(error.status)));
      if (definite) await _save(null, authorizationId, browser);
      rethrow;
    }
    final preparing =
        result.authorization?.status == 'PREPARING' ||
        result.subscription?.status == 'PREPARING';
    final resource = result.authorization?.id ?? result.subscription?.id;
    await _save(
      preparing && resource != null ? command.withResource(resource) : null,
      result.authorization?.id ?? authorizationId,
      browser,
    );
    lastOutcome = result;
    return result;
  }

  /// Reading the resource is safe; an unrelated current subscription is not
  /// proof that an unknown command succeeded, so it cannot clear that command.
  Future<BillingOutcome> consultPending() => _guard(() async {
    final command = pending;
    if (command == null) throw const Failure('No hay una operación pendiente.');
    final result = switch (command.action) {
      BillingAction.link => BillingOutcome(
        authorization: (command.resource ?? authorizationId) == null
            ? null
            : await repository.authorization(
                (command.resource ?? authorizationId)!,
              ),
      ),
      BillingAction.subscribe => BillingOutcome(
        subscription: command.resource == null
            ? await repository.currentSubscription()
            : await repository.subscription(command.resource!),
      ),
      BillingAction.fund || BillingAction.confirm => BillingOutcome(
        compensation: await repository.compensation(command.target),
      ),
    };
    _current();
    final resolved =
        command.resource != null &&
        ((result.authorization?.id == command.resource &&
                result.authorization?.status != 'PREPARING') ||
            (result.subscription?.id == command.resource &&
                result.subscription?.status != 'PREPARING'));
    if (resolved) {
      await _save(null, result.authorization?.id ?? authorizationId, browser);
    }
    lastOutcome = result;
    return result;
  });

  Future<void> openBrowser(
    PayPalReturn ticket,
    Uri url,
    Future<void> Function(Uri) launch,
  ) => _guard(() async {
    if (pending != null) {
      throw const Failure('Recupera primero la operación pendiente.');
    }
    if (![
          'billing-return',
          'subscription-return',
          'compensation-return',
        ].contains(ticket.host) ||
        ticket.id.isEmpty ||
        (!brand && ticket.host != 'billing-return')) {
      throw const Failure('La aprobación no corresponde a tu cuenta.');
    }
    paypalApproval(url.toString());
    await _save(pending, authorizationId, ticket);
    try {
      await launch(url);
    } on Object {
      await _save(pending, authorizationId, null);
      rethrow;
    }
  });
  Future<BillingOutcome?> checkBrowserReturn([PayPalReturn? returned]) {
    final check = _checking ??= _checkBrowserReturn(returned)
        .whenComplete(() => _checking = null);
    if (returned == null) return check;
    return check.then((result) {
      final matches = switch (returned.host) {
        'billing-return' => result?.authorization?.id == returned.id,
        'subscription-return' => result?.subscription?.id == returned.id,
        'compensation-return' =>
          result?.compensation?.collaboration == returned.id,
        _ => false,
      };
      return matches ? result : null;
    });
  }

  Future<BillingOutcome?> _checkBrowserReturn(PayPalReturn? returned) async {
    if (busy) await _idle?.future;
    await restore();
    final ticket = browser;
    if (ticket == null ||
        (returned != null &&
            (ticket.host != returned.host || ticket.id != returned.id))) {
      return null;
    }
    return _guard(() async {
      final result = switch (ticket.host) {
        'billing-return' => BillingOutcome(
          authorization: await repository.authorization(ticket.id),
        ),
        'subscription-return' when brand => BillingOutcome(
          subscription: await repository.subscription(ticket.id),
        ),
        'compensation-return' when brand => BillingOutcome(
          compensation: await repository.refreshPayment(ticket.id),
        ),
        _ => throw const Failure(
          'El retorno de PayPal no corresponde a tu cuenta.',
        ),
      };
      _current();
      final matches =
          result.authorization?.id == ticket.id ||
          result.subscription?.id == ticket.id ||
          result.compensation?.collaboration == ticket.id;
      if (!matches) {
        throw const Failure(
          'No se pudo verificar el retorno de PayPal.',
          uncertain: true,
        );
      }
      await _save(pending, result.authorization?.id ?? authorizationId, null);
      lastOutcome = result;
      return result;
    });
  }

  Future<List<BillingMethod>> usableMethods() async {
    final all = <String, BillingMethod>{};
    for (var page = 0; ; page++) {
      _current();
      final result = await repository.methods(page);
      _current();
      for (final method in result.items) {
        if (method.status == 'ACTIVE' && method.purpose == 'PAYMENT') {
          all[method.id] = method;
        }
      }
      if (!result.hasNext || result.items.isEmpty) return all.values.toList();
    }
  }
}
