import '../../../core/domain/failure.dart';
import '../../../core/infrastructure/api.dart';
import '../../collaboration/domain/workspace.dart' show ContentReference;
import '../../collaboration/infrastructure/collaboration_codec.dart';
import '../domain/reports.dart';

class RemotePerformance implements PerformanceRepository {
  RemotePerformance(this.api, this.token);
  final Api api;
  final String token;
  Future<Json> _get(String path, {Map<String, String>? query}) async =>
      await api.request(path, token: token, query: query) as Json;
  Future<Json> _post(String path, Json body) async =>
      await api.request(path, token: token, method: 'POST', body: body) as Json;
  static Map<String, int> counts(Json row) =>
      row.map((key, value) => MapEntry(key, (value as num).toInt()));
  static PagedResult<T> page<T>(Json row, T Function(Json) map) => PagedResult(
    (row['items'] as List).cast<Json>().map(map).toList(),
    row['total'] as int,
    row['page'] as int,
    row['size'] as int,
  );
  static DateTime date(Json row, String field) =>
      DateTime.parse(row[field] as String);
  static String iso(DateTime value) => value.toUtc().toIso8601String();
  static MetricsSnapshot snapshot(Json row) {
    final period = row['period'] as Json;
    return MetricsSnapshot(
      row['id'] as String,
      row['sourceType'] as String,
      row['provider'] as String,
      row['periodKind'] as String,
      date(row, 'capturedAt'),
      date(period, 'start'),
      date(period, 'end'),
      counts(row['metrics'] as Json),
    );
  }

  static PerformanceEvidence evidenceRecord(Json row) {
    final period = row['period'] as Json;
    return PerformanceEvidence(
      row['id'] as String,
      row['collaborationId'] as String,
      row['submissionId'] as String?,
      row['description'] as String,
      (row['references'] as List)
          .cast<Json>()
          .map(CollaborationCodec.reference)
          .toList(),
      counts(row['claimedMetrics'] as Json),
      date(row, 'observedAt'),
      date(period, 'start'),
      date(period, 'end'),
      row['status'] as String,
      row['version'] as int,
      row['demonstration'] == true,
      row['observations'] as String?,
    );
  }

  static AttributionMechanism mechanism(
    Json row, {
    Map<String, int> interactions = const {},
  }) => AttributionMechanism(
    row['id'] as String,
    row['kind'] as String,
    row['label'] as String,
    row['status'] as String,
    row['availability'] as String,
    row['trackingUrl'] as String?,
    row['code'] as String?,
    row['version'] as int,
    row['demonstration'] == true,
    interactions,
  );
  Map<String, String> _paging(int index) => {'page': '$index', 'size': '10'};
  @override
  Future<MetricsReport> metrics(String collaboration, int index) async {
    final row = await _get(
      'collaborations/$collaboration/metrics',
      query: _paging(index),
    );
    return MetricsReport(
      row['automaticAvailability'] as String,
      row['manualEvidenceCount'] as int,
      page(row['publications'] as Json, (observation) {
        final publication = observation['publication'] as Json;
        return PublicationMetrics(
          publication['socialId'] as String,
          publication['postId'] as String,
          publication['platform'] as String,
          observation['availability'] as String,
          (observation['bindings'] as List)
              .cast<Json>()
              .map((b) => b['submissionId'] as String)
              .toList(),
          observation['snapshot'] == null
              ? null
              : snapshot(observation['snapshot'] as Json),
        );
      }),
    );
  }

  @override
  Future<void> refresh(
    String collaboration,
    String social,
    String submission,
    String post,
    String requestId,
  ) async {
    await _post('collaborations/$collaboration/metrics/refresh', {
      'requestId': requestId,
      'socialId': social,
      'submissionId': submission,
      'postId': post,
    });
  }

