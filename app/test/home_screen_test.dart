import 'dart:async';

import 'package:anitrack/models/collection_model.dart';
import 'package:anitrack/screens/home/home_anime_view.dart';
import 'package:anitrack/screens/home/provider/activity_state_provider.dart';
import 'package:anitrack/screens/home/provider/home_state_provider.dart';
import 'package:anitrack/screens/home/provider/notifications_state_provider.dart';
import 'package:anitrack/screens/home/widgets/home_anime_card.dart';
import 'package:anitrack/screens/home/widgets/watchlist.dart';
import 'package:anitrack/utils/appearance_theme.dart';
import 'package:anitrack/utils/auth_provider.dart';
import 'package:anitrack/utils/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _SignedIn extends CurrentAuthState {
  @override
  Future<AuthState> build() async => AuthState.authenticated;
}

class _MangaFeed extends CurrentMangaFeedNotifier {
  @override
  CurrentMangaFeedState build() => CurrentMangaFeedState(
    releasingEntries: [
      _entry('Moonlit Garden', chapters: 1200, progress: 1010),
    ],
    finishedEntries: [_entry('The Last Station', progress: 12)],
    phase: MangaLoadPhase.done,
    hasMore: false,
  );
}

Entry _entry(
  String name, {
  int progress = 3,
  int? episodes,
  int? chapters,
  int? next,
  DateTime? airingAt,
}) => Entry.fromJson({
  'progress': progress,
  'media': {
    'id': name.hashCode,
    'title': {'romaji': name},
    'episodes': episodes,
    'chapters': chapters,
    if (next != null)
      'nextAiringEpisode': {
        'episode': next,
        'airingAt': (airingAt?.millisecondsSinceEpoch ?? 1797200000000) ~/ 1000,
      },
  },
});

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Poppins')
      ..addFont(rootBundle.load('assets/fonts/Poppins-Regular.ttf'));
    await fonts.load();
  });

  testWidgets('Compact header opens both pages and keeps the manga selection', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = Routes.buildRouter()..go(Routes.home);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_SignedIn.new),
          currentAnimesProvider.overrideWith(
            (_) async => {
              'releasing': [
                _entry(
                  'A long title that needs more than one line',
                  episodes: 12,
                  next: 4,
                ),
              ],
            },
          ),
          currentMangaFeedProvider.overrideWith(_MangaFeed.new),
          recentActivitiesProvider.overrideWith((_) async => []),
          notificationsProvider.overrideWith((_) async => []),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: AppThemeFactory.buildTheme(
            style: AppStyle.komori,
            brightness: Brightness.light,
            fontFamily: 'Poppins',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Watchlist'), findsNothing);
    expect(find.text('Activities'), findsNothing);
    final header = find.byType(AppBar);
    for (final control in [
      find.text('Anime'),
      find.text('Manga'),
      find.byTooltip('Activities'),
      find.byTooltip('Notifications'),
    ]) {
      expect(find.descendant(of: header, matching: control), findsOneWidget);
      expect(
        tester.getRect(header).contains(tester.getCenter(control)),
        isTrue,
      );
    }
    expect(find.text('3 / 12 episodes · Caught up'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      3 / 12,
    );
    expect(find.text('Finished Airing'), findsNothing);
    expect(find.text('Continue Watching'), findsNothing);
    expect(find.byIcon(Icons.add_rounded), findsNothing);
    await tester.tap(find.text('Manga'));
    await tester.pumpAndSettle();
    expect(find.text('1010 / 1200 chapters'), findsOneWidget);
    expect(find.text('Continue Reading'), findsNothing);
    expect(find.text('Moonlit Garden'), findsOneWidget);
    expect(find.byTooltip('Mark chapter 1011 as read'), findsOneWidget);
    await tester.tap(find.byTooltip('Activities'));
    await tester.pumpAndSettle();
    expect(find.text('Activities'), findsOneWidget);
    expect(find.text('No recent activities yet'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Moonlit Garden'), findsOneWidget);
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Moonlit Garden'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Anime only shows airing and collapsible finished sections', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tomorrow = DateUtils.addDaysToDate(DateTime.now(), 1);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemeFactory.buildTheme(
          style: AppStyle.anilist,
          brightness: Brightness.dark,
          fontFamily: 'Poppins',
        ),
        home: Scaffold(
          body: Watchlist(
            isManga: false,
            releasing: [_entry('Night Train', next: 8, airingAt: tomorrow)],
            finished: [
              _entry('Daybreak', episodes: 12, progress: 6),
              _entry('Unstarted', progress: 0),
              _entry('Complete', progress: 12, episodes: 12),
            ],
            onRefresh: () async {},
            onMarkProgress: (_, _) async {},
          ),
        ),
      ),
    );
    expect(find.text('Continue Watching'), findsNothing);
    expect(find.text('Airing Now'), findsOneWidget);
    expect(find.text('Night Train'), findsOneWidget);
    expect(find.text('Daybreak'), findsOneWidget);
    expect(find.textContaining('Ep 8 · Tomorrow'), findsOneWidget);
    expect(find.text('6 / 12 episodes'), findsOneWidget);
    await tester.tap(find.text('Finished Airing'));
    await tester.pumpAndSettle();
    expect(find.text('6 / 12 episodes'), findsNothing);
    expect(find.text('Daybreak'), findsNothing);
    await tester.tap(find.text('Finished Airing'));
    await tester.pumpAndSettle();
    expect(find.text('6 / 12 episodes'), findsOneWidget);
  });

  testWidgets('Retry leads to an actionable empty watchlist', (tester) async {
    var failed = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentAnimesProvider.overrideWith((_) async {
            if (failed) throw Exception('Offline');
            return {};
          }),
        ],
        child: const MaterialApp(home: Scaffold(body: CurrentAnimeView())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    failed = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Find anime'), findsOneWidget);
    expect(find.text('Airing Now'), findsNothing);
  });

  testWidgets(
    'Anime with no episode total measures progress against aired episodes',
    (tester) async {
      Future<void> show(Entry entry) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeAnimeCard(
              data: entry,
              isManga: false,
              onMarkProgress: (_) async {},
            ),
          ),
        ),
      );
      double? barValue() => tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value;

      await show(_entry('Airing', progress: 2, next: 10));
      expect(barValue(), 2 / 9);
      expect(find.text('2 / 9 episodes'), findsOneWidget);
      expect(find.byTooltip('Mark episode 3 as watched'), findsOneWidget);

      await show(_entry('Airing', progress: 3, next: 10));
      expect(barValue(), 3 / 9);
      expect(find.text('3 / 9 episodes'), findsOneWidget);

      await show(_entry('Airing', progress: 9, episodes: 0, next: 10));
      expect(barValue(), 1);
      expect(find.byTooltip('Caught up'), findsOneWidget);
      expect(find.byTooltip('Completed'), findsNothing);

      await show(_entry('Airing', progress: 9, next: 11));
      expect(barValue(), 9 / 10);
      expect(find.text('9 / 10 episodes'), findsOneWidget);
      expect(find.byTooltip('Mark episode 10 as watched'), findsOneWidget);

      await show(_entry('Airing', progress: 9, episodes: 12, next: 11));
      expect(barValue(), 9 / 12);
      expect(find.text('9 / 12 episodes'), findsOneWidget);

      await show(_entry('Finished', progress: 12, episodes: 12));
      expect(barValue(), 1);
      expect(find.byTooltip('Completed'), findsOneWidget);
    },
  );

  testWidgets(
    'Unlisted chapter totals stay unknown as reading progress changes',
    (tester) async {
      Future<void> show(int progress) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeAnimeCard(
              data: _entry('Moonlit Garden', progress: progress),
              isManga: true,
              onMarkProgress: (_) async {},
            ),
          ),
        ),
      );
      double? barValue() => tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value;
      await show(0);
      expect(find.text('0 / ? chapters'), findsOneWidget);
      expect(barValue(), 0);
      await show(12);
      expect(find.text('12 / ? chapters'), findsOneWidget);
      expect(barValue(), 0);
      expect(find.byTooltip('Mark chapter 13 as read'), findsOneWidget);
      expect(find.byTooltip('Completed'), findsNothing);
    },
  );

  testWidgets(
    'No schedule leaves the total unknown and repeated taps save only once',
    (tester) async {
      final saved = <int>[];
      final pending = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeAnimeCard(
              data: _entry('Night Train'),
              isManga: false,
              onMarkProgress: (next) {
                saved.add(next);
                return pending.future;
              },
            ),
          ),
        ),
      );
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0,
      );
      expect(find.text('3 / ? episodes'), findsOneWidget);
      await tester.tap(find.byTooltip('Mark episode 4 as watched'));
      await tester.tap(find.byTooltip('Mark episode 4 as watched'));
      await tester.pump();
      expect(saved, [4]);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );
}
