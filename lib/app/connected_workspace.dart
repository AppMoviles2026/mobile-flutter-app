import '../core/infrastructure/remote_assets.dart';
import '../features/billing/presentation/sandbox_screen.dart';
import '../features/billing/infrastructure/remote_billing.dart';
import '../features/campaign/infrastructure/remote_applicants.dart';
import '../features/collaboration/infrastructure/remote_workspace.dart';
import '../features/collaboration/presentation/workspace_screen.dart';
import '../features/identity/application/manage_business_profile.dart';
import '../features/identity/infrastructure/remote_business_profile.dart';
import '../features/performance/infrastructure/remote_reports.dart';
import '../features/performance/presentation/performance_screen.dart';
import '../features/identity/domain/identity.dart';
import 'dependencies.dart';

class ConnectedWorkspace {
  ConnectedWorkspace(this.dependencies, this.session)
    : collaborations = RemoteCollaborations(dependencies.api, session.token),
      billing = RemoteBilling(
        dependencies.api,
        session.token,
        session.account.id,
      ),
      performance = RemotePerformance(dependencies.api, session.token),
      applicants = RemoteApplicants(dependencies.api, session.token),
      businessProfile = ManageBusinessProfile(
        RemoteBusinessProfile(dependencies.api, session.token),
      );

  RemoteAssets get assets => RemoteAssets(dependencies.api, session.token);
  final Dependencies dependencies;
  final Session session;
  final RemoteCollaborations collaborations;
  final RemoteBilling billing;
  final RemotePerformance performance;
  final RemoteApplicants applicants;
  final ManageBusinessProfile businessProfile;

  CollaborationWorkspace get collaborationScreen => CollaborationWorkspace(
    collaborations,
    assets: assets,
    brand: session.account.isBrand,
    results: (id) => PerformanceScreen(
      performance,
      id,
      session.account.isBrand,
      assets: assets,
    ),
    compensation: (id) =>
        CompensationScreen(billing, id, session.account.isBrand),
  );

  BillingWorkspace billingScreen({
    String? authorization,
    String? subscription,
  }) => BillingWorkspace(
    billing,
    dependencies.storage,
    session.account.id,
    session.account.isBrand,
    authorizationId: authorization,
    subscriptionId: subscription,
  );
}
