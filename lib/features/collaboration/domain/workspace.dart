import '../../../core/domain/failure.dart';

class AgreedPiece {
  const AgreedPiece(
    this.id,
    this.title,
    this.description,
    this.quantity,
    this.deadline,
  );
  final String id, title, description;
  final int quantity;
  final DateTime deadline;
}

class AgreementTerms {
  const AgreementTerms(
    this.version,
    this.title,
    this.brand,
    this.creator,
    this.objective,
    this.proposal,
    this.compensation,
    this.acceptanceDeadline,
    this.pieces, {
    this.campaignId,
    this.applicationId,
    this.creatorId,
  });
  final String? campaignId, applicationId, creatorId;
  final String version,
      title,
      brand,
      creator,
      objective,
      proposal,
      compensation;
  final DateTime acceptanceDeadline;
  final List<AgreedPiece> pieces;
}

class Agreement {
  const Agreement(
    this.id,
    this.terms,
    this.status,
    this.actions,
    this.collaborationId,
  );
  final String id, status;
  final AgreementTerms terms;
  final List<String> actions;
  final String? collaborationId;
}

class Obligation {
  const Obligation(
    this.id,
    this.type,
    this.description,
    this.required,
    this.submitted,
    this.approved,
    this.deadline,
    this.overdue,
  );
  final String id, type, description;
  final int required, submitted, approved;
  final DateTime deadline;
  final bool overdue;
}

class CollaborationRecord {
  const CollaborationRecord(
    this.id,
    this.agreementId,
    this.terms,
    this.status,
    this.required,
    this.approved,
    this.incidents,
    this.canOpenIncident,
    this.actions,
    this.obligations,
  );
  final String id, agreementId, status;
  final AgreementTerms terms;
  final int required, approved, incidents;
  final bool canOpenIncident;
  final List<String> actions;
  final List<Obligation> obligations;
}

class ContentReference {
  const ContentReference({this.url, this.assetId});
  final String? url, assetId;
}

class DeliveryContent {
  const DeliveryContent(this.content, this.evidence, this.notes);
  final ContentReference content;
  final List<ContentReference> evidence;
  final String notes;
}

class DeliveryRecord {
  const DeliveryRecord(
    this.id,
    this.collaborationId,
    this.obligationId,
    this.version,
    this.status,
    this.submissionId,
    this.revision,
    this.submittedAt,
    this.late,
    this.content,
    this.actions,
    this.observations,
    this.correctionDeadline, {
    this.extensions = const [],
    this.pieceNumber = 1,
  });
  final String id, collaborationId, obligationId, status, submissionId;
  final int version, revision;
  final DateTime submittedAt;
  final bool late;
  final DeliveryContent content;
  final List<String> actions;
  final String? observations;
  final DateTime? correctionDeadline;
  final List<CorrectionExtension> extensions;
  final int pieceNumber;
}

class CorrectionExtension {
  const CorrectionExtension(
    this.previousDeadline,
    this.deadline,
    this.acceptedAt,
  );
  final DateTime previousDeadline, deadline, acceptedAt;
}

class ResolutionRecord {
  const ResolutionRecord(
    this.id,
    this.status,
    this.outcome,
    this.description, {
    this.evidence = const [],
  });
  final String id, status, outcome, description;
  final List<ContentReference> evidence;
}

class IncidentRecord {
  const IncidentRecord(
    this.id,
    this.collaborationId,
    this.category,
    this.description,
    this.status,
    this.version,
    this.actions,
    this.resolution, {
    this.evidence = const [],
  });
  final String id, collaborationId, category, description, status;
  final int version;
  final List<String> actions;
  final ResolutionRecord? resolution;
  final List<ContentReference> evidence;
}

class HistoryEvent {
  const HistoryEvent(this.type, this.time, this.details);
  final String type;
  final DateTime time;
  final Map<String, Object?> details;
}

abstract interface class CollaborationRepository {
  Future<PagedResult<Agreement>> agreements(int page, {String? status});
  Future<Agreement> agreement(String id);
  Future<Agreement> proposeAgreement(String application);
  Future<Agreement> decideAgreement(Agreement agreement, bool accept);
  Future<CollaborationRecord> recover(String agreement);
  Future<PagedResult<CollaborationRecord>> collaborations(
    int page, {
    String? status,
    bool history = false,
  });
  Future<CollaborationRecord> collaboration(String id);
  Future<PagedResult<HistoryEvent>> timeline(String id, int page);
  Future<PagedResult<DeliveryRecord>> deliveries(
    String collaboration,
    int page, {
    String? status,
  });
  Future<DeliveryRecord> delivery(String id);
  Future<PagedResult<DeliveryRecord>> revisions(
    DeliveryRecord delivery,
    int page,
  );
  Future<DeliveryRecord> submit(
    String collaboration,
    String obligation,
    DeliveryContent content,
    String requestId,
  );
  Future<DeliveryRecord> revise(
    DeliveryRecord delivery,
    DeliveryContent content,
    String requestId,
  );
  Future<DeliveryRecord> review(
    DeliveryRecord delivery,
    bool approve,
    String observations,
    DateTime? deadline,
    String requestId,
  );
  Future<PagedResult<IncidentRecord>> incidents(
    String collaboration,
    int page, {
    String? status,
  });
  Future<IncidentRecord> incident(String id);
  Future<PagedResult<ResolutionRecord>> resolutions(String incident, int page);
  Future<IncidentRecord> openIncident(
    String collaboration,
    String category,
    String description,
    List<ContentReference> evidence,
    String requestId,
  );
  Future<IncidentRecord> proposeResolution(
    IncidentRecord incident,
    String outcome,
    String description,
    String requestId, {
    DeliveryRecord? delivery,
    DateTime? deadline,
    List<ContentReference> evidence = const [],
  });
  Future<IncidentRecord> decideResolution(
    IncidentRecord incident,
    String decision,
    String reason,
    String requestId,
  );
}
