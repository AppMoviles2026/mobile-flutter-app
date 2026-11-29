import '../../../core/domain/failure.dart';
import 'campaign.dart';

class Applicant {
  const Applicant(
    this.proposal,
    this.name,
    this.biography,
    this.niche,
    this.audience,
    this.location,
    this.active,
    this.socialAccounts,
  );
  final Proposal proposal;
  final String name, biography, niche, audience, location;
  final bool active;
  final List<String> socialAccounts;
}

abstract interface class ApplicantRepository {
  Future<PagedResult<Applicant>> list(
    String campaign,
    int page, {
    String? status,
  });
  Future<Applicant> detail(String campaign, String application);
  Future<Applicant> decide(
    String campaign,
    Applicant applicant,
    bool selected,
    String reason,
  );
}
