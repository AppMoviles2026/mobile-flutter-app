import '../../../core/domain/failure.dart';

enum CampaignStatus { draft, open, closed, cancelled }

enum CompensationType { cash, product, service, credit, barter }

enum RequirementRule {
  manualConfirmation,
  nicheEquals,
  locationEquals,
  authorizedPlatform,
}

enum ApplicationStatus { pending, selected, rejected, cancelled }

class Compensation {
  const Compensation(this.type, this.description, {this.amount, this.currency});
  final CompensationType type;
  final String description;
  final num? amount;
  final String? currency;

  String get label => switch (type) {
    CompensationType.cash => '${currency ?? ''} ${amount ?? ''}'.trim(),
    CompensationType.product => 'Producto',
    CompensationType.service => 'Servicio',
    CompensationType.credit => 'Crédito',
    CompensationType.barter => 'Canje',
  };
}

class Requirement {
  const Requirement(
    this.description,
    this.mandatory,
    this.rule, {
    this.id,
    this.expected,
  });
  final String description;
  final bool mandatory;
  final RequirementRule rule;
  final String? id, expected;
}

class Deliverable {
  const Deliverable(this.type, this.description, this.quantity, this.deadline);
  final String type, description;
  final int quantity;
  final DateTime deadline;
}

class CampaignBasics {
  const CampaignBasics(
    this.title,
    this.objective,
    this.description,
    this.category,
    this.audience,
    this.location,
  );
  final String title, objective, description, category, audience, location;

  void validate() {
    if (title.isEmpty ||
        objective.isEmpty ||
        category.isEmpty ||
        audience.isEmpty) {
      throw const Failure(
        'Completa el título, objetivo, categoría y público objetivo.',
      );
    }
    if (title.length > 200 ||
        objective.length > 2000 ||
        description.length > 5000 ||
        category.length > 100 ||
        audience.length > 2000 ||
        location.length > 150) {
      throw const Failure(
        'Revisa la longitud de los datos básicos de la campaña.',
      );
    }
  }
}

class CampaignConditions {
  const CampaignConditions(
    this.requirements,
    this.deliverables,
    this.deadline,
    this.compensation,
  );
  final List<Requirement> requirements;
  final List<Deliverable> deliverables;
  final DateTime deadline;
  final Compensation compensation;

  void validate(DateTime now) {
    if (!deadline.isAfter(now)) {
      throw const Failure('La fecha de postulación debe ser futura.');
    }
    if (deliverables.isEmpty ||
        deliverables.length > 50 ||
        deliverables.any(
          (item) =>
              item.type.isEmpty ||
              item.description.isEmpty ||
              item.description.length > 2000 ||
              item.quantity < 1 ||
              item.quantity > 1000 ||
              item.type.length > 100 ||
              item.description.length > 2000 ||
              !item.deadline.isAfter(deadline),
        )) {
      throw const Failure(
        'Completa los entregables con una fecha posterior al cierre de postulaciones.',
      );
    }
    if (requirements.isEmpty ||
        requirements.length > 50 ||
        requirements.any(
          (item) =>
              item.description.isEmpty ||
              item.description.length > 2000 ||
              (item.rule != RequirementRule.manualConfirmation &&
                  (item.expected?.isEmpty ?? true)),
        )) {
      throw const Failure(
        'Completa las descripciones y los valores de los requisitos.',
      );
    }
    if (compensation.type == CompensationType.cash &&
        ((compensation.amount ?? 0) <= 0 ||
            !(compensation.amount?.isFinite ?? false) ||
            !RegExp(r'^[A-Z]{3}$').hasMatch(compensation.currency ?? ''))) {
      throw const Failure(
        'Ingresa un monto positivo y una moneda de tres letras, por ejemplo PEN.',
      );
    }
    if (compensation.description.isEmpty ||
        compensation.description.length > 2000) {
      throw const Failure('Describe la compensación.');
    }
  }
}

