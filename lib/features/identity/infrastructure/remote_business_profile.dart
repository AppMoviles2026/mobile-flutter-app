import '../../../core/infrastructure/api.dart';
import '../domain/business_profile.dart';

class RemoteBusinessProfile implements BusinessProfileRepository {
  RemoteBusinessProfile(this.api, this.token);
  final Api api;
  final String token;

  BusinessProfile _map(Json row) => BusinessProfile(
    row['profileId'] as String,
    row['businessName'] as String,
    row['description'] as String? ?? '',
    row['category'] as String? ?? '',
    row['location'] as String? ?? '',
    row['version'] as int,
  );

  @override
  Future<BusinessProfile> load() async =>
      _map(await api.request('profiles/me/brand', token: token) as Json);

  @override
  Future<BusinessProfile> save(BusinessProfile profile) async => _map(
    await api.request(
      'profiles/me/brand',
      token: token,
      method: 'PUT',
      body: {
        'businessName': profile.name.trim(),
        'description': profile.description.trim(),
        'category': profile.category.trim(),
        'location': profile.location.trim(),
        'expectedVersion': profile.version,
      },
    ) as Json,
  );
}
