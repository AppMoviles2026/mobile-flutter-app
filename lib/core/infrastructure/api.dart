import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../domain/failure.dart';

typedef Json = Map<String, dynamic>;

class Api {
  Api(this.base, this.client) {
    final local = kDebugMode && base.scheme == 'http';
    if ((!local && base.scheme != 'https') ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        !base.path.endsWith('/')) {
      throw const Failure(
        'Configura API_BASE_URL con una URL válida terminada en /.',
      );
    }
  }

  final Uri base;
  final http.Client client;

  Future<dynamic> request(
    String path, {
    String method = 'GET',
    String? token,
    Json? body,
    Map<String, String>? query,
    String? idempotencyKey,
  }) async {
    final uri = base.resolve(path).replace(queryParameters: query);
    final request = http.Request(method, uri)..followRedirects = false;
    request.headers['Accept'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (idempotencyKey != null) {
      request.headers['Idempotency-Key'] = idempotencyKey;
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 20));
      final success = response.statusCode >= 200 && response.statusCode < 300;
      dynamic data;
      if (response.bodyBytes.isNotEmpty) {
        try {
          data = jsonDecode(utf8.decode(response.bodyBytes));
        } on FormatException {
          if (success) {
            throw Failure(
              'Respuesta inválida del servidor.',
              uncertain: method != 'GET',
            );
          }
        }
      }
      if (!success) {
        final error = data is Json ? data : <String, dynamic>{};
        final fields = error['fieldErrors'];
        throw Failure(
          error['message'] as String? ?? 'No se pudo completar la solicitud.',
          status: response.statusCode,
          code: error['code'] as String?,
          fields: fields is Map
              ? fields.map(
                  (key, value) => MapEntry(key.toString(), value.toString()),
                )
              : const {},
        );
      }
      return data;
    } on TimeoutException {
      throw const Failure(
        'El servidor tardó demasiado. Verifica la operación antes de repetirla.',
        uncertain: true,
      );
    } on http.ClientException {
      throw const Failure('No se pudo conectar al servidor.', uncertain: true);
    }
  }
}
