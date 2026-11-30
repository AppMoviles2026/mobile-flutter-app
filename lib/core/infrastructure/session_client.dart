import 'package:http/http.dart' as http;

import '../domain/failure.dart';

/// Applies the same session boundary to JSON, multipart and private downloads.
class SessionClient extends http.BaseClient {
  SessionClient(
    this.inner, {
    required this.generation,
    required this.acceptsToken,
    required this.invalidate,
  });

  final http.Client inner;
  final int Function() generation;
  final bool Function(String) acceptsToken;
  final Future<void> Function(String) invalidate;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final authorization = request.headers['Authorization'];
    final token = authorization?.startsWith('Bearer ') == true
        ? authorization!.substring(7)
        : null;
    final owner = generation();
    void verifyOwner() {
      if (token != null && (owner != generation() || !acceptsToken(token))) {
        throw const Failure(
          'La sesión cambió. Vuelve a abrir esta pantalla.',
          code: 'SESSION_CHANGED',
        );
      }
    }

    verifyOwner();
    final response = await inner.send(request);
    // Verify after reading too: the user may sign out while bytes arrive.
    final bytes = await response.stream.toBytes();
    verifyOwner();
    if (token != null && response.statusCode == 401) {
      await invalidate(token);
    }
    return http.StreamedResponse(
      Stream.value(bytes),
      response.statusCode,
      headers: response.headers,
      contentLength: bytes.length,
      request: response.request,
      reasonPhrase: response.reasonPhrase,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
    );
  }

  @override
  void close() => inner.close();
}
