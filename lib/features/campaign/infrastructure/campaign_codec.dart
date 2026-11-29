import '../../../core/infrastructure/api.dart';
import '../domain/campaign.dart';

class CampaignCodec {
  static const rules = {
    RequirementRule.manualConfirmation: 'MANUAL_CONFIRMATION',
    RequirementRule.nicheEquals: 'NICHE_EQUALS',
    RequirementRule.locationEquals: 'LOCATION_EQUALS',
    RequirementRule.authorizedPlatform: 'AUTHORIZED_PLATFORM',
  };

  static Json basicsBody(CampaignBasics value) => {
    'title': value.title,
    'objective': value.objective,
    'description': value.description.isEmpty ? null : value.description,
    'category': value.category,
    'targetAudience': value.audience,
    'location': value.location.isEmpty ? null : value.location,
  };

  static CampaignBasics basics(Json row) => CampaignBasics(
    row['title'] as String,
    row['objective'] as String? ?? '',
    row['description'] as String? ?? '',
    row['category'] as String,
    row['targetAudience'] as String? ?? '',
    row['location'] as String? ?? '',
  );

  static Json conditionsBody(CampaignConditions value) => {
    'requirements': value.requirements
        .map(
          (r) => {
            'description': r.description,
            'mandatory': r.mandatory,
            'ruleType': rules[r.rule],
            'expectedValue': r.expected,
          },
        )
        .toList(),
    'deliverables': value.deliverables
        .map(
          (d) => {
            'contentType': d.type,
            'description': d.description,
            'quantity': d.quantity,
            'deadline': d.deadline.toUtc().toIso8601String(),
          },
        )
        .toList(),
    'applicationDeadline': value.deadline.toUtc().toIso8601String(),
    'compensation': {
      'type': value.compensation.type.name.toUpperCase(),
      'amount': value.compensation.amount,
      'currency': value.compensation.currency,
      'description': value.compensation.description,
    },
  };

  static Compensation? compensation(Json? row) => row == null
      ? null
      : Compensation(
          CompensationType.values.byName((row['type'] as String).toLowerCase()),
          row['description'] as String? ?? '',
          amount: num.tryParse(row['amount']?.toString() ?? ''),
          currency: row['currency'] as String?,
        );

  static List<Requirement> requirements(List? rows) => (rows ?? const [])
      .cast<Json>()
      .map(
        (r) => Requirement(
          r['description'] as String,
          r['mandatory'] as bool,
          rules.entries
              .singleWhere((entry) => entry.value == r['ruleType'])
              .key,
          id: r['id'] as String?,
          expected: r['expectedValue'] as String?,
        ),
      )
      .toList();

  static List<Deliverable> deliverables(List? rows) => (rows ?? const [])
      .cast<Json>()
      .map(
        (d) => Deliverable(
          d['contentType'] as String,
          d['description'] as String,
          d['quantity'] as int,
          DateTime.parse(d['deadline'] as String),
        ),
      )
      .toList();

  static CampaignConditions conditions(Json row) => CampaignConditions(
    requirements(row['requirements'] as List),
    deliverables(row['deliverables'] as List),
    DateTime.parse(row['applicationDeadline'] as String),
    compensation(row['compensation'] as Json)!,
  );

  static Campaign campaign(Json row) => Campaign(
    id: row['id'] as String,
    brandId: row['brandId'] as String,
    version: row['version'] as int?,
    brandName: row['brandName'] as String? ?? '',
    basics: basics(row),
    status: CampaignStatus.values.byName(
      (row['status'] as String).toLowerCase(),
    ),
    acceptsApplications: row['acceptsApplications'] == true,
    deadline: DateTime.tryParse(row['applicationDeadline'] as String? ?? ''),
    compensation: compensation(row['compensation'] as Json?),
    requirements: requirements(row['requirements'] as List?),
    deliverables: deliverables(row['deliverables'] as List?),
  );

  static Proposal proposal(Json row) => Proposal(
    id: row['id'] as String,
    campaignId: row['campaignId'] as String,
    title: row['campaignTitle'] as String,
    brand: row['brandName'] as String,
    message: row['message'] as String,
    status: ApplicationStatus.values.byName(
      (row['status'] as String).toLowerCase(),
    ),
    submittedAt: DateTime.parse(row['submittedAt'] as String),
    confirmed: (row['confirmedRequirementIds'] as List).cast<String>().toSet(),
    version: row['version'] as int,
    decidedAt: DateTime.tryParse(row['decidedAt'] as String? ?? ''),
    decisionReason: row['decisionReason'] as String?,
  );
}
