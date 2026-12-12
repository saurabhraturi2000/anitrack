import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anitrack/utils/auth_storage.dart';
import 'package:http/http.dart' as http;

class _CacheEntry {
  const _CacheEntry(this.data, this.expiresAtMs);

  final Map<String, dynamic> data;
  final int expiresAtMs;
}

class ApiService {
  ApiService._();

  static final ApiService instance = ApiService._();

  factory ApiService() => instance;

  static final _url = Uri.parse('https://graphql.anilist.co');
  static const int _maxCacheEntries = 80;

  final http.Client _client = http.Client();
  final Map<String, _CacheEntry> _cache = <String, _CacheEntry>{};
  final Map<String, Future<Map<String, dynamic>>> _inFlight =
      <String, Future<Map<String, dynamic>>>{};

  void clearCache() {
    _cache.clear();
  }

  void invalidateCacheContaining(String substring) {
    _cache.removeWhere((key, _) => key.contains(substring));
  }

  Future<Map<String, dynamic>> request(
    String query, [
    Map<String, dynamic> variables = const {},
    Duration? cacheTtl,
    bool forceRefresh = false,
  ]) async {
    final isMutation = query.trimLeft().startsWith('mutation');
    final cacheKey = (!isMutation && cacheTtl != null)
        ? '$query|${json.encode(variables)}'
        : null;

    if (cacheKey != null && !forceRefresh) {
      final cached = _cache[cacheKey];
      if (cached != null) {
        if (DateTime.now().millisecondsSinceEpoch < cached.expiresAtMs) {
          return cached.data;
        }
        _cache.remove(cacheKey);
      }

      final pending = _inFlight[cacheKey];
      if (pending != null) return pending;
    }

    final future = _execute(query, variables).then((data) {
      if (cacheKey != null && cacheTtl != null) {
        if (_cache.length >= _maxCacheEntries) {
          _cache.remove(_cache.keys.first);
        }
        _cache[cacheKey] = _CacheEntry(
          data,
          DateTime.now().millisecondsSinceEpoch + cacheTtl.inMilliseconds,
        );
      }
      return data;
    });

    if (cacheKey != null) {
      _inFlight[cacheKey] = future;
      try {
        return await future;
      } finally {
        _inFlight.remove(cacheKey);
      }
    }

    return future;
  }

  Future<Map<String, dynamic>> _execute(
    String query,
    Map<String, dynamic> variables,
  ) async {
    final accessToken = await AuthStorage.instance.readAccessToken();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (accessToken != null) 'Authorization': 'Bearer $accessToken',
    };
    final payload = json.encode({'query': query, 'variables': variables});

    const maxAttempts = 3;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final response = await _client
            .post(_url, body: payload, headers: headers)
            .timeout(const Duration(seconds: 20));

        if (response.statusCode == 429 && attempt < maxAttempts) {
          final retryAfter = int.tryParse(response.headers['retry-after'] ?? '');
          final delayMs = retryAfter != null && retryAfter > 0
              ? (retryAfter * 1000).clamp(500, 5000)
              : 700 * attempt;
          await Future<void>.delayed(Duration(milliseconds: delayMs));
          continue;
        }

        if (response.statusCode >= 500 && attempt < maxAttempts) {
          await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
          continue;
        }

        final decoded = json.decode(response.body);
        if (decoded is! Map<String, dynamic>) {
          throw StateError('Invalid API response format.');
        }

        if (decoded.containsKey('errors')) {
          throw StateError(
            (decoded['errors'] as List)
                .map((e) => e['message'].toString())
                .join(', '),
          );
        }

        final data = decoded['data'];
        if (data is! Map<String, dynamic>) {
          throw StateError('Invalid API response: missing data payload.');
        }
        return data;
      } on SocketException {
        if (attempt < maxAttempts) {
          await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
          continue;
        }
        throw Exception('Failed to connect');
      } on TimeoutException {
        if (attempt < maxAttempts) {
          await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
          continue;
        }
        throw Exception('Request took too long');
      }
    }

    throw Exception('Request failed');
  }
}
