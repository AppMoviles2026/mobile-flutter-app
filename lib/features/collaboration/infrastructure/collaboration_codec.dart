import '../../../core/infrastructure/api.dart';
import '../domain/workspace.dart';

class CollaborationCodec {
  static List<String> actions(dynamic data) =>
      (data as List? ?? []).cast<String>();
  static String text(Json row, String field) => row[field] as String? ?? '';
  static DateTime date(Json row, String field) =>
      DateTime.parse(row[field] as String);

  static AgreementTerms terms(Json row) {
    final compensation = row['compensation'] as Json;
    return AgreementTerms(
      text(row, 'termsVersion'),
      text(row, 'title'),
      text(row, 'brandName'),
      text(row, 'creatorName'),
      text(row, 'objective'),
      text(row, 'proposal'),
      [
        compensation['currency'],
        compensation['amount'],
        compensation['description'],
      ].where((v) => v != null).join(' '),
      date(row, 'acceptanceDeadline'),
      (row['deliverables'] as List)
          .cast<Json>()
          .map(
            (piece) => AgreedPiece(
              text(piece, 'id'),
              text(piece, 'contentType'),
              text(piece, 'description'),
              piece['quantity'] as int,
              date(piece, 'deadline'),
            ),
          )
          .toList(),
      campaignId: row['campaignId'] as String?,
      applicationId: row['applicationId'] as String?,
      creatorId: row['creatorId'] as String?,
    );
  }

  static Agreement agreement(Json row) => Agreement(
    text(row, 'id'),
    terms(row['snapshot'] as Json),
    text(row, 'status'),
    actions(row['availableActions']),
    row['collaborationId'] as String?,
  );

  static CollaborationRecord collaboration(Json row) => CollaborationRecord(
    text(row, 'id'),
    text(row, 'agreementId'),
    terms(row['snapshot'] as Json),
    text(row, 'status'),
    row['requiredQuantity'] as int,
    row['approvedQuantity'] as int,
    row['openIncidentCount'] as int,
    row['canOpenIncident'] == true,
    actions(row['availableActions']),
    (row['deliverables'] as List)
        .cast<Json>()
        .map(
          (o) => Obligation(
            text(o, 'deliverableId'),
            text(o, 'contentType'),
            text(o, 'description'),
            o['requiredQuantity'] as int,
            o['submittedQuantity'] as int,
            o['approvedQuantity'] as int,
            date(o, 'deadline'),
            o['overdue'] == true,
          ),
        )
        .toList(),
  );

  static ContentReference reference(Json row) => ContentReference(
    url: row['url'] as String?,
    assetId: row['assetId'] as String?,
  );
  static Json referenceBody(ContentReference reference) => {
    if (reference.url != null) 'url': reference.url,
    if (reference.assetId != null) 'assetId': reference.assetId,
  };
  static DeliveryContent content(Json row) => DeliveryContent(
    reference(row['content'] as Json),
    (row['evidence'] as List).cast<Json>().map(reference).toList(),
    text(row, 'notes'),
  );
  static Json contentBody(DeliveryContent value) => {
    'content': referenceBody(value.content),
    'evidence': value.evidence.map(referenceBody).toList(),
    'notes': value.notes,
  };

  static DeliveryRecord delivery(Json row) {
    final submission = row['currentSubmission'] as Json;
    final review = row['currentReview'] as Json?;
    return DeliveryRecord(
      text(row, 'id'),
      text(row, 'collaborationId'),
      text(row, 'obligationId'),
      row['version'] as int,
      text(row, 'status'),
      text(submission, 'id'),
      submission['revision'] as int,
      date(submission, 'submittedAt'),
      submission['late'] == true,
      content(submission['content'] as Json),
      actions(row['availableActions']),
      review?['observations'] as String?,
      DateTime.tryParse(text(row, 'effectiveCorrectionDeadline')),
      pieceNumber: row['pieceNumber'] as int? ?? 1,
      extensions: (row['correctionExtensions'] as List? ?? [])
          .cast<Json>()
          .map(
            (entry) => CorrectionExtension(
              date(entry, 'previousDeadline'),
              date(entry, 'deadline'),
              date(entry, 'acceptedAt'),
            ),
          )
          .toList(),
    );
  }

  static IncidentRecord incident(Json row) {
    final resolution = row['currentResolution'] as Json?;
    final terms = resolution?['terms'] as Json?;
    return IncidentRecord(
      text(row, 'id'),
      text(row, 'collaborationId'),
      text(row, 'category'),
      text(row, 'description'),
      text(row, 'status'),
      row['version'] as int,
      actions(row['availableActions']),
      resolution == null
          ? null
          : ResolutionRecord(
              text(resolution, 'id'),
              text(resolution, 'status'),
              text(terms!, 'outcome'),
              text(terms, 'description'),
              evidence: (terms['evidence'] as List? ?? [])
                  .cast<Json>()
                  .map(reference)
                  .toList(),
            ),
      evidence: (row['evidence'] as List? ?? [])
          .cast<Json>()
          .map(reference)
          .toList(),
    );
  }
}
