import '../domain/billing.dart';

class PreviewBilling implements BillingPreviewRepository {
  const PreviewBilling();
  @override
  List<Plan> plans() => const [
    Plan('Esencial', 'Para comenzar con campañas pequeñas.'),
    Plan('Crecimiento', 'Para gestionar más colaboraciones y análisis.'),
  ];
  @override
  String compensation() => 'S/ 180 + productos';
}
