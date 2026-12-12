import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthStorage {
  AuthStorage._();

  static final AuthStorage instance = AuthStorage._();

  static const _accessTokenKey = 'token';
  static const _tokenExpiryKey = 'token_expiry';

  static const _storage = FlutterSecureStorage();

  String? _cachedToken;
  int? _cachedExpiryMs;
  bool _tokenLoaded = false;
  bool _expiryLoaded = false;

  Future<void> saveSession(String token, int expiryTimestampMs) async {
    _cachedToken = token;
    _cachedExpiryMs = expiryTimestampMs;
    _tokenLoaded = true;
    _expiryLoaded = true;

    await Future.wait([
      _storage.write(key: _accessTokenKey, value: token),
      _storage.write(
        key: _tokenExpiryKey,
        value: expiryTimestampMs.toString(),
      ),
    ]);
  }

  Future<String?> readAccessToken() async {
    if (_tokenLoaded) return _cachedToken;

    var token = await _storage.read(key: _accessTokenKey);
    if (token != null && token.isNotEmpty) {
      _cachedToken = token;
      _tokenLoaded = true;
      return token;
    }

    // One-time migration from older shared preferences storage.
    final prefs = await SharedPreferences.getInstance();
    token = prefs.getString(_accessTokenKey);
    if (token != null && token.isNotEmpty) {
      await _storage.write(key: _accessTokenKey, value: token);
      await prefs.remove(_accessTokenKey);
      _cachedToken = token;
      _tokenLoaded = true;
      return token;
    }

    _cachedToken = null;
    _tokenLoaded = true;
    return null;
  }

  Future<int?> readExpiryTimestamp() async {
    if (_expiryLoaded) return _cachedExpiryMs;

    final raw = await _storage.read(key: _tokenExpiryKey);
    if (raw != null) {
      _cachedExpiryMs = int.tryParse(raw);
      _expiryLoaded = true;
      return _cachedExpiryMs;
    }

    final prefs = await SharedPreferences.getInstance();
    final old = prefs.getInt(_tokenExpiryKey);
    if (old != null) {
      await _storage.write(key: _tokenExpiryKey, value: old.toString());
      await prefs.remove(_tokenExpiryKey);
      _cachedExpiryMs = old;
      _expiryLoaded = true;
      return old;
    }

    _cachedExpiryMs = null;
    _expiryLoaded = true;
    return null;
  }

  Future<bool> hasValidSession() async {
    final results = await Future.wait<Object?>([
      readAccessToken(),
      readExpiryTimestamp(),
    ]);
    final token = results[0] as String?;
    final expiryTimestamp = results[1] as int?;
    if (token == null || expiryTimestamp == null) {
      return false;
    }
    return DateTime.now().millisecondsSinceEpoch < expiryTimestamp;
  }

  Future<void> clearSession() async {
    _cachedToken = null;
    _cachedExpiryMs = null;
    _tokenLoaded = true;
    _expiryLoaded = true;

    await Future.wait([
      _storage.delete(key: _accessTokenKey),
      _storage.delete(key: _tokenExpiryKey),
    ]);
  }
}
