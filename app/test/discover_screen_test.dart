import 'package:anitrack/models/media_model.dart' as model;
import 'package:anitrack/screens/discover/discover_screen.dart';
import 'package:anitrack/screens/discover/providers/discover_state_provider.dart';
import 'package:anitrack/screens/discover/widgets/discover_section_header.dart';
import 'package:anitrack/utils/appearance_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'Discover shows all releases without category filters in $brightness',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final theme = AppThemeFactory.buildTheme(
          style: AppStyle.komori,
          brightness: brightness,
          fontFamily: 'Poppins',
        );
        final palette = theme.extension<AppPalette>()!;
        final releases = model.MediaModel(
          media: [
            model.Media(
              format: 'TV',
              title: model.Title(english: 'Series'),
            ),
            model.Media(
              format: 'MOVIE',
              title: model.Title(english: 'Film'),
            ),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              discoverAnimeProvider.overrideWith(
                (_) async => {'releasesAnime': releases},
              ),
              discoverMangaProvider.overrideWith(
                (_) async => {'releasesManga': model.MediaModel(media: [])},
              ),
            ],
            child: MaterialApp(theme: theme, home: const DiscoverScreen()),
          ),
        );
        await tester.pumpAndSettle();

        void checkHeaders(int count, {int expectedIcons = 0}) {
          final headings = find.byType(DiscoverSectionHeader);
          expect(headings, findsNWidgets(count));
          expect(
            find.descendant(of: headings, matching: find.byType(Icon)),
            findsNWidgets(expectedIcons),
          );
        }

        checkHeaders(4, expectedIcons: 1);
        final anime = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, 'Anime'),
        );
        expect(anime.selected, isTrue);
        expect(anime.selectedColor, palette.accent.withValues(alpha: 0.15));
        expect(anime.backgroundColor, palette.surface);
        expect(find.byType(ChoiceChip), findsNWidgets(2));
        expect(find.text('Film'), findsOneWidget);
        expect(find.text('Series'), findsOneWidget);

        await tester.tap(find.text('Manga'));
        await tester.pumpAndSettle();
        checkHeaders(3);
        expect(find.byType(ChoiceChip), findsNWidgets(2));
        expect(find.text('No releases'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
