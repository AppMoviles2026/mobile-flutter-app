import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../core/infrastructure/api.dart';
import '../core/infrastructure/secure_store.dart';
import '../features/billing/infrastructure/preview_billing.dart';
import '../features/campaign/infrastructure/remote_campaigns.dart';
import '../features/campaign/infrastructure/secure_drafts.dart';
import '../features/campaign/presentation/campaign_view_model.dart';
import '../features/collaboration/infrastructure/preview_collaboration.dart';
import '../features/identity/application/authentication.dart';
import '../features/identity/domain/identity.dart';
import '../features/identity/infrastructure/remote_identity.dart';
import '../features/identity/presentation/profile_screens.dart';
import '../features/identity/presentation/session_view_model.dart';
import '../features/performance/infrastructure/preview_results.dart';

class Dependencies {
  Dependencies({http.Client? client}) : client = client ?? http.Client() {
    final fallback = !kDebugMode
        ? 'https://unconfigured.invalid/api/v1/'
        : kIsWeb
        ? Uri.base.resolve('/api/v1/').toString()
        : 'http://40.75.23.68:8081/api/v1/';
    const configured = String.fromEnvironment('API_BASE_URL');
    api = Api(
      Uri.parse(configured.isEmpty ? fallback : configured),
      this.client,
    );
    identity = RemoteIdentity(api);
    session = SessionViewModel(Authentication(identity, storage));
  }

  final http.Client client;
  final storage = const SecureStore(FlutterSecureStorage());
  late final Api api;
  late final RemoteIdentity identity;
  late final SessionViewModel session;

  final collaboration = const PreviewCollaboration();
  final billing = const PreviewBilling();
  final results = const PreviewResults();

  CampaignViewModel campaigns(Session session) {
    final remote = RemoteCampaigns(api, session.token);
    return CampaignViewModel(
      remote,
      remote,
      SecureDrafts(storage, session.account.id),
      session.account.profileId,
    );
  }

  SocialViewModel social(Session session) =>
      SocialViewModel(identity, session.token);

  void dispose() {
    session.dispose();
    client.close();
  }
}
