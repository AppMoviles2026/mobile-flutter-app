import '../../../core/domain/failure.dart';
import '../domain/identity.dart';

class ManageProfile {
  ManageProfile(this.repository, this.token);
  final IdentityRepository repository;
  final String token;

  Future<CreatorProfile> load() => repository.creatorProfile(token);

  Future<CreatorProfile> save(CreatorProfile profile) {
    if (profile.name.isEmpty ||
        profile.name.length > 150 ||
        profile.biography.length > 2000 ||
        profile.audience.length > 2000 ||
        profile.niche.length > 150 ||
        profile.location.length > 150) {
      throw const Failure(
        'Revisa el nombre y la longitud de los campos del perfil.',
      );
    }
    return repository.saveProfile(token, profile);
  }
}
