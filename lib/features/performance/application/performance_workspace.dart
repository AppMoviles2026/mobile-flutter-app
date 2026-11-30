import '../../../core/domain/failure.dart';
import '../../../core/domain/private_asset.dart';
import '../../../core/application/operation_draft.dart';
import '../../campaign/domain/applicant.dart';
import '../../collaboration/domain/workspace.dart';
import '../../identity/domain/identity.dart';
import '../domain/reports.dart';
import 'performance_inputs.dart';

class PerformanceWorkspace {
  PerformanceWorkspace(
    this.repository,
    this.collaborations,
    this.identity,
    this.applicants,
    this.token, {
    required this.brand,
    required this.isActive,
    this.assets,
  });
  final PerformanceRepository repository;
  final CollaborationRepository collaborations;
  final IdentityRepository identity;
  final ApplicantRepository applicants;
  final PrivateAssetRepository? assets;
  final String token;
  final bool brand;
  final bool Function() isActive;
  late final drafts = OperationDrafts(isActive);
  final _authorizedRequests = <String>{};

  void current() {
    if (!isActive()) {
      throw const Failure('La sesión cambió.', code: 'SESSION_CHANGED');
    }
  }

  Future<CollaborationRecord> access(String collaboration) async {
    current();
    final record = await collaborations.collaboration(collaboration);
    current();
    if (record.id != collaboration) {
      throw const Failure('La colaboración no corresponde a esta vista.');
    }
    return record;
  }

  Future<void> write(
    String collaboration,
    String request,
    Future<void> Function() action, {
    bool? asBrand,
  }) async {
    current();
    if (asBrand != null && brand != asBrand) {
      throw const Failure('Tu cuenta no permite esta operación.');
    }
    // Replaying an uncertain command must keep its original payload even if
    // the collaboration changed after the server accepted that command.
    if (!_authorizedRequests.contains(request)) {
      final record = await access(collaboration);
      if (record.status == 'CANCELLED') {
        throw const Failure('La colaboración solo permite consultas.');
      }
      _authorizedRequests.add(request);
    }
    current();
    await action();
    current();
  }

  Future<PerformanceSources> sources(
    String collaboration, {
    required bool automatic,
  }) async {
    final record = await access(collaboration);
    final submissions = <SubmissionMetricsSource>[];
    for (var page = 0; ; page++) {
      final result = await collaborations.deliveries(collaboration, page);
      current();
      for (final delivery in result.items.where(
        (item) => item.status != 'REJECTED',
      )) {
        submissions.add(
          SubmissionMetricsSource(
            delivery.submissionId,
            'Pieza ${delivery.pieceNumber} · versión ${delivery.revision} · ${delivery.submittedAt.toLocal()}',
            PerformanceInputs.videoId(delivery.content.content.url),
          ),
        );
      }
      if (!result.hasNext || result.items.isEmpty) break;
    }
    final socials = <SocialMetricsSource>[];
    if (automatic) {
      if (brand) {
        final terms = record.terms;
        if (terms.campaignId == null ||
            terms.applicationId == null ||
            terms.creatorId == null) {
          throw const Failure(
            'No se pudo identificar al creador de esta colaboración.',
          );
        }
        final applicant = await applicants.detail(
          terms.campaignId!,
          terms.applicationId!,
        );
        current();
        if (applicant.active && applicant.creatorId == terms.creatorId) {
          socials.addAll(
            applicant.linkedSocials
                .where((s) => s.platform.toLowerCase() == 'tiktok')
                .map((s) => SocialMetricsSource(s.id, s.username)),
          );
        }
      } else {
        final accounts = await identity.socialAccounts(token);
        current();
        socials.addAll(
          accounts
              .where(
                (s) =>
                    s.id != null &&
                    s.status == 'ACTIVE' &&
                    s.platform.toLowerCase() == 'tiktok',
              )
              .map((s) => SocialMetricsSource(s.id!, s.username)),
        );
      }
    }
    return PerformanceSources(socials, submissions);
  }

  Future<List<PerformanceEvidence>> supportingEvidence(
    String collaboration,
    AttributionMechanism mechanism,
  ) async {
    final result = <PerformanceEvidence>[];
    for (var page = 0; ; page++) {
      current();
      final data = await repository.evidence(collaboration, page);
      current();
      result.addAll(
        data.items.where(
          (e) =>
              e.status != 'REJECTED' &&
              e.demonstration == mechanism.demonstration,
        ),
      );
      if (!data.hasNext || data.items.isEmpty) return result;
    }
  }
}
