import '../domain/performance.dart';

class PreviewResults implements ResultRepository {
  const PreviewResults();
  @override
  List<Metric> metrics() => const [
    Metric('Alcance', '8 420', 'Instagram autorizado', '18–25 oct 2026'),
    Metric('Interacciones', '612', 'Instagram autorizado', '18–25 oct 2026'),
    Metric(
      'Visualizaciones',
      '12 180',
      'Instagram autorizado',
      '18–25 oct 2026',
    ),
  ];
}
