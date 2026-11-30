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
    this.socialAccounts, {
    this.creatorId,
    this.linkedSocials = const [],
  });
  final String? creatorId;
  final List<ApplicantSocialAccount> linkedSocials;
  final Proposal proposal;
  final String name, biography, niche, audience, location;
  final bool active;
  final List<String> socialAccounts;
}

class ApplicantSocialAccount {
  const ApplicantSocialAccount(this.id, this.platform, this.username);
  final String id, platform, username;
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
