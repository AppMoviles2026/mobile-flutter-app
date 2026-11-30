import '../../../core/domain/failure.dart';

class BillingMethod {
  const BillingMethod(
    this.id,
    this.label,
    this.purpose,
    this.status,
    this.version, {
    this.provider = 'PAYPAL',
    this.environment = 'SANDBOX',
    this.linkedAt,
  });
  final String provider, environment;
  final DateTime? linkedAt;
  final String id, label, purpose, status;
  final int version;
}

class BillingAuthorization {
  const BillingAuthorization(
    this.id,
    this.status,
    this.url,
    this.expiresAt,
    this.error, {
    this.purpose,
    this.methodId,
    this.version = 0,
    this.provider = 'PAYPAL',
    this.environment = 'SANDBOX',
  });
  final String? purpose, methodId;
  final int version;
  final String provider, environment;
  final String id, status;
  final Uri? url;
  final DateTime expiresAt;
  final String? error;
  bool get terminal =>
      ['LINKED', 'CANCELLED', 'FAILED', 'EXPIRED'].contains(status);
}

class SubscriptionPlan {
  const SubscriptionPlan(
    this.id,
    this.name,
    this.description,
    this.amount,
    this.currency,
    this.benefits,
    this.available, {
    this.code,
    this.interval = 'MONTH',
    this.demonstration = false,
    this.error,
  });
  final String? code, error;
  final String interval;
  final bool demonstration;
  final String id, name, description, amount, currency;
  final List<String> benefits;
  final bool available;
}

class Subscription {
  const Subscription(
    this.id,
    this.planName,
    this.status,
    this.version,
    this.benefitsActive,
    this.benefits,
    this.url,
    this.paidThrough,
    this.error, {
    this.planId,
    this.amount,
    this.currency,
    this.providerStatus,
    this.methodId,
    this.consentExpiresAt,
    this.lastCheckedAt,
    this.provider = 'PAYPAL',
    this.environment = 'SANDBOX',
  });
  final String? planId, amount, currency, providerStatus, methodId;
  final String provider, environment;
  final DateTime? consentExpiresAt, lastCheckedAt;
  final String? id, planName, error;
  final String status;
  final int version;
  final bool benefitsActive;
  final List<String> benefits;
  final Uri? url;
  final DateTime? paidThrough;
  bool get canStart =>
      ['NONE', 'CANCELLED', 'EXPIRED', 'FAILED'].contains(status);
}

class BillingCompensation {
  const BillingCompensation(
    this.id,
    this.collaboration,
    this.status,
    this.amount,
    this.currency,
    this.description,
    this.version,
    this.paymentApplicable,
    this.funded,
    this.paid,
    this.fundingStatus,
    this.payoutStatus,
    this.actions,
    this.url,
    this.reason, {
    this.agreementId,
    this.type,
    this.fundedAt,
    this.paidAt,
    this.error,
    this.eligible = true,
    this.openIncidentCount = 0,
    this.provider = 'PAYPAL',
    this.environment = 'SANDBOX',
  });
  final String? agreementId, type, error;
  final DateTime? fundedAt, paidAt;
  final bool eligible;
  final int openIncidentCount;
  final String provider, environment;
  final String id, collaboration, status, amount, currency, description;
  final int version;
  final bool paymentApplicable, funded, paid;
  final String? fundingStatus, payoutStatus, reason;
  final List<String> actions;
  final Uri? url;
  bool get canPay =>
      paymentApplicable &&
      eligible &&
      !paid &&
      openIncidentCount == 0 &&
      reason == null;
}

class CompensationAudit {
  const CompensationAudit(
    this.type,
    this.time, {
    this.id,
    this.operationId,
    this.actor,
  });
  final String? id, operationId, actor;
  final String type;
  final DateTime time;
}

abstract interface class SandboxBillingRepository {
  Future<PagedResult<BillingMethod>> methods(int page);
  Future<BillingAuthorization> beginLink(String requestId);
  Future<BillingAuthorization> authorization(String id);
  Future<BillingAuthorization> cancelLink(String id);
  Future<void> validateMethod(String id);
  Future<List<SubscriptionPlan>> plans();
  Future<Subscription> currentSubscription();
  Future<PagedResult<Subscription>> subscriptions(int page);
  Future<Subscription> subscription(String id);
  Future<Subscription> beginSubscription(
    String plan,
    String method,
    String requestId,
  );
  Future<Subscription> refreshSubscription(String id);
  Future<Subscription> resumeSubscription(String id, int version);
  Future<Subscription> cancelSubscription(String id);
  Future<BillingCompensation> compensation(String collaboration);
  Future<BillingCompensation> beginPayment(
    String collaboration,
    int version,
    String? method,
    String requestId,
  );
  Future<BillingCompensation> confirmPayment(
    String collaboration,
    int version,
    String requestId,
  );
  Future<BillingCompensation> refreshPayment(String collaboration);
  Future<PagedResult<CompensationAudit>> compensationHistory(
    String collaboration,
    int page,
  );
}
