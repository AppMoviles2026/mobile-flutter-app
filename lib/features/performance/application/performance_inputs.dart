import '../../../core/domain/failure.dart';

class PerformanceInputs {
  static void period(DateTime start, DateTime end, {DateTime? latest}) {
    if (end.isBefore(start) || end.isAfter(latest ?? DateTime.now())) {
      throw const Failure(
        'Ingresa un periodo válido, anterior a la fecha observada.',
      );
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
