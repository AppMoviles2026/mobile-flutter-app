import '../../campaign/domain/applicant.dart';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/domain/failure.dart';
import '../application/campaign_workflows.dart';
import '../application/application_workspace.dart';
import '../domain/campaign.dart';

class CampaignViewModel extends ChangeNotifier {
  CampaignViewModel(
    this.campaigns,
    this.applications,
    this.drafts,
    String brandId,
  ) : prepare = PrepareCampaign(campaigns, drafts, brandId, const Uuid().v4),
      manage = ManageApplications(campaigns, applications);

  final CampaignRepository campaigns;
  final ApplicationRepository applications;
  final DraftStore drafts;
  final PrepareCampaign prepare;
  final ManageApplications manage;
  ApplicantRepository? applicants;
  Future<void> Function(String application)? proposeAgreement;

  bool _disposed = false;
  final proposals = <String, ApplicationWorkspace>{};
  bool get active => !_disposed;
  ApplicationWorkspace proposal(String campaignId) => proposals.putIfAbsent(
    campaignId,
    () => ApplicationWorkspace(
      campaignId,
      campaigns,
      applications,
      const Uuid().v4,
    ),
  );

  Future<PagedResult<Campaign>> list(
    bool brand,
    CampaignSearch filters,
    int index,
  ) {
    if (brand) return campaigns.mine(index);
    if (filters.query.length > 200 ||
        filters.category.length > 100 ||
        filters.location.length > 150) {
      return Future.error(const Failure('Revisa la longitud de los filtros.'));
    }
    return campaigns.search(filters, index);
  }

  Future<void> refreshActivity(Future<void> Function() action) async {
    await action();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
