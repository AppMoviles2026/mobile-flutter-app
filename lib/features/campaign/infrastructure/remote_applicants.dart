import '../../../core/domain/failure.dart';
import '../../../core/infrastructure/api.dart';
import '../domain/applicant.dart';
import 'campaign_codec.dart';

class RemoteApplicants implements ApplicantRepository {
  RemoteApplicants(this.api, this.token);
  final Api api;
  final String token;
  String _path(String campaign) =>
      'campaigns/${Uri.encodeComponent(campaign)}/applications';

  Applicant _map(Json row) {
    final creator = row['creator'] as Json;
    return Applicant(
      CampaignCodec.proposal(row['application'] as Json),
      creator['name'] as String,
      creator['biography'] as String? ?? '',
      creator['niche'] as String? ?? '',
      creator['audienceDescription'] as String? ?? '',
      creator['location'] as String? ?? '',
      creator['active'] == true,
      (creator['socialAccounts'] as List? ?? [])
          .cast<Json>()
          .map((social) => '${social['platform']} · ${social['username']}')
          .toList(),
      creatorId: creator['id'] as String?,
      linkedSocials: (creator['socialAccounts'] as List? ?? [])
          .cast<Json>()
          .map(
            (s) => ApplicantSocialAccount(
              s['id'] as String,
              s['platform'] as String,
              s['username'] as String? ?? '',
            ),
          )
          .toList(),
    );
  }

  @override
  Future<PagedResult<Applicant>> list(
    String campaign,
    int page, {
    String? status,
  }) async {
    final row = await api.request(
      _path(campaign),
      token: token,
      query: {'page': '$page', 'size': '10', 'status': ?status},
    ) as Json;
    return PagedResult(
      (row['items'] as List).cast<Json>().map(_map).toList(),
      row['total'] as int,
      row['page'] as int,
      row['size'] as int,
    );
  }

  @override
  Future<Applicant> detail(String campaign, String application) async => _map(
    await api.request(
      '${_path(campaign)}/${Uri.encodeComponent(application)}',
      token: token,
    ) as Json,
  );

  @override
  Future<Applicant> decide(
    String campaign,
    Applicant applicant,
    bool selected,
    String reason,
  ) async {
    if (!applicant.proposal.editable || reason.length > 2000) {
      throw const Failure('Revisa el estado de la postulación y el motivo.');
    }
    return _map(
      await api.request(
        '${_path(campaign)}/${applicant.proposal.id}/decision',
        token: token,
        method: 'POST',
        body: {
          'decision': selected ? 'SELECTED' : 'REJECTED',
          'reason': reason.trim().isEmpty ? null : reason.trim(),
          'expectedVersion': applicant.proposal.version,
        },
      ) as Json,
    );
  }
}
