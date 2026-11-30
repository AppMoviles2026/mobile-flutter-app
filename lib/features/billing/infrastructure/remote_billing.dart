import '../../../core/domain/failure.dart';
import '../../../core/infrastructure/api.dart';
import '../application/paypal_links.dart';
import '../domain/sandbox_billing.dart';

class RemoteBilling implements SandboxBillingRepository {
  RemoteBilling(this.api, this.token, this.account);
  final Api api;
  final String token, account;
  Future<Json> _get(String path) async =>
      await api.request(path, token: token) as Json;
  Future<Json> _post(String path, [Json? body]) async =>
      await api.request(path, token: token, method: 'POST', body: body) as Json;
  Future<PagedResult<T>> _page<T>(
    String path,
    int page,
    T Function(Json) map,
  ) async {
    final row = await api.request(
      path,
      token: token,
      query: {'page': '$page', 'size': '10'},
    ) as Json;
    return PagedResult(
      (row['items'] as List).cast<Json>().map(map).toList(),
      row['total'] as int,
      row['page'] as int,
      row['size'] as int,
    );
  }

  BillingAuthorization _authorization(Json row) => BillingAuthorization(
    row['authorizationId'] as String,
    row['status'] as String,
    paypalApproval(row['approvalUrl'] as String?),
    DateTime.parse(row['expiresAt'] as String),
    row['errorCode'] as String?,
    purpose: row['purpose'] as String?,
    methodId: row['methodId'] as String?,
    version: row['version'] as int? ?? 0,
    provider: row['provider'] as String? ?? 'PAYPAL',
    environment: row['environment'] as String? ?? 'SANDBOX',
  );
  Subscription _subscription(Json row) => Subscription(
    row['subscriptionId'] as String?,
    row['planName'] as String?,
    row['status'] as String,
    row['version'] as int,
    row['benefitsActive'] == true,
    (row['benefits'] as List? ?? []).cast<String>(),
    paypalApproval(row['approvalUrl'] as String?),
    DateTime.tryParse(row['paidThrough'] as String? ?? ''),
    row['errorCode'] as String?,
    planId: row['planId'] as String?,
    amount: row['amount']?.toString(),
    currency: row['currency'] as String?,
    providerStatus: row['providerStatus'] as String?,
    methodId: row['methodId'] as String?,
    consentExpiresAt: DateTime.tryParse(
      row['consentExpiresAt'] as String? ?? '',
    ),
    lastCheckedAt: DateTime.tryParse(row['lastCheckedAt'] as String? ?? ''),
    provider: row['provider'] as String? ?? 'PAYPAL',
    environment: row['environment'] as String? ?? 'SANDBOX',
  );
  BillingCompensation _compensation(Json row) => BillingCompensation(
    row['compensationId'] as String,
    row['collaborationId'] as String,
    row['status'] as String,
    row['amount']?.toString() ?? '',
    row['currency'] as String? ?? '',
    row['description'] as String? ?? '',
    row['version'] as int,
    row['paymentApplicable'] == true,
    row['fundedAt'] != null,
    row['wasPaid'] == true,
    row['fundingStatus'] as String?,
    row['payoutStatus'] as String?,
    (row['availableActions'] as List).cast<String>(),
    paypalApproval(row['approvalUrl'] as String?),
    row['unavailableReason'] as String?,
    agreementId: row['agreementId'] as String?,
    type: row['type'] as String?,
    fundedAt: DateTime.tryParse(row['fundedAt'] as String? ?? ''),
    paidAt: DateTime.tryParse(row['paidAt'] as String? ?? ''),
    error: row['errorCode'] as String?,
    eligible: row['eligible'] == true,
    openIncidentCount: row['openIncidentCount'] as int? ?? 0,
    provider: row['provider'] as String? ?? 'PAYPAL',
    environment: row['environment'] as String? ?? 'SANDBOX',
  );
  @override
  Future<PagedResult<BillingMethod>> methods(int page) => _page(
    'user/$account/billing',
    page,
    (row) => BillingMethod(
      row['methodId'] as String,
      row['maskedLabel'] as String? ?? 'PayPal Sandbox',
      row['purpose'] as String,
      row['status'] as String,
      row['version'] as int,
      linkedAt: DateTime.tryParse(row['linkedAt'] as String? ?? ''),
      provider: row['provider'] as String? ?? 'PAYPAL',
      environment: row['environment'] as String? ?? 'SANDBOX',
    ),
  );
  @override
  Future<BillingAuthorization> beginLink(String requestId) async =>
      _authorization(
        await _post('user/$account/billing', {
          'requestId': requestId,
          'client': 'ANDROID',
        }),
      );
  @override
  Future<BillingAuthorization> authorization(String id) async =>
      _authorization(await _get('billing/authorizations/$id'));
  @override
  Future<BillingAuthorization> cancelLink(String id) async =>
      _authorization(await _post('billing/authorizations/$id/cancellation'));
  @override
  Future<void> validateMethod(String id) async {
    await _post('user/$account/billing/validation', {'methodId': id});
  }

