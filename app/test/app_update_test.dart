import 'dart:async';
import 'dart:convert';

import 'package:anitrack/screens/home/provider/notifications_state_provider.dart';
import 'package:anitrack/utils/app_update_provider.dart';
import 'package:anitrack/utils/app_update_service.dart';
import 'package:anitrack/utils/auth_provider.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AndroidUpdateService extends AppUpdateService {
  _AndroidUpdateService(http.Client client) : super(client: client);

  @override
  bool get isSupported => true;
}

class _SignedOut extends CurrentAuthState {
  @override
  Future<AuthState> build() async => AuthState.unauthenticated;
}

http.Response _release(String tag) => http.Response(
  jsonEncode({
    'tag_name': tag,
    'assets': [
      {
        'name': 'anitrack-$tag.apk',
        'browser_download_url': 'https://example.com/anitrack-$tag.apk',
      },
    ],
  }),
  200,
);

Future<GoRouter> _openApp(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) respond, {
  String route = Routes.settings,
}) async {
  final router = Routes.buildRouter()..go(route);
  addTearDown(router.dispose);
  final service = _AndroidUpdateService(MockClient(respond));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authStateProvider.overrideWith(_SignedOut.new),
        notificationsProvider.overrideWith((_) async => []),
        appUpdateControllerProvider.overrideWith(
          () => AppUpdateController(service: service),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (_, child) => AppUpdateListener(
          navigatorKey: router.routerDelegate.navigatorKey,
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Anitrack',
      packageName: 'com.anitrack.app',
      version: '0.0.4',
      buildNumber: '6',
      buildSignature: '',
    );
  });

  testWidgets('Manual check shows progress and opens one root update dialog', (
    tester,
  ) async {
    final response = Completer<http.Response>();
    var checks = 0;
    await _openApp(tester, (request) {
      checks++;
      return response.future;
    });
    await tester.tap(find.text('Check for updates'));
    await tester.pump();
    expect(find.text('Checking for updates…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(checks, 1);
    response.complete(_release('v0.0.5'));
    await tester.pumpAndSettle();
    expect(find.text('Update v0.0.5'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Check for updates'), findsOneWidget);
  });

  testWidgets('Automatic check opens the dialog; manual checks bypass Later', (
    tester,
  ) async {
    final router = await _openApp(
      tester,
      (_) async => _release('v0.0.5'),
      route: Routes.notifications,
    );
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Update v0.0.5'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    router.go(Routes.settings);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.text('Update v0.0.5'), findsOneWidget);
  });

  testWidgets('Failed and up-to-date checks give distinct inline feedback', (
    tester,
  ) async {
    var checks = 0;
    await _openApp(
      tester,
      (_) async => ++checks == 1 ? http.Response('', 404) : _release('v0.0.4'),
    );
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('GitHub release check failed (404)'),
      findsOneWidget,
    );
    expect(find.text('You are on the latest version.'), findsNothing);
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.textContaining('404'), findsNothing);
    expect(find.text('You are on the latest version.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('A stalled request times out and allows another check', (
    tester,
  ) async {
    final stalled = Completer<http.Response>();
    await _openApp(tester, (_) => stalled.future);
    await tester.tap(find.text('Check for updates'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
    expect(
      find.text('Update check timed out. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Check for updates'), findsOneWidget);
    stalled.complete(_release('v0.0.5'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
}
