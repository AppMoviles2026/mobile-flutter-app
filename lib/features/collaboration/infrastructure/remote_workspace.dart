import '../../../core/domain/failure.dart';
import '../../../core/infrastructure/api.dart';
import '../domain/workspace.dart';
import 'collaboration_codec.dart';

class RemoteCollaborations implements CollaborationRepository {
  RemoteCollaborations(this.api, this.token);
  final Api api;
  final String token;
  Future<Json> _get(String path) async =>
      await api.request(path, token: token) as Json;
  Future<Json> _post(String path, Json body) async =>
      await api.request(path, token: token, method: 'POST', body: body) as Json;

  Future<PagedResult<T>> _page<T>(
    String path,
    int page,
    T Function(Json) map, {
    String? status,
  }) async {
    final row = await api.request(
      path,
      token: token,
      query: {'page': '$page', 'size': '10', 'status': ?status},
    ) as Json;
    return PagedResult(
      (row['items'] as List).cast<Json>().map(map).toList(),
      row['total'] as int,
      row['page'] as int,
      row['size'] as int,
    );
  }

  @override
  Future<PagedResult<Agreement>> agreements(int page, {String? status}) =>
      _page(
        'agreements/mine',
        page,
        CollaborationCodec.agreement,
        status: status,
      );
  @override
  Future<Agreement> agreement(String id) async =>
      CollaborationCodec.agreement(await _get('agreements/$id'));
  @override
  Future<Agreement> proposeAgreement(String application) async =>
      CollaborationCodec.agreement(
        await _post('agreements', {'applicationId': application}),
      );
  @override
  Future<Agreement> decideAgreement(Agreement agreement, bool accept) async =>
      CollaborationCodec.agreement(
        await _post('agreements/${agreement.id}/decisions', {
          'termsVersion': agreement.terms.version,
          'decision': accept ? 'ACCEPT' : 'REJECT',
        }),
      );
  @override
  Future<CollaborationRecord> recover(String agreement) async =>
      CollaborationCodec.collaboration(
        await _post('collaborations', {'agreementId': agreement}),
      );
  @override
  Future<PagedResult<CollaborationRecord>> collaborations(
    int page, {
    String? status,
    bool history = false,
  }) => _page(
    history ? 'collaborations/history' : 'collaborations/mine',
    page,
    CollaborationCodec.collaboration,
    status: status,
  );
  @override
  Future<CollaborationRecord> collaboration(String id) async =>
      CollaborationCodec.collaboration(await _get('collaborations/$id'));
  @override
  Future<PagedResult<HistoryEvent>> timeline(String id, int page) => _page(
    'collaborations/$id/history',
    page,
    (row) => HistoryEvent(
      row['type'] as String,
      DateTime.parse(row['occurredAt'] as String),
      row['details'] as Json,
    ),
  );
  @override
  Future<PagedResult<DeliveryRecord>> deliveries(
    String collaboration,
    int page, {
    String? status,
  }) => _page(
    'collaborations/$collaboration/deliverables',
    page,
    CollaborationCodec.delivery,
    status: status,
  );
  @override
  Future<DeliveryRecord> delivery(String id) async =>
      CollaborationCodec.delivery(await _get('deliverables/$id'));
  @override
  Future<PagedResult<DeliveryRecord>> revisions(
    DeliveryRecord delivery,
    int page,
  ) async {
    final result = await api.request(
      'deliverables/${delivery.id}/versions',
      token: token,
      query: {'page': '$page', 'size': '10'},
    ) as Json;
    final items = (result['items'] as List)
        .cast<Json>()
        .map(
          (revision) => CollaborationCodec.delivery({
            'id': delivery.id,
            'collaborationId': delivery.collaborationId,
            'obligationId': delivery.obligationId,
            'version': delivery.version,
            'currentSubmission': revision['submission'],
            'currentReview': revision['review'],
            'status':
                (revision['review'] as Json?)?['decision'] ??
                'PENDING_VALIDATION',
            'correctionExtensions': revision['correctionExtensions'],
            'effectiveCorrectionDeadline':
                ((revision['correctionExtensions'] as List? ?? []).isNotEmpty)
                ? (revision['correctionExtensions'] as List).last['deadline']
                : (revision['review'] as Json?)?['correctionDeadline'],
            'availableActions': <String>[],
          }),
        )
        .toList();
    return PagedResult(
      items,
      result['total'] as int,
      result['page'] as int,
      result['size'] as int,
    );
  }

