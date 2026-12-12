import 'dart:async';

import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/auth_storage.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Auth state provider
final authStateProvider =
    AsyncNotifierProvider<CurrentAuthState, AuthState>(CurrentAuthState.new);

class UserNotifier extends Notifier<Viewer?> {
  @override
  Viewer? build() => null;

  void setViewer(Viewer? viewer) {
    state = viewer;
  }
}

// User provider (stores Viewer data)
final userProvider = NotifierProvider<UserNotifier, Viewer?>(UserNotifier.new);

class CurrentAuthState extends AsyncNotifier<AuthState> {
  static const _viewerIdKey = 'viewer_id';
  static const _viewerNameKey = 'viewer_name';
  static const _viewerAvatarKey = 'viewer_avatar';
  static const _viewerBannerKey = 'viewer_banner';

  @override
  Future<AuthState> build() async {
    final results = await Future.wait<Object?>([
      SharedPreferences.getInstance(),
      AuthStorage.instance.readAccessToken(),
      AuthStorage.instance.readExpiryTimestamp(),
    ]);

    final prefs = results[0] as SharedPreferences;
    final token = results[1] as String?;
    final expiryTimestamp = results[2] as int?;

    if (token == null || expiryTimestamp == null) {
      return AuthState.unauthenticated;
    }

    final expiryDate = DateTime.fromMillisecondsSinceEpoch(expiryTimestamp);
    if (DateTime.now().isAfter(expiryDate)) {
      await _clearToken();
      return AuthState.unauthenticated;
    }

    final cachedViewer = _readCachedViewer(prefs);
    if (cachedViewer != null) {
      ref.read(userProvider.notifier).setViewer(cachedViewer);
      // Stale-while-revalidate: unblock UI immediately and refresh in background.
      unawaited(_refreshViewerInBackground());
      return AuthState.authenticated;
    }

    try {
      final viewerData = await _fetchViewerData();
      ref.read(userProvider.notifier).setViewer(viewerData);
      await _cacheViewer(viewerData);
    } catch (_) {
      // Keep user logged in if token is still valid, even if profile fetch fails.
    }

    return AuthState.authenticated;
  }

  Future<void> _refreshViewerInBackground() async {
    try {
      final viewerData = await _fetchViewerData();
      if (!ref.mounted) return;
      ref.read(userProvider.notifier).setViewer(viewerData);
      await _cacheViewer(viewerData);
    } catch (_) {
      // Non-fatal background refresh failure.
    }
  }

  /// Function to save token, expiry date, and authenticate the user.
  Future<void> saveTokenAndAuthenticate(
    String token,
    DateTime expiryDate,
  ) async {
    await AuthStorage.instance.saveSession(
      token,
      expiryDate.millisecondsSinceEpoch,
    );
    ApiService.instance.clearCache();

    try {
      final viewerData = await _fetchViewerData();
      ref.read(userProvider.notifier).setViewer(viewerData);
      await _cacheViewer(viewerData);
      state = const AsyncData(AuthState.authenticated);
    } catch (_) {
      // Token is already stored and valid; do not force logout on transient API failure.
      state = const AsyncData(AuthState.authenticated);
    }
  }

  Future<void> _clearToken() async {
    await AuthStorage.instance.clearSession();
    ApiService.instance.clearCache();
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.remove(_viewerIdKey),
      prefs.remove(_viewerNameKey),
      prefs.remove(_viewerAvatarKey),
      prefs.remove(_viewerBannerKey),
    ]);
    ref.read(userProvider.notifier).setViewer(null);
  }

  Future<void> logout() async {
    await _clearToken();
    state = const AsyncData(AuthState.unauthenticated);
  }

  Future<Viewer> _fetchViewerData() async {
    final data = await ApiService.instance.request(GqlQuery.viewer);
    final viewer = data['Viewer'];
    if (viewer is Map<String, dynamic>) {
      return Viewer.fromJson(viewer);
    }
    throw Exception('Invalid viewer response');
  }

  Future<void> _cacheViewer(Viewer viewer) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setInt(_viewerIdKey, viewer.id),
      prefs.setString(_viewerNameKey, viewer.name),
      prefs.setString(_viewerAvatarKey, viewer.avatarUrl),
      prefs.setString(_viewerBannerKey, viewer.bannerImage ?? ''),
    ]);
  }

  Viewer? _readCachedViewer(SharedPreferences prefs) {
    final id = prefs.getInt(_viewerIdKey);
    final name = prefs.getString(_viewerNameKey);
    final avatar = prefs.getString(_viewerAvatarKey);
    final banner = prefs.getString(_viewerBannerKey);

    if (id == null || name == null || avatar == null) {
      return null;
    }

    return Viewer(
      id: id,
      name: name,
      avatarUrl: avatar,
      bannerImage: banner,
    );
  }
}

class Viewer {
  const Viewer({
    required this.id,
    required this.name,
    required this.avatarUrl,
    this.bannerImage,
  });

  final int id;
  final String name;
  final String avatarUrl;
  final String? bannerImage;

  factory Viewer.fromJson(Map<String, dynamic> json) {
    return Viewer(
      id: json['id'],
      name: json['name'],
      avatarUrl: json['avatar']?['large'] ?? '',
      bannerImage: json['bannerImage'] ?? '',
    );
  }
}

enum AuthState { authenticated, unauthenticated }
