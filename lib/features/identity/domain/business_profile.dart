class BusinessProfile {
  const BusinessProfile(
    this.id,
    this.name,
    this.description,
    this.category,
    this.location,
    this.version,
  );
  final String id, name, description, category, location;
  final int version;
}

abstract interface class BusinessProfileRepository {
  Future<BusinessProfile> load();
  Future<BusinessProfile> save(BusinessProfile profile);
}
