import '../../../core/domain/failure.dart';
import '../domain/business_profile.dart';

class ManageBusinessProfile {
  ManageBusinessProfile(this.repository);
  final BusinessProfileRepository repository;
  Future<BusinessProfile> load() => repository.load();

  Future<BusinessProfile> save(BusinessProfile value) {
    if (value.name.trim().isEmpty ||
        value.name.trim().length > 150 ||
        value.description.trim().length > 2000 ||
        value.category.trim().length > 150 ||
        value.location.trim().length > 150) {
      throw const Failure(
        'Revisa el nombre y la longitud de los datos del negocio.',
      );
    }
    return repository.save(value);
  }
}
