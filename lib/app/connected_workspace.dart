import '../core/infrastructure/remote_assets.dart';
import '../core/application/operation_draft.dart';
import '../features/billing/presentation/sandbox_screen.dart';
import '../features/billing/infrastructure/remote_billing.dart';
import '../features/campaign/infrastructure/remote_applicants.dart';
import '../features/collaboration/infrastructure/remote_workspace.dart';
import '../features/collaboration/presentation/workspace_screen.dart';
import '../features/identity/application/manage_business_profile.dart';
import '../features/identity/infrastructure/remote_business_profile.dart';
import '../features/performance/infrastructure/remote_reports.dart';
import '../features/performance/presentation/performance_screen.dart';
import '../features/performance/application/performance_workspace.dart';
import '../features/identity/domain/identity.dart';
import 'dependencies.dart';

class ConnectedWorkspace {
  ConnectedWorkspace(this.dependencies, this.session)
    : _sessionGeneration = dependencies.session.generation,
      collaborations = RemoteCollaborations(dependencies.api, session.token),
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

  late final collaborationDrafts = OperationDrafts(
    () =>
        dependencies.session.generation == _sessionGeneration &&
        dependencies.session.session?.token == session.token &&
        dependencies.session.session?.expiresAt == session.expiresAt,
  );
  late final performanceWorkspace = PerformanceWorkspace(
    performance,
    collaborations,
    dependencies.identity,
    applicants,
    session.token,
    brand: session.account.isBrand,
    isActive: () =>
        dependencies.session.generation == _sessionGeneration &&
        dependencies.session.session?.token == session.token &&
        dependencies.session.session?.expiresAt == session.expiresAt,
    assets: assets,
  );
  RemoteAssets get assets => RemoteAssets(dependencies.api, session.token);
  final int _sessionGeneration;
  final Dependencies dependencies;
  final Session session;
  final RemoteCollaborations collaborations;
  final RemoteBilling billing;
  final RemotePerformance performance;
  final RemoteApplicants applicants;
  final ManageBusinessProfile businessProfile;

  CollaborationWorkspace get collaborationScreen => CollaborationWorkspace(
    collaborations,
    drafts: collaborationDrafts,
    assets: assets,
    brand: session.account.isBrand,
    results: (id) => PerformanceScreen(performanceWorkspace, id),
    compensation: (id) => CompensationScreen(
      dependencies.billingCommands(session),
      id,
      session.account.isBrand,
    ),
  );

  BillingWorkspace billingScreen({
    String? authorization,
    String? subscription,
  }) => BillingWorkspace(
    dependencies.billingCommands(session),
    session.account.isBrand,
    authorizationId: authorization,
    subscriptionId: subscription,
  );
}
