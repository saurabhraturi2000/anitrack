import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorage {
  final FlutterSecureStorage storage = const FlutterSecureStorage();

  Future<void> setUserAccessToken(String key, String accessToken) async {
    await storage.write(key: key, value: accessToken);
  }

  Future<String> getUserAccessToken(String key) async {
    return await storage.read(key: key) ?? '';
  }
}
