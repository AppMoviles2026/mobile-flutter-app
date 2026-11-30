import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../domain/failure.dart';
import '../domain/private_asset.dart';
import 'api.dart';

class RemoteAssets implements PrivateAssetRepository {
  RemoteAssets(this.api, this.token);
  final Api api;
  final String token;
  PrivateAsset _map(Json row) => PrivateAsset(
    row['id'] as String,
    row['filename'] as String,
    row['mediaType'] as String,
    row['byteSize'] as int,
  );

  @override
  Future<PrivateAsset> details(String prefix, String id) async {
    final row = await api.request(
      '$prefix/${Uri.encodeComponent(id)}',
      token: token,
    ) as Json;
    return _map(row['asset'] as Json);
  }

  @override
  Future<PrivateAsset> upload(
    String path,
    PrivateDocument document,
    String requestId,
  ) async {
    if (document.bytes.isEmpty ||
        document.bytes.length > 10 * 1024 * 1024 ||
        ![
          'image/jpeg',
          'image/png',
          'application/pdf',
          'image/webp',
          'video/mp4',
        ].contains(document.mediaType)) {
      throw const Failure(
        'Adjunta PDF, JPEG, PNG, WebP o MP4 de hasta 10 MiB.',
      );
    }
    final request = http.MultipartRequest('POST', api.base.resolve(path))
      ..followRedirects = false
      ..headers.addAll({
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Idempotency-Key': requestId,
      })
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          document.bytes,
          filename: document.name,
          contentType: MediaType.parse(document.mediaType),
        ),
      );
    try {
      final response = await api.client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 40));
      Json row = {};
      try {
        row = jsonDecode(utf8.decode(response.bodyBytes)) as Json;
      } on Object {
        if (response.statusCode >= 200 && response.statusCode < 300) {
          throw const Failure(
            'No se pudo confirmar la carga. Reintenta el mismo archivo.',
            uncertain: true,
          );
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Failure(
          row['message'] as String? ?? 'No se pudo adjuntar el archivo.',
          status: response.statusCode,
          code: row['code'] as String?,
        );
      }
      return _map(row['asset'] as Json);
    } on TimeoutException {
      throw const Failure(
        'La carga tardó demasiado. Reintenta el mismo archivo.',
        uncertain: true,
      );
    } on http.ClientException {
      throw const Failure('No se pudo cargar el archivo.', uncertain: true);
    }
  }

  @override
  Future<PrivateDocument> download(String prefix, PrivateAsset asset) async {
    final request =
        http.Request(
            'GET',
            api.base.resolve(
              '$prefix/${Uri.encodeComponent(asset.id)}/content',
            ),
          )
          ..followRedirects = false
          ..headers['Authorization'] = 'Bearer $token';
    try {
      final response = await api.client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 40));
      if (response.statusCode != 200) {
        throw Failure(
          'No se pudo descargar el archivo.',
          status: response.statusCode,
        );
      }
      return PrivateDocument(asset.name, asset.mediaType, response.bodyBytes);
    } on TimeoutException {
      throw const Failure('La descarga tardó demasiado.', uncertain: true);
    } on http.ClientException {
      throw const Failure('No se pudo descargar el archivo.', uncertain: true);
    }
  }
}
