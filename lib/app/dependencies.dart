import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../core/infrastructure/api.dart';
import '../core/domain/failure.dart';
import '../features/billing/application/billing_commands.dart';
import '../features/billing/infrastructure/remote_billing.dart';
import '../core/infrastructure/secure_store.dart';
import '../core/infrastructure/session_client.dart';

import '../features/campaign/infrastructure/remote_campaigns.dart';
import '../features/campaign/infrastructure/secure_drafts.dart';
import '../features/campaign/presentation/campaign_view_model.dart';

import '../features/identity/application/authentication.dart';
import '../features/identity/domain/identity.dart';
import '../features/identity/infrastructure/remote_identity.dart';
import '../features/identity/presentation/profile_screens.dart';
import '../features/identity/presentation/session_view_model.dart';

class Dependencies {
  Dependencies({http.Client? client}) {
    this.client = SessionClient(
      client ?? http.Client(),
      generation: () => session.generation,
      acceptsToken: (token) => session.acceptsToken(token),
      invalidate: (token) => session.invalidateIfCurrent(token),
    );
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

  late final http.Client client;
  final storage = const SecureStore(FlutterSecureStorage());
  late final Api api;
  late final RemoteIdentity identity;
  late final SessionViewModel session;

  CampaignViewModel campaigns(Session session) {
    final remote = RemoteCampaigns(api, session.token);
    return CampaignViewModel(
      remote,
      remote,
      SecureDrafts(storage, session.account.id),
      session.account.profileId,
    );
  }

  SocialViewModel social(Session session) => SocialViewModel(
    identity,
    session.token,
    isActive: () => this.session.acceptsToken(session.token),
  );

  BillingCommands? _billingCommands;
  int? _billingGeneration;
  BillingCommands billingCommands(Session owner) {
    final generation = session.generation;
    if (session.session?.token != owner.token ||
        session.session?.account.id != owner.account.id ||
        session.session?.expiresAt != owner.expiresAt) {
      throw const Failure('La sesión cambió.', code: 'SESSION_CHANGED');
    }
    if (_billingCommands != null && _billingGeneration == generation) {
      return _billingCommands!;
    }
    _billingGeneration = generation;
    return _billingCommands = BillingCommands(
      RemoteBilling(api, owner.token, owner.account.id),
      storage,
      owner.account.id,
      owner.expiresAt,
      brand: owner.account.isBrand,
      isActive: () =>
          session.generation == generation &&
          session.session?.token == owner.token &&
          session.session?.expiresAt == owner.expiresAt,
    );
  }

  void dispose() {
    session.dispose();
    client.close();
  }
}
