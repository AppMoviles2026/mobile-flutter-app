import '../../../core/domain/failure.dart';

class BillingMethod {
  const BillingMethod(
    this.id,
    this.label,
    this.purpose,
    this.status,
    this.version,
  );
  final String id, label, purpose, status;
  final int version;
}

class BillingAuthorization {
  const BillingAuthorization(
    this.id,
    this.status,
    this.url,
    this.expiresAt,
    this.error,
  );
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
    this.available,
  );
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
    this.error,
  );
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
    this.reason,
  );
  final String id, collaboration, status, amount, currency, description;
  final int version;
  final bool paymentApplicable, funded, paid;
  final String? fundingStatus, payoutStatus, reason;
  final List<String> actions;
  final Uri? url;
}

class CompensationAudit {
  const CompensationAudit(this.type, this.time);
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
    BillingCompensation compensation,
    String? method,
    String requestId,
  );
  Future<BillingCompensation> confirmPayment(
    BillingCompensation compensation,
    String requestId,
  );
  Future<BillingCompensation> refreshPayment(String collaboration);
  Future<PagedResult<CompensationAudit>> compensationHistory(
    String collaboration,
    int page,
  );
}
