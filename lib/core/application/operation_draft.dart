import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/failure.dart';
import '../domain/private_asset.dart';

typedef SubmitOperation = Future<void> Function(Map<String, String>, String);

class AttachmentSelection {
  final assets = <PrivateAsset>[];
  PrivateDocument? pending;
  Future<void>? running;
  String? requestId;
}

class OperationDraft extends ChangeNotifier {
  OperationDraft(this.isActive, {this.canStart});
  final bool Function() isActive;
  final bool Function()? canStart;
  String title = 'Operación pendiente';
  final fields = <String, String>{};
  final attachments = AttachmentSelection();
  String? requestId;
  Map<String, String>? _body;
  SubmitOperation? _submit;
  Future<void>? running;
  bool completed = false;
  Object? failure;
  bool get locked => requestId != null || running != null;

  Future<void> execute(SubmitOperation submit, Map<String, String> values) {
    if (!isActive()) {
      return Future.error(
        const Failure('La sesión cambió.', code: 'SESSION_CHANGED'),
      );
    }
    if (running != null) return running!;
    if (canStart?.call() == false) {
      return Future.error(
        const Failure(
          'Verifica primero la operación pendiente de colaboración.',
        ),
      );
    }
    if (completed) return Future.value();
    requestId ??= const Uuid().v4();
    _body ??= Map.unmodifiable(values);
    _submit ??= submit;
    final work = Future<void>.microtask(_execute);
    running = work;
    notifyListeners();
    return work;
  }

  Future<void> retry() {
    if (_submit == null || _body == null) return Future.value();
    return execute(_submit!, _body!);
  }

  Future<void> _execute() async {
    try {
      await _submit!(_body!, requestId!);
      if (isActive()) {
        completed = true;
        requestId = null;
        failure = null;
      }
    } on Object catch (error) {
      failure = error;
      // A definitive business rejection permits editing after reloading. An
      // uncertain outcome keeps both the original callback/version and body.
      if (error is Failure &&
          !error.uncertain &&
          (error.status == null ||
              (error.status! < 500 && ![408, 429].contains(error.status)))) {
        requestId = null;
        _body = null;
        _submit = null;
      }
      rethrow;
    } finally {
      running = null;
      if (isActive()) notifyListeners();
    }
  }
}

/// Owned by the private workspace; no draft or callback crosses a session.
class OperationDrafts extends ChangeNotifier {
  OperationDrafts(this.isActive);
  final bool Function() isActive;
  final _entries = <String, OperationDraft>{};
  Iterable<MapEntry<String, OperationDraft>> get pending =>
      _entries.entries.where(
        (entry) =>
            !entry.value.completed &&
            (entry.value.requestId != null || entry.value.running != null),
      );
  OperationDraft obtain(String key) {
    final previous = _entries[key];
    if (previous != null && !previous.completed) return previous;
    final draft = OperationDraft(
      isActive,
      canStart: () => pending.every((entry) => entry.key == key),
    );
    draft.addListener(notifyListeners);
    return _entries[key] = draft;
  }
}
