import '../../../core/domain/failure.dart';
import '../../../core/infrastructure/api.dart';
import '../domain/identity.dart';

class RemoteIdentity implements IdentityRepository {
  RemoteIdentity(this.api);
  final Api api;

  Account _account(Json json) => Account(
    json['accountId'] as String,
    json['profileId'] as String,
    json['name'] as String,
    switch (json['accountType']) {
      'BRAND' => AccountType.brand,
      'CREATOR' => AccountType.creator,
      _ => throw const Failure('Tipo de cuenta desconocido.'),
    },
    json['status'] as String,
  );

  CreatorProfile _profile(Json json) => CreatorProfile(
    name: json['displayName'] as String,
    biography: json['biography'] as String? ?? '',
    niche: json['niche'] as String? ?? '',
    audience: json['audienceDescription'] as String? ?? '',
    location: json['location'] as String? ?? '',
  );

  @override
  Future<Session> signIn(String email, String password) async {
    final data = await api.request(
      'auth/sessions',
      method: 'POST',
      body: {'email': email, 'password': password},
    ) as Json;
    final token = data['accessToken'] as String;
    final expires = DateTime.parse(data['expiresAt'] as String);
    if (data['tokenType'] != 'Bearer' ||
        token.isEmpty ||
        !expires.isAfter(DateTime.now())) {
      throw const Failure('El servidor devolvió una sesión inválida.');
    }
    return Session(_account(data['account'] as Json), token, expires);
  }

  @override
  Future<void> register(
    AccountType type,
    String name,
    String email,
    String password,
  ) async {
    final brand = type == AccountType.brand;
    await api.request(
      brand ? 'auth/brands' : 'auth/creators',
      method: 'POST',
      body: {
        brand ? 'businessName' : 'displayName': name,
        'email': email,
        'password': password,
      },
    );
  }

  @override
  Future<String> recover(String email) async {
    final data = await api.request(
      'auth/recovery-requests',
      method: 'POST',
      body: {'email': email},
    ) as Json;
    return data['message'] as String? ??
        'Si la cuenta existe, recibirás instrucciones por correo.';
  }

  @override
  Future<void> reset(String token, String password) async {
    await api.request(
      'auth/password-resets',
      method: 'POST',
      body: {'token': token, 'newPassword': password},
    );
  }

  @override
  Future<Account> account(String token) async =>
      _account(await api.request('accounts/me', token: token) as Json);

  @override
  Future<CreatorProfile> creatorProfile(String token) async =>
      _profile(await api.request('profiles/me/creator', token: token) as Json);

  @override
  Future<CreatorProfile> saveProfile(
    String token,
    CreatorProfile profile,
  ) async => _profile(
    await api.request(
      'profiles/me/creator',
      token: token,
      method: 'PUT',
      body: {
        'displayName': profile.name,
        'biography': profile.biography,
        'niche': profile.niche,
        'audienceDescription': profile.audience,
        'location': profile.location,
      },
    ) as Json,
  );

  @override
  Future<List<SocialAccount>> socialAccounts(String token) async {
    final data = await api.request('social-accounts/me', token: token) as List;
    return data
        .cast<Json>()
        .map(
          (row) => SocialAccount(
            row['platform'] as String,
            row['username'] as String? ?? '',
            row['status'] as String,
            id: row['id'] as String?,
          ),
        )
        .toList();
  }

  @override
  Future<SocialAuthorization> authorize(
    String token,
    SocialPlatform platform,
  ) async {
    final data = await api.request(
      'social-accounts/${platform.name.toUpperCase()}/authorizations',
      token: token,
      method: 'POST',
      query: {'client': 'ANDROID'},
    ) as Json;
    final url = Uri.parse(data['authorizationUrl'] as String);
    if (url.scheme != 'https' ||
        url.host != platform.host ||
        url.userInfo.isNotEmpty ||
        url.port != 443 ||
        url.hasFragment) {
      throw const Failure(
        'El enlace de autorización no corresponde al proveedor.',
      );
    }
    return SocialAuthorization(data['authorizationId'] as String, url);
  }

  @override
  Future<SocialAuthorizationResult> authorizationStatus(
    String token,
    String id,
  ) async {
    final data = await api.request(
      'social-accounts/authorizations/${Uri.encodeComponent(id)}',
      token: token,
    ) as Json;
    if (data['authorizationId'] != id) {
      throw const Failure('El intento de autorización es inválido.');
    }
    final status = data['status'] as String;
    if (![
      'PENDING',
      'SUCCEEDED',
      'FAILED',
      'EXPIRED',
      'CANCELLED',
      'REJECTED',
    ].contains(status)) {
      throw const Failure('El estado de autorización es inválido.');
    }
    return SocialAuthorizationResult(
      id,
      data['platform'] as String,
      status,
      data['errorCode'] as String?,
    );
  }
}
