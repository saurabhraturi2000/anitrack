import 'package:anitrack/utils/app_update_provider.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:anitrack/utils/appearance_provider.dart';
import 'package:anitrack/utils/appearance_theme.dart';
import 'package:anitrack/utils/notification_poller_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  static final GoRouter _router = Routes.buildRouter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    ref.watch(notificationPollerProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'Anitrack',
      theme: AppThemeFactory.buildTheme(
        style: appearance.style,
        brightness: Brightness.light,
        fontFamily: 'Poppins',
      ),
      darkTheme: AppThemeFactory.buildTheme(
        style: appearance.style,
        brightness: Brightness.dark,
        fontFamily: 'Poppins',
      ),
      themeMode: appearance.themeMode,
      routerConfig: _router,
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);

        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: TextScaler.linear(appearance.fontScale),
          ),
          child: AppUpdateListener(
            navigatorKey: _router.routerDelegate.navigatorKey,
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}
