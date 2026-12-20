import 'package:anitrack/screens/media/media_detail_data.dart';
import 'package:anitrack/screens/media/media_detail_screen.dart';
import 'package:anitrack/screens/media/widgets/media_detail_body.dart';
import 'package:anitrack/utils/appearance_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _card(
  int id,
  String title, {
  int? year,
  bool listed = false,
}) => {
  'id': id,
  'type': 'ANIME',
  'format': 'TV',
  'seasonYear': year,
  'title': {'english': title},
  if (listed) 'mediaListEntry': {'status': 'COMPLETED'},
};

Map<String, dynamic> _media({Map<String, dynamic>? entry}) => {
  'id': 1,
  'type': 'ANIME',
  'format': 'TV',
  'status': 'RELEASING',
  'episodes': 28,
  'duration': 24,
  'seasonYear': 2023,
  'averageScore': 91,
  'favourites': 48200,
  'popularity': 1200000,
  'isFavourite': false,
  'siteUrl': 'https://anilist.co/anime/1',
  'title': {'english': 'Frieren: Beyond Journey\'s End'},
  'description': 'An elf mage outlives her party.<br>She sets out again.',
  'genres': ['Adventure', 'Drama'],
  'staff': {
    'edges': [
      {
        'role': 'Original Creator',
        'node': {
          'name': {'full': 'Kanehito Yamada'},
        },
      },
    ],
  },
  'externalLinks': [
    {'site': 'Crunchyroll', 'url': 'https://cr.example', 'type': 'STREAMING'},
    {'site': 'Twitter', 'url': 'https://x.example', 'type': 'SOCIAL'},
  ],
  'streamingEpisodes': [
    {'title': 'Episode 2 - It Didn\'t Have to Be Magic'},
    {'title': 'Episode 1 - The Journey\'s End'},
  ],
  'characters': {
    'edges': [
      {
        'role': 'MAIN',
        'node': {
          'name': {'full': 'Frieren'},
        },
        'voiceActors': [
          {
            'name': {'full': 'Atsumi Tanezaki'},
          },
        ],
      },
    ],
  },
  'relations': {
    'edges': [
      {
        'relationType': 'SEQUEL',
        'node': _card(2, 'Frieren Season 2', year: 2026),
      },
      {
        'relationType': 'SOURCE',
        'node': {..._card(3, 'Frieren Manga'), 'type': 'MANGA'},
      },
    ],
  },
  'recommendations': {
    'nodes': [
      {'mediaRecommendation': _card(4, 'Mushishi', listed: true)},
    ],
  },
  'mediaListEntry': entry,
};

void main() {
  test('parses AniList streaming episode titles', () {
    expect(parseEpisodeTitle('Episode 12 - The Plan'), (12, 'The Plan'));
    expect(parseEpisodeTitle('Special'), (null, 'Special'));
    expect(compactCount(48200), '48K');
    expect(compactCount(1200000), '1.2M');
  });

  Future<void> pumpBody(
    WidgetTester tester,
    Map<String, dynamic> media, {
    ValueChanged<int>? onSetProgress,
    VoidCallback? onEditProgress,
    VoidCallback? onTrack,
  }) async {
    await tester.binding.setSurfaceSize(const Size(400, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemeFactory.buildTheme(
          style: AppStyle.anilist,
          brightness: Brightness.dark,
          fontFamily: 'Poppins',
        ),
        home: Scaffold(
          body: MediaDetailBody(
            media: media,
            isManga: false,
            isMutating: false,
            actions: MediaDetailActions(
              onTrack: onTrack ?? () {},
              onSetProgress: onSetProgress ?? (_) {},
              onEditProgress: onEditProgress ?? () {},
              onRate: (_) {},
              onOpenUrl: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders the reference-style title page sections', (
    tester,
  ) async {
    final progressUpdates = <int>[];
    var editTapped = 0;
    await pumpBody(
      tester,
      _media(entry: {'id': 9, 'status': 'CURRENT', 'progress': 1, 'score': 80}),
      onSetProgress: progressUpdates.add,
      onEditProgress: () => editTapped++,
    );

    // Header title plus the highlighted current entry in Seasons.
    expect(find.text('Frieren: Beyond Journey\'s End'), findsNWidgets(2));
    expect(find.text('Viewing'), findsOneWidget);
    expect(find.textContaining('Created by'), findsOneWidget);
    // Poster status pill and the track button.
    expect(find.text('WATCHING'), findsNWidgets(2));
    expect(find.text('1/28 episodes'), findsOneWidget);
    expect(find.text('Where to Watch'), findsOneWidget);
    expect(find.text('Twitter'), findsNothing);
    expect(find.text('Seasons'), findsOneWidget);
    expect(find.text('Frieren Season 2'), findsOneWidget);
    expect(find.text('Episodes'), findsOneWidget);
    expect(find.text('It Didn\'t Have to Be Magic'), findsOneWidget);
    expect(find.text('E2  ·  Up next'), findsOneWidget);
    expect(find.text('Cast'), findsOneWidget);
    expect(find.text('Atsumi Tanezaki'), findsOneWidget);
    expect(find.text('Related'), findsOneWidget);
    expect(find.text('Frieren Manga'), findsOneWidget);
    expect(find.text('More Like This'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsWidgets);

    await tester.tap(find.byTooltip('Watched next episode'));
    await tester.tap(find.byTooltip('Previous episode'));
    await tester.tap(find.text('1/28 episodes'));
    expect(progressUpdates, [2, 0]);
    expect(editTapped, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('full screen lays the page out edge to edge', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaDetailProvider.overrideWith((ref, id) async => _media()),
        ],
        child: const MaterialApp(
          home: MediaDetailScreen(mediaId: 1, isManga: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(MediaDetailBody)), const Size(400, 900));
    expect(find.byTooltip('Back'), findsOneWidget);

    await tester.tap(find.text('ADD TO LIST'));
    await tester.pumpAndSettle();

    final sheet = find.byType(TrackSheet);
    expect(sheet, findsOneWidget);
    for (final label in [
      'NOW WATCHING',
      'COMPLETED',
      'PLAN TO WATCH',
      'ON HOLD',
      'DROPPED',
      'REWATCHING',
      'ADD TO FAVOURITES',
      'OPEN ON ANILIST',
    ]) {
      expect(
        find.descendant(of: sheet, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(find.text('REMOVE FROM LIST'), findsNothing);
    expect(find.text('Save'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the only action is the track button', (tester) async {
    var opened = 0;
    await pumpBody(tester, _media(), onTrack: () => opened++);

    expect(find.textContaining('episodes'), findsNothing);
    expect(find.byTooltip('1 star'), findsNothing);
    expect(find.byIcon(Icons.bookmark_border_rounded), findsNothing);
    expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);
    expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);

    await tester.tap(find.text('ADD TO LIST'));
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });
}
