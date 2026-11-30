import '../../../core/domain/failure.dart';
import '../../collaboration/domain/workspace.dart' show ContentReference;

class MetricsSnapshot {
  const MetricsSnapshot(
    this.id,
    this.source,
    this.provider,
    this.periodKind,
    this.capturedAt,
    this.start,
    this.end,
    this.metrics, {
    this.submissionId,
  });
  final String? submissionId;
  final String id, source, provider, periodKind;
  final DateTime capturedAt, start, end;
  final Map<String, int> metrics;
}

class PublicationMetrics {
  const PublicationMetrics(
    this.socialId,
    this.postId,
    this.platform,
    this.availability,
    this.submissions,
    this.snapshot, {
    this.publicationId,
    this.bindings = const [],
    this.lastRefresh,
    this.appliesToCurrentContent = true,
  });
  final String? publicationId;
  final List<PublicationBinding> bindings;
  final MetricsRefresh? lastRefresh;
  final bool appliesToCurrentContent;
  final String socialId, postId, platform, availability;
  final List<String> submissions;
  final MetricsSnapshot? snapshot;
}

class MetricsReport {
  const MetricsReport(
    this.availability,
    this.evidenceCount,
    this.publications, {
    this.availablePublications = 0,
  });
  final int availablePublications;
  final String availability;
  final int evidenceCount;
  final PagedResult<PublicationMetrics> publications;
}

class PerformanceEvidence {
  const PerformanceEvidence(
    this.id,
    this.collaboration,
    this.submissionId,
    this.description,
    this.references,
    this.metrics,
    this.observedAt,
    this.start,
    this.end,
    this.status,
    this.version,
    this.demonstration,
    this.observations, {
    this.source = 'MANUAL',
    this.submittedAt,
    this.reviewedAt,
  });
  final String source;
  final DateTime? submittedAt, reviewedAt;
  final String id, collaboration, description, status;
  final String? submissionId, observations;
  final List<ContentReference> references;
  final Map<String, int> metrics;
  final DateTime observedAt, start, end;
  final int version;
  final bool demonstration;
}

class AttributionMechanism {
  const AttributionMechanism(
    this.id,
    this.kind,
    this.label,
    this.status,
    this.availability,
    this.url,
    this.code,
    this.version,
    this.demonstration,
    this.counts, {
    this.collaborationId,
    this.createdAt,
  });
  final String? collaborationId;
  final DateTime? createdAt;
  bool get available => status == 'ACTIVE' && availability == 'AVAILABLE';
  final String id, kind, label, status, availability;
  final String? url, code;
  final int version;
  final bool demonstration;
  final Map<String, int> counts;
}

class AttributionReport {
  const AttributionReport(
    this.availability,
    this.start,
    this.end,
    this.totals,
    this.demoTotals,
    this.warning,
    this.mechanisms, {
    this.sources = const {},
    this.periodEndBoundary = 'EXCLUSIVE',
  });
  final Map<String, String> sources;
  final String periodEndBoundary;
  final String availability, warning;
  final DateTime start, end;
  final Map<String, int> totals, demoTotals;
  final PagedResult<AttributionMechanism> mechanisms;
}

class AttributionDestination {
  const AttributionDestination(this.id, this.url);
  final String id, url;
}

class AttributionInteraction {
  const AttributionInteraction(
    this.type,
    this.source,
    this.time,
    this.included,
    this.demonstration, {
    this.id,
    this.evidenceId,
    this.evidenceStatus,
    this.recordedAt,
  });
  final String? id, evidenceId, evidenceStatus;
  final DateTime? recordedAt;
  final String type, source;
  final DateTime time;
  final bool included, demonstration;
}

class PublicationBinding {
  const PublicationBinding(this.submissionId, this.url);
  final String submissionId, url;
}

class MetricsRefresh {
  const MetricsRefresh(this.status, this.checkedAt);
  final String status;
  final DateTime checkedAt;
}

class SocialMetricsSource {
  const SocialMetricsSource(this.id, this.username);
  final String id, username;
}

class SubmissionMetricsSource {
  const SubmissionMetricsSource(this.id, this.label, this.postId);
  final String id, label;
  final String? postId;
}

class PerformanceSources {
  const PerformanceSources(this.socials, this.submissions);
  final List<SocialMetricsSource> socials;
  final List<SubmissionMetricsSource> submissions;
}

abstract interface class PerformanceRepository {
  Future<MetricsReport> metrics(String collaboration, int page);
  Future<MetricsRefresh> refresh(
    String collaboration,
    String social,
    String submission,
    String post,
    String requestId,
  );
  Future<PagedResult<MetricsSnapshot>> snapshots(
    String collaboration,
    int page,
  );
  Future<PagedResult<PerformanceEvidence>> evidence(
    String collaboration,
    int page, {
    String? status,
  });
  Future<PerformanceEvidence> evidenceDetail(String id);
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
  );
  Future<PerformanceEvidence> reviewEvidence(
    PerformanceEvidence evidence,
    bool verified,
    String observations,
    String requestId,
  );
  Future<AttributionReport> attribution(
    String collaboration,
    int page, {
    DateTime? start,
    DateTime? end,
  });
  Future<List<AttributionDestination>> destinations();
  Future<AttributionMechanism> createMechanism(
    String collaboration,
    String kind,
    String label,
    String? destination,
    String requestId,
  );
  Future<AttributionMechanism> changeMechanism(
    AttributionMechanism mechanism,
    bool active,
    String requestId,
  );
  Future<void> recordInteraction(
    AttributionMechanism mechanism,
    String type,
    DateTime occurred,
    String evidence,
    String requestId,
  );
  Future<PagedResult<AttributionInteraction>> interactions(
    String mechanism,
    int page, {
    DateTime? start,
    DateTime? end,
  });
}
