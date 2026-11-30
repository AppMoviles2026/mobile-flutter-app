enum AccountType { brand, creator }

class Account {
  const Account(this.id, this.profileId, this.name, this.type, this.status);
  final String id, profileId, name, status;
  final AccountType type;

  bool get isBrand => type == AccountType.brand;
}

class Session {
  const Session(this.account, this.token, this.expiresAt);
  final Account account;
  final String token;
  final DateTime expiresAt;
}

class CreatorProfile {
  const CreatorProfile({
    required this.name,
    this.biography = '',
    this.niche = '',
    this.audience = '',
    this.location = '',
  });
  final String name, biography, niche, audience, location;
}

enum SocialPlatform {
  instagram('Instagram', 'www.instagram.com'),
  tiktok('TikTok', 'www.tiktok.com');

  const SocialPlatform(this.label, this.host);
  final String label, host;
}

class SocialAccount {
  const SocialAccount(this.platform, this.username, this.status, {this.id});
  final String? id;
  final String platform, username, status;
}

class SocialAuthorization {
  const SocialAuthorization(this.id, this.url);
  final String id;
  final Uri url;
}

class SocialAuthorizationResult {
  const SocialAuthorizationResult(
    this.id,
    this.platform,
    this.status,
    this.errorCode,
  );
  final String id, platform, status;
  final String? errorCode;
  bool get terminal => status != 'PENDING';
}

abstract interface class IdentityRepository {
  Future<Session> signIn(String email, String password);
  Future<void> register(
    AccountType type,
    String name,
    String email,
    String password,
  );
  Future<String> recover(String email);
  Future<void> reset(String token, String password);
  Future<Account> account(String token);
  Future<CreatorProfile> creatorProfile(String token);
  Future<CreatorProfile> saveProfile(String token, CreatorProfile profile);
  Future<List<SocialAccount>> socialAccounts(String token);
  Future<SocialAuthorization> authorize(String token, SocialPlatform platform);
  Future<SocialAuthorizationResult> authorizationStatus(
    String token,
    String id,
  );
}