  @override
  Future<DeliveryRecord> submit(
    String collaboration,
    String obligation,
    DeliveryContent content,
    String requestId,
  ) async {
    final result = await _post('collaborations/$collaboration/deliverables', {
      'requestId': requestId,
      'obligationId': obligation,
      'content': CollaborationCodec.contentBody(content),
    });
    return CollaborationCodec.delivery(result['deliverable'] as Json);
  }

  @override
  Future<DeliveryRecord> revise(
    DeliveryRecord delivery,
    DeliveryContent content,
    String requestId,
  ) async {
    final result = await _post('deliverables/${delivery.id}/versions', {
      'requestId': requestId,
      'expectedVersion': delivery.version,
      'content': CollaborationCodec.contentBody(content),
    });
    return CollaborationCodec.delivery(result['deliverable'] as Json);
  }

  @override
  Future<DeliveryRecord> review(
    DeliveryRecord delivery,
    bool approve,
    String observations,
    DateTime? deadline,
    String requestId,
  ) async {
    final result = await _post(
      'deliverables/${delivery.id}/${approve ? 'validation' : 'rejection'}',
      {
        'requestId': requestId,
        'submissionId': delivery.submissionId,
        'expectedVersion': delivery.version,
        'observations': observations.isEmpty ? null : observations,
        'correctionDeadline': deadline?.toUtc().toIso8601String(),
      },
    );
    return CollaborationCodec.delivery(result['deliverable'] as Json);
  }

  @override
  Future<PagedResult<IncidentRecord>> incidents(
    String collaboration,
    int page, {
    String? status,
  }) => _page(
    'collaborations/$collaboration/incidents',
    page,
    CollaborationCodec.incident,
    status: status,
  );
  @override
  Future<IncidentRecord> incident(String id) async =>
      CollaborationCodec.incident(await _get('incidents/$id'));

  @override
  Future<PagedResult<ResolutionRecord>> resolutions(
    String incident,
    int page,
  ) => _page('incidents/$incident/resolutions', page, (row) {
    final terms = row['terms'] as Json;
    return ResolutionRecord(
      row['id'] as String,
      row['status'] as String,
      terms['outcome'] as String,
      terms['description'] as String,
      evidence: (terms['evidence'] as List? ?? [])
          .cast<Json>()
          .map(CollaborationCodec.reference)
          .toList(),
    );
  });
  @override
  Future<IncidentRecord> openIncident(
    String collaboration,
    String category,
    String description,
    List<ContentReference> evidence,
    String requestId,
  ) async {
    final result = await _post('collaborations/$collaboration/incidents', {
      'requestId': requestId,
      'category': category,
      'description': description,
      'deliverableId': null,
      'evidence': evidence.map(CollaborationCodec.referenceBody).toList(),
    });
    return CollaborationCodec.incident(result['incident'] as Json);
  }

  @override
  Future<IncidentRecord> proposeResolution(
    IncidentRecord incident,
    String outcome,
    String description,
    String requestId, {
    DeliveryRecord? delivery,
    DateTime? deadline,
    List<ContentReference> evidence = const [],
  }) async {
    final result = await _post('incidents/${incident.id}/resolutions', {
      'requestId': requestId,
      'expectedVersion': incident.version,
      'terms': {
        'outcome': outcome,
        'description': description,
        'evidence': evidence.map(CollaborationCodec.referenceBody).toList(),
        if (delivery != null) ...{
          'deliverableId': delivery.id,
          'submissionId': delivery.submissionId,
          'expectedDeliverableVersion': delivery.version,
          'correctionDeadline': deadline?.toUtc().toIso8601String(),
        },
      },
    });
    return CollaborationCodec.incident(result['incident'] as Json);
  }

  @override
  Future<IncidentRecord> decideResolution(
    IncidentRecord incident,
    String decision,
    String reason,
    String requestId,
  ) async {
    final result = await _post(
      'incidents/${incident.id}/resolutions/${incident.resolution!.id}/decisions',
      {
        'requestId': requestId,
        'expectedVersion': incident.version,
        'decision': decision,
        'reason': reason.isEmpty ? null : reason,
      },
    );
    return CollaborationCodec.incident(result['incident'] as Json);
  }
}
