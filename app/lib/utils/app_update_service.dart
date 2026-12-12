import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.tagName,
    required this.apkUrl,
    required this.releaseNotes,
    required this.htmlUrl,
    required this.publishedAt,
  });

  final String version;
  final String tagName;
  final String apkUrl;
  final String releaseNotes;
  final String htmlUrl;
  final DateTime? publishedAt;
}

class AppUpdateService {
  AppUpdateService({
    http.Client? client,
    this.owner = defaultOwner,
    this.repo = defaultRepo,
  }) : _client = client ?? http.Client();

  static const defaultOwner = 'saurabhraturi2000';
  static const defaultRepo = 'anitrack';
  static const _channel = MethodChannel('com.anitrack.app/updater');
  static const _skippedVersionKey = 'app_update_skipped_version';
  static const _lastCheckKey = 'app_update_last_check_ms';

  final http.Client _client;
  final String owner;
  final String repo;

  bool get isSupported => !kIsWeb && Platform.isAndroid;

  Uri get _latestReleaseUri =>
      Uri.https('api.github.com', '/repos/$owner/$repo/releases/latest');

  Future<AppUpdateInfo?> checkForUpdate({bool ignoreSkipped = false}) async {
    if (!isSupported) return null;

    final packageInfo = await PackageInfo.fromPlatform();
    final response = await _client
        .get(
          _latestReleaseUri,
          headers: const {
            'Accept': 'application/vnd.github+json',
            'X-GitHub-Api-Version': '2022-11-28',
            'User-Agent': 'anitrack-android',
          },
        )
        .timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception('GitHub release check failed (${response.statusCode})');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Unexpected GitHub release payload');
    }

    final tagName = decoded['tag_name']?.toString() ?? '';
    final version = normalizeVersion(tagName);
    if (version.isEmpty) {
      throw Exception('The latest GitHub release has no version.');
    }

    final current = normalizeVersion(packageInfo.version);
    if (!isNewerVersion(version, current)) {
      await _markChecked();
      return null;
    }

    if (!ignoreSkipped) {
      final skipped = await getSkippedVersion();
      if (skipped == version) {
        await _markChecked();
        return null;
      }
    }

    final assets = decoded['assets'];
    String? apkUrl;
    if (assets is List) {
      for (final asset in assets) {
        if (asset is! Map) continue;
        final name = asset['name']?.toString().toLowerCase() ?? '';
        final url = asset['browser_download_url']?.toString();
        if (name.endsWith('.apk') && url != null && url.isNotEmpty) {
          apkUrl = url;
          if (name.contains('release') || name.contains('anitrack')) break;
        }
      }
    }

    if (apkUrl == null) {
      throw Exception('Latest release has no APK asset');
    }

    await _markChecked();
    return AppUpdateInfo(
      version: version,
      tagName: tagName,
      apkUrl: apkUrl,
      releaseNotes: decoded['body']?.toString().trim() ?? '',
      htmlUrl:
          decoded['html_url']?.toString() ??
          'https://github.com/$owner/$repo/releases/tag/$tagName',
      publishedAt: DateTime.tryParse(decoded['published_at']?.toString() ?? ''),
    );
  }

  Future<File> downloadApk(
    AppUpdateInfo info, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/anitrack-${info.version}.apk');
    if (await file.exists()) {
      await file.delete();
    }

    final request = http.Request('GET', Uri.parse(info.apkUrl));
    request.headers['User-Agent'] = 'anitrack-android';
    final response = await _client.send(request);
    if (response.statusCode != 200) {
      throw Exception('APK download failed (${response.statusCode})');
    }

    final total = response.contentLength ?? 0;
    var received = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call(received / total);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    onProgress?.call(1);
    return file;
  }

  Future<void> installApk(File file) async {
    if (!isSupported) {
      throw UnsupportedError('APK install is only supported on Android');
    }

    if (!await file.exists()) {
      throw Exception('Downloaded APK is missing');
    }

    final status = await Permission.requestInstallPackages.status;
    if (!status.isGranted) {
      final requested = await Permission.requestInstallPackages.request();
      if (!requested.isGranted) {
        throw Exception(
          'Allow “Install unknown apps” for Anitrack, then try again.',
        );
      }
    }

    await _channel.invokeMethod<bool>('installApk', {'path': file.path});
  }

  Future<void> skipVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_skippedVersionKey, version);
  }

  Future<String?> getSkippedVersion() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_skippedVersionKey);
  }

  Future<bool> shouldAutoCheck({
    Duration cooldown = const Duration(hours: 12),
  }) async {
    if (!isSupported) return false;
    final prefs = await SharedPreferences.getInstance();
    final lastMs = prefs.getInt(_lastCheckKey);
    if (lastMs == null) return true;
    final last = DateTime.fromMillisecondsSinceEpoch(lastMs);
    return DateTime.now().difference(last) >= cooldown;
  }

  Future<void> _markChecked() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastCheckKey, DateTime.now().millisecondsSinceEpoch);
  }

  static String normalizeVersion(String raw) {
    var value = raw.trim();
    if (value.startsWith('v') || value.startsWith('V')) {
      value = value.substring(1);
    }
    final plus = value.indexOf('+');
    if (plus >= 0) value = value.substring(0, plus);
    return value;
  }

  static bool isNewerVersion(String latest, String current) {
    final a = _parseParts(latest);
    final b = _parseParts(current);
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final left = i < a.length ? a[i] : 0;
      final right = i < b.length ? b[i] : 0;
      if (left > right) return true;
      if (left < right) return false;
    }
    return false;
  }

  static List<int> _parseParts(String version) {
    final parts = <int>[];
    final buffer = StringBuffer();
    for (final code in version.codeUnits) {
      final isDigit = code >= 48 && code <= 57;
      if (isDigit) {
        buffer.writeCharCode(code);
      } else if (buffer.isNotEmpty) {
        parts.add(int.parse(buffer.toString()));
        buffer.clear();
      }
    }
    if (buffer.isNotEmpty) {
      parts.add(int.parse(buffer.toString()));
    }
    return parts;
  }
}
