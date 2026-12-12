import 'dart:async';

import 'package:anitrack/utils/api_service.dart';
import 'package:anitrack/utils/auth_provider.dart';
import 'package:anitrack/utils/graphql.dart';
import 'package:anitrack/utils/local_notification_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LifecyclePoller with WidgetsBindingObserver {
  _LifecyclePoller(this._ref);

  final Ref _ref;
  Timer? _initialDelayTimer;
  Timer? _periodicTimer;
  bool _isAuthenticated = false;
  bool _isForeground = true;

  void attach() {
    WidgetsBinding.instance.addObserver(this);
  }

  void setAuthenticated(bool authenticated) {
    _isAuthenticated = authenticated;
    if (authenticated && _isForeground) {
      _start();
    } else {
      _stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (_isForeground && _isAuthenticated) {
      _start();
    } else {
      _stop();
    }
  }

  void _start() {
    if (_periodicTimer != null || _initialDelayTimer != null) return;

    // Delay first poll slightly so startup bandwidth prioritizes visible UI.
    _initialDelayTimer = Timer(const Duration(seconds: 5), () {
      _initialDelayTimer = null;
      if (!_isAuthenticated || !_isForeground) return;
      unawaited(_checkForNewNotifications(_ref));
      _periodicTimer = Timer.periodic(
        const Duration(seconds: 90),
        (_) => _checkForNewNotifications(_ref),
      );
    });
  }

  void _stop() {
    _initialDelayTimer?.cancel();
    _initialDelayTimer = null;
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
  }
}

final notificationPollerProvider = Provider<void>((ref) {
  unawaited(LocalNotificationService.instance.initialize());

  final poller = _LifecyclePoller(ref)..attach();

  ref.listen<AsyncValue<AuthState>>(authStateProvider, (_, next) {
    next.whenData((state) {
      poller.setAuthenticated(state == AuthState.authenticated);
    });
  });

  final currentAuth = ref.read(authStateProvider);
  if (currentAuth.hasValue && currentAuth.value == AuthState.authenticated) {
    poller.setAuthenticated(true);
  }

  ref.onDispose(poller.dispose);
});

Future<void> _checkForNewNotifications(Ref ref) async {
  try {
    final user = ref.read(userProvider);
    final userId = user?.id;
    if (userId == null) return;

    final data = await ApiService.instance.request(
      GqlQuery.notifications,
      const {'page': 1, 'perPage': 20},
    );

    final page = data['Page'] as Map<String, dynamic>?;
    final notifications = (page?['notifications'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
    if (notifications.isEmpty) return;

    var newestId = 0;
    for (final n in notifications) {
      final id = (n['id'] as num?)?.toInt();
      if (id != null && id > newestId) newestId = id;
    }
    if (newestId == 0) return;

    final prefs = await SharedPreferences.getInstance();
    final key = 'last_seen_notification_id_$userId';
    final lastSeenId = prefs.getInt(key);

    // First launch baseline: don't spam old notifications.
    if (lastSeenId == null) {
      await prefs.setInt(key, newestId);
      return;
    }

    if (newestId <= lastSeenId) return;

    final fresh = notifications
        .where((n) => ((n['id'] as num?)?.toInt() ?? 0) > lastSeenId)
        .toList(growable: false);

    if (fresh.isNotEmpty) {
      final sorted = [...fresh]
        ..sort((a, b) => ((a['id'] as num?)?.toInt() ?? 0)
            .compareTo((b['id'] as num?)?.toInt() ?? 0));

      for (final n in sorted.take(5)) {
        final id = (n['id'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch;
        await LocalNotificationService.instance.show(
          id: id,
          title: _notificationTitle(n),
          body: _notificationBody(n),
        );
      }
    }

    await prefs.setInt(key, newestId);
  } catch (_) {
    // Polling failures are non-fatal for app flow.
  }
}

String _notificationTitle(Map<String, dynamic> item) {
  final type = item['type']?.toString() ?? 'NOTIFICATION';
  return type.replaceAll('_', ' ');
}

String _notificationBody(Map<String, dynamic> item) {
  final user = (item['user'] as Map<String, dynamic>?)?['name']?.toString();
  final mediaTitleData =
      (item['media'] as Map<String, dynamic>?)?['title'] as Map<String, dynamic>?;
  final mediaTitle =
      mediaTitleData?['english']?.toString().trim().isNotEmpty == true
          ? mediaTitleData!['english'].toString()
          : (mediaTitleData?['romaji']?.toString() ?? '');

  if (user != null && mediaTitle.isNotEmpty) return '$user - $mediaTitle';
  if (user != null) return user;
  if (mediaTitle.isNotEmpty) return mediaTitle;
  return 'You have a new AniList notification.';
}
