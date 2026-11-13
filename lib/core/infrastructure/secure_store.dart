import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../application/private_store.dart';

class SecureStore implements PrivateStore {
  const SecureStore(this.storage);
  final FlutterSecureStorage storage;

  @override
  Future<String?> read(String key) => storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => storage.delete(key: key);
}
