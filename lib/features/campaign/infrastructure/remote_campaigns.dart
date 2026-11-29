import '../../../core/domain/failure.dart';
import '../../../core/infrastructure/api.dart';
import '../domain/campaign.dart';
import 'campaign_codec.dart';

class RemoteCampaigns implements CampaignRepository, ApplicationRepository {
  RemoteCampaigns(this.api, this.token);
  final Api api;
  final String token;

  Future<PagedResult<T>> _page<T>(
    String path,
    int page,
    int size,
    T Function(Json) map, [
    Map<String, String> filters = const {},
  ]) async {
    final data = await api.request(
      path,
      token: token,
      query: {'page': '$page', 'size': '$size', ...filters},
    ) as Json;
    return PagedResult(
      (data['items'] as List).cast<Json>().map(map).toList(),
      data['total'] as int,
      data['page'] as int,
      data['size'] as int,
    );
  }

  Future<Campaign> _campaign(
    String path, {
    String method = 'GET',
    Json? body,
    String? key,
  }) async => CampaignCodec.campaign(
    await api.request(
      path,
      token: token,
      method: method,
      body: body,
      idempotencyKey: key,
    ) as Json,
  );

  Future<Proposal> _proposal(
    String path, {
    String method = 'GET',
    Json? body,
    String? key,
  }) async => CampaignCodec.proposal(
    await api.request(
      path,
      token: token,
      method: method,
      body: body,
      idempotencyKey: key,
    ) as Json,
  );

  String _campaignPath(String id) => 'campaigns/${Uri.encodeComponent(id)}';
  String _applicationPath(String id) =>
      'applications/${Uri.encodeComponent(id)}';

  @override
  Future<PagedResult<Campaign>> mine(int page, {int size = 10}) =>
      _page('campaigns/mine', page, size, CampaignCodec.campaign);

  @override
  Future<PagedResult<Campaign>> published(int page, {int size = 10}) =>
      _page('campaigns/published', page, size, CampaignCodec.campaign);

  @override
  Future<PagedResult<Campaign>> search(
    CampaignSearch filters,
    int page, {
    int size = 10,
  }) => _page('campaigns', page, size, CampaignCodec.campaign, {
    if (filters.query.isNotEmpty) 'q': filters.query,
    if (filters.category.isNotEmpty) 'category': filters.category,
    if (filters.location.isNotEmpty) 'location': filters.location,
    if (filters.compensation != null)
      'compensationType': filters.compensation!.name.toUpperCase(),
  });

  @override
  Future<Campaign> details(String id) => _campaign(_campaignPath(id));

  @override
  Future<Campaign> create(CampaignBasics basics, String key) => _campaign(
    'campaigns',
    method: 'POST',
    body: CampaignCodec.basicsBody(basics),
    key: key,
  );

  @override
  Future<Campaign> saveConditions(
    String id,
    CampaignConditions conditions, {
    int? expectedVersion,
  }) => _campaign(
    '${_campaignPath(id)}/conditions',
    method: 'PUT',
    body: {
      ...CampaignCodec.conditionsBody(conditions),
      "expectedVersion": ?expectedVersion,
    },
  );

  @override
  Future<Campaign> updateDraft(String id, CampaignBasics basics, int version) =>
      _campaign(
        _campaignPath(id),
        method: 'PATCH',
        body: {
          ...CampaignCodec.basicsBody(basics),
          'description': basics.description,
          'location': basics.location,
          'expectedVersion': version,
        },
      );
  @override
  Future<Campaign> publish(String id) =>
      _campaign('${_campaignPath(id)}/publication', method: 'POST');

  @override
  Future<void> discard(String id) async =>
      api.request(_campaignPath(id), token: token, method: 'DELETE');

  @override
  Future<Campaign> close(String id) =>
      _campaign('${_campaignPath(id)}/closure', method: 'POST');

  @override
  Future<PagedResult<Proposal>> applications(int page, {int size = 10}) =>
      _page('applications/mine', page, size, CampaignCodec.proposal);

  @override
  Future<Proposal> application(String id) => _proposal(_applicationPath(id));

  @override
  Future<Proposal> submit(
    String campaignId,
    String message,
    Set<String> confirmed,
    String key,
  ) => _proposal(
    '${_campaignPath(campaignId)}/applications',
    method: 'POST',
    key: key,
    body: {'message': message, 'confirmedRequirementIds': confirmed.toList()},
  );

  @override
  Future<Proposal> update(String id, String message, int version) => _proposal(
    _applicationPath(id),
    method: 'PUT',
    body: {'message': message, 'expectedVersion': version},
  );

  @override
  Future<Proposal> cancel(String id, int version) => _proposal(
    '${_applicationPath(id)}/cancellation',
    method: 'POST',
    body: {'expectedVersion': version},
  );
}
