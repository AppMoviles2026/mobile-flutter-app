import '../../../core/domain/failure.dart';
import '../../collaboration/domain/workspace.dart' show ContentReference;

class PerformanceInputs {
  static void period(DateTime start, DateTime end, {DateTime? latest}) {
    if (end.isBefore(start) || end.isAfter(latest ?? DateTime.now())) {
      throw const Failure(
        'Ingresa un periodo válido, anterior a la fecha observada.',
      );
    }
  }

  static Uri? https(String? text) {
    if (text == null || text.trim().isEmpty || text.trim().length > 2048) {
      return null;
    }
    final url = Uri.tryParse(text.trim());
    return url != null &&
            url.scheme == 'https' &&
            url.host.isNotEmpty &&
            url.userInfo.isEmpty
        ? url
        : null;
  }

  static String? videoId(String? text) {
    final url = https(text);
    if (url == null ||
        !['tiktok.com', 'www.tiktok.com'].contains(url.host.toLowerCase()) ||
        url.port != 443) {
      return null;
    }
    return RegExp(r'^/@[^/]+/video/([0-9]{1,40})/?$')
        .firstMatch(url.path)
        ?.group(1);
  }

  static Uri? tracking(String? text) {
    if (text == null || text.length > 2048) return null;
    final url = Uri.tryParse(text);
    return url != null &&
            ['http', 'https'].contains(url.scheme) &&
            url.host.isNotEmpty &&
            url.userInfo.isEmpty &&
            !url.hasQuery &&
            !url.hasFragment &&
            RegExp(r'^/api/v1/public/attribution/[A-Za-z0-9_-]{43}$')
                .hasMatch(url.path)
        ? url
        : null;
  }

  static void references(List<ContentReference> values) {
    if (values.isEmpty || values.length > 10) {
      throw const Failure('Agrega entre una y diez referencias.');
    }
    final seen = <String>{};
    for (final value in values) {
      if ((value.url == null) == (value.assetId == null) ||
          (value.url != null && https(value.url) == null) ||
          (value.assetId != null && value.assetId!.trim().isEmpty) ||
          !seen.add(
            value.url == null ? 'asset:${value.assetId}' : 'url:${value.url}',
          )) {
        throw const Failure(
          'Usa referencias distintas: enlaces HTTPS sin credenciales o archivos adjuntos.',
        );
      }
    }
  }

  static Map<String, int> metrics(String text) {
    final result = <String, int>{};
    for (final pair
        in text.split('\n').where((line) => line.trim().isNotEmpty)) {
      final fields = pair.split('=');
      final value = fields.length == 2 ? int.tryParse(fields[1].trim()) : null;
      if (value == null ||
          value < 0 ||
          !const [
            'VIEWS',
            'LIKES',
            'COMMENTS',
            'SHARES',
            'REACH',
            'IMPRESSIONS',
            'ENGAGEMENT',
            'CLICKS',
            'CONVERSIONS',
          ].contains(fields[0].trim().toUpperCase()) ||
          result.containsKey(fields[0].trim().toUpperCase())) {
        throw const Failure(
          'Ingresa una métrica por línea con formato nombre=valor y un valor entero positivo.',
        );
      }
      result[fields[0].trim().toUpperCase()] = value;
    }
    return result;
  }
}
