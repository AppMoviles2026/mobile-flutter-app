enum CompensationState {
  pending('Pendiente'),
  paid('Pagada'),
  incident('Afectada por incidencia');

  const CompensationState(this.label);
  final String label;
}

class Plan {
  const Plan(this.name, this.description);
  final String name, description;
}

abstract interface class BillingPreviewRepository {
  List<Plan> plans();
  String compensation();
}
