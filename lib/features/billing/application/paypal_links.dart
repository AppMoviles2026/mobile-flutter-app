import '../../../core/domain/failure.dart';

Uri? paypalApproval(String? raw) {
  if (raw == null) return null;
  final url = Uri.tryParse(raw);
  if (url == null ||
      url.scheme != 'https' ||
      !['sandbox.paypal.com', 'www.sandbox.paypal.com'].contains(url.host) ||
      url.userInfo.isNotEmpty ||
      url.hasFragment ||
      url.hasPort) {
    throw const Failure('El enlace de aprobación de PayPal es inválido.');
  }
  return url;
}

class PayPalReturn {
  const PayPalReturn(this.host, this.id);
  final String host, id;
}

PayPalReturn? paypalReturn(Uri uri) {
  const names = {
    'billing-return': 'authorizationId',
    'subscription-return': 'subscriptionId',
    'compensation-return': 'collaborationId',
  };
  final field = names[uri.host];
  if (uri.scheme != 'collabpro' ||
      field == null ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort ||
      uri.hasFragment ||
      uri.path.isNotEmpty ||
      uri.toString().length > 4000) {
    return null;
  }
  final params = uri.queryParametersAll;
  if (params.entries.any(
    (entry) =>
        ![field, 'status', 'cancelled'].contains(entry.key) ||
        entry.value.length != 1,
  )) {
    return null;
  }
  final id = uri.queryParameters[field];
  if (id == null ||
      !RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      ).hasMatch(id)) {
    return null;
  }
  return PayPalReturn(uri.host, id);
}