  @override
  Future<PagedResult<MetricsSnapshot>> snapshots(
    String collaboration,
    int index,
  ) async => page(
    await _get(
      'collaborations/$collaboration/metrics/snapshots',
      query: _paging(index),
    ),
    snapshot,
  );
  @override
  Future<PagedResult<PerformanceEvidence>> evidence(
    String collaboration,
    int index, {
    String? status,
  }) async => page(
    await _get(
      'collaborations/$collaboration/evidence',
      query: {..._paging(index), 'status': ?status},
    ),
    evidenceRecord,
  );
  @override
  Future<PerformanceEvidence> evidenceDetail(String id) async =>
      evidenceRecord(await _get('performance-evidence/$id'));
  @override
  Future<PerformanceEvidence> registerEvidence(
    String collaboration,
    String? submission,
    String description,
    List<ContentReference> references,
    Map<String, int> claimed,
    DateTime observed,
    DateTime start,
    DateTime end,
    String requestId,
  ) async {
    final row = await _post('collaborations/$collaboration/evidence', {
      'requestId': requestId,
      'submissionId': submission,
      'description': description,
      'references': references.map(CollaborationCodec.referenceBody).toList(),
      'claimedMetrics': claimed,
      'observedAt': iso(observed),
      'period': {'start': iso(start), 'end': iso(end)},
    });
    return evidenceRecord(row['evidence'] as Json);
  }

  @override
  Future<PerformanceEvidence> reviewEvidence(
    PerformanceEvidence evidence,
    bool verified,
    String observations,
    String requestId,
  ) async {
    final row = await _post(
      'performance-evidence/${evidence.id}/verification',
      {
        'requestId': requestId,
        'expectedVersion': evidence.version,
        'decision': verified ? 'VERIFIED' : 'REJECTED',
        'observations': observations.isEmpty ? null : observations,
      },
    );
    return evidenceRecord(row['evidence'] as Json);
  }

  @override
  Future<AttributionReport> attribution(
    String collaboration,
    int index, {
    DateTime? start,
    DateTime? end,
  }) async {
    final row = await _get(
      'collaborations/$collaboration/attribution',
      query: {
        ..._paging(index),
        if (start != null) 'start': iso(start),
        if (end != null) 'end': iso(end),
      },
    );
    final period = row['period'] as Json;
    return AttributionReport(
      row['availability'] as String,
      date(period, 'start'),
      date(period, 'end'),
      counts(row['totals'] as Json),
      counts(row['demonstrationTotals'] as Json),
      row['warning'] as String,
      page(
        row['mechanisms'] as Json,
        (item) => mechanism(
          item['mechanism'] as Json,
          interactions: counts(item['interactions'] as Json),
        ),
      ),
    );
  }

  @override
  Future<List<AttributionDestination>> destinations() async =>
      (await api.request('attribution/destinations', token: token) as List)
          .cast<Json>()
          .map(
            (row) => AttributionDestination(
              row['id'] as String,
              row['url'] as String,
            ),
          )
          .toList();
  @override
  Future<AttributionMechanism> createMechanism(
    String collaboration,
    String kind,
    String label,
    String? destination,
    String requestId,
  ) async {
    final row = await _post('collaborations/$collaboration/attribution', {
      'requestId': requestId,
      'kind': kind,
      'label': label,
      'destinationId': destination,
    });
    return mechanism(row['mechanism'] as Json);
  }

  @override
  Future<AttributionMechanism> changeMechanism(
    AttributionMechanism value,
    bool active,
    String requestId,
  ) async {
    final row = await _post('attribution/${value.id}/status', {
      'requestId': requestId,
      'expectedVersion': value.version,
      'status': active ? 'ACTIVE' : 'INACTIVE',
    });
    return mechanism(row['mechanism'] as Json);
  }

  @override
  Future<void> recordInteraction(
    AttributionMechanism mechanism,
    String type,
    DateTime occurred,
    String evidence,
    String requestId,
  ) async {
    await _post('attribution/${mechanism.id}/interactions', {
      'requestId': requestId,
      'eventId': requestId,
      'type': type,
      'occurredAt': iso(occurred),
      'evidenceId': evidence,
    });
  }

  @override
  Future<PagedResult<AttributionInteraction>> interactions(
    String mechanism,
    int index,
  ) async => page(
    await _get('attribution/$mechanism/interactions', query: _paging(index)),
    (row) => AttributionInteraction(
      row['type'] as String,
      row['source'] as String,
      date(row, 'occurredAt'),
      row['includedInTotals'] == true,
      row['demonstration'] == true,
    ),
  );
}