class Campaign {
  const Campaign({
    required this.id,
    required this.brandId,
    required this.brandName,
    required this.basics,
    required this.status,
    required this.acceptsApplications,
    this.version,
    this.deadline,
    this.compensation,
    this.requirements = const [],
    this.deliverables = const [],
  });
  final String id, brandId, brandName;
  final CampaignBasics basics;
  final CampaignStatus status;
  final bool acceptsApplications;
  final DateTime? deadline;
  final Compensation? compensation;
  final int? version;
  final List<Requirement> requirements;
  final List<Deliverable> deliverables;

  bool matchesConditions(CampaignConditions value) {
    if (deadline != value.deadline ||
        compensation?.type != value.compensation.type ||
        compensation?.amount != value.compensation.amount ||
        compensation?.currency != value.compensation.currency ||
        compensation?.description != value.compensation.description ||
        requirements.length != value.requirements.length ||
        deliverables.length != value.deliverables.length) {
      return false;
    }
    for (var i = 0; i < requirements.length; i++) {
      final a = requirements[i], b = value.requirements[i];
      if (a.description != b.description ||
          a.mandatory != b.mandatory ||
          a.rule != b.rule ||
          a.expected != b.expected) {
        return false;
      }
    }
    for (var i = 0; i < deliverables.length; i++) {
      final a = deliverables[i], b = value.deliverables[i];
      if (a.type != b.type ||
          a.description != b.description ||
          a.quantity != b.quantity ||
          a.deadline != b.deadline) {
        return false;
      }
    }
    return true;
  }

  bool availableAt(DateTime now) =>
      status == CampaignStatus.open &&
      acceptsApplications &&
      (deadline?.isAfter(now) ?? false);

  String get statusLabel => switch (status) {
    CampaignStatus.draft => 'Borrador',
    CampaignStatus.open => 'Abierta',
    CampaignStatus.closed => 'Cerrada',
    CampaignStatus.cancelled => 'Cancelada',
  };
}

class CampaignSearch {
  const CampaignSearch({
    this.query = '',
    this.category = '',
    this.location = '',
    this.compensation,
  });
  final String query, category, location;
  final CompensationType? compensation;
}

class Proposal {
  const Proposal({
    required this.id,
    required this.campaignId,
    required this.title,
    required this.brand,
    required this.message,
    required this.status,
    required this.submittedAt,
    required this.confirmed,
    required this.version,
    this.decidedAt,
    this.decisionReason,
  });
  final String id, campaignId, title, brand, message;
  final ApplicationStatus status;
  final DateTime submittedAt;
  final Set<String> confirmed;
  final int version;
  final DateTime? decidedAt;
  final String? decisionReason;
  bool get editable => status == ApplicationStatus.pending;
  String get statusLabel => switch (status) {
    ApplicationStatus.pending => 'Pendiente',
    ApplicationStatus.selected => 'Seleccionada',
    ApplicationStatus.rejected => 'Rechazada',
    ApplicationStatus.cancelled => 'Cancelada',
  };
}

abstract interface class CampaignRepository {
  Future<PagedResult<Campaign>> mine(int page, {int size = 10});
  Future<PagedResult<Campaign>> published(int page, {int size = 10});
  Future<PagedResult<Campaign>> search(
    CampaignSearch filters,
    int page, {
    int size = 10,
  });
  Future<Campaign> details(String id);
  Future<Campaign> create(CampaignBasics basics, String key);
  Future<Campaign> updateDraft(String id, CampaignBasics basics, int version);
  Future<Campaign> saveConditions(
    String id,
    CampaignConditions conditions, {
    int? expectedVersion,
  });
  Future<Campaign> publish(String id);
  Future<void> discard(String id);
  Future<Campaign> close(String id);
}

abstract interface class ApplicationRepository {
  Future<PagedResult<Proposal>> applications(int page, {int size = 10});
  Future<Proposal> application(String id);
  Future<Proposal> submit(
    String campaignId,
    String message,
    Set<String> confirmed,
    String key,
  );
  Future<Proposal> update(String id, String message, int version);
  Future<Proposal> cancel(String id, int version);
}

extension RequirementRuleLabel on RequirementRule {
  String get label => switch (this) {
    RequirementRule.manualConfirmation => 'Confirmación manual',
    RequirementRule.nicheEquals => 'Nicho del creador',
    RequirementRule.locationEquals => 'Ubicación del creador',
    RequirementRule.authorizedPlatform => 'Red social autorizada',
  };
}