  @override
  Future<List<SubscriptionPlan>> plans() async =>
      (await api.request('subscription-plans', token: token) as List)
          .cast<Json>()
          .map(
            (row) => SubscriptionPlan(
              row['planId'] as String,
              row['name'] as String,
              row['description'] as String,
              row['amount'].toString(),
              row['currency'] as String,
              (row['benefits'] as List).cast<String>(),
              row['available'] == true,
              code: row['code'] as String?,
              interval: row['interval'] as String? ?? 'MONTH',
              demonstration: row['demonstration'] == true,
              error: row['errorCode'] as String?,
            ),
          )
          .toList();
  @override
  Future<Subscription> currentSubscription() async =>
      _subscription(await _get('user/$account/subscription'));
  @override
  Future<PagedResult<Subscription>> subscriptions(int page) =>
      _page('user/$account/subscriptions', page, _subscription);
  @override
  Future<Subscription> subscription(String id) async =>
      _subscription(await _get('subscriptions/$id'));
  @override
  Future<Subscription> beginSubscription(
    String plan,
    String method,
    String requestId,
  ) async => _subscription(
    await _post('user/$account/subscription', {
      'requestId': requestId,
      'planId': plan,
      'methodId': method,
      'client': 'ANDROID',
    }),
  );
  @override
  Future<Subscription> refreshSubscription(String id) async =>
      _subscription(await _post('subscriptions/$id/refresh'));
  @override
  Future<Subscription> resumeSubscription(String id, int version) async =>
      _subscription(
        await _post('subscriptions/$id/resume-approval', {
          'expectedVersion': version,
        }),
      );
  @override
  Future<Subscription> cancelSubscription(String id) async =>
      _subscription(await _post('subscriptions/$id/cancellation'));
  @override
  Future<BillingCompensation> compensation(String collaboration) async =>
      _compensation(await _get('collaborations/$collaboration/compensation'));
  @override
  Future<BillingCompensation> beginPayment(
    String collaboration,
    int version,
    String? method,
    String requestId,
  ) async => _compensation(
    await _post('collaborations/$collaboration/payment', {
      'requestId': requestId,
      'methodId': method,
      'expectedVersion': version,
      'client': 'ANDROID',
    }),
  );
  @override
  Future<BillingCompensation> confirmPayment(
    String collaboration,
    int version,
    String requestId,
  ) async => _compensation(
    await _post('collaborations/$collaboration/payment/confirmation', {
      'requestId': requestId,
      'expectedVersion': version,
    }),
  );
  @override
  Future<BillingCompensation> refreshPayment(String collaboration) async =>
      _compensation(
        await _post('collaborations/$collaboration/payment/refresh'),
      );
  @override
  Future<PagedResult<CompensationAudit>> compensationHistory(
    String collaboration,
    int page,
  ) => _page(
    'collaborations/$collaboration/compensation/history',
    page,
    (row) => CompensationAudit(
      row['type'] as String,
      DateTime.parse(row['time'] as String),
      id: row['id'] as String?,
      operationId: row['operationId'] as String?,
      actor: row['actor'] as String?,
    ),
  );
}
