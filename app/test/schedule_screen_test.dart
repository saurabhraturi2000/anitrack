import 'package:anitrack/screens/home/schedule_screen.dart';
import 'package:anitrack/utils/appearance_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ScheduleScreen renders week strip, filters, and day episodes', (
    tester,
  ) async {
    final day = DateTime(2026, 12, 20); // Sunday
    final episodes = [
      ScheduleEpisode(
        id: 1,
        mediaId: 101,
        episode: 1,
        airingAt: DateTime(2026, 12, 20, 19, 30),
        title: 'Frieren',
        totalEpisodes: 28,
        format: 'TV',
        imageUrl: null,
        progress: 0,
        status: 'CURRENT',
      ),
      ScheduleEpisode(
        id: 2,
        mediaId: 102,
        episode: 12,
        airingAt: DateTime(2026, 12, 19, 13, 30),
        title: 'Dandadan',
        totalEpisodes: 12,
        format: 'TV',
        imageUrl: null,
        progress: 12,
        status: 'COMPLETED',
      ),
    ];

    await tester.binding.setSurfaceSize(const Size(400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userScheduleProvider.overrideWith((ref, range) async => episodes),
        ],
        child: MaterialApp(
          theme: AppThemeFactory.buildTheme(
            style: AppStyle.noir,
            brightness: Brightness.dark,
            fontFamily: 'Poppins',
          ),
          home: ScheduleScreen(initialDate: day),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('December'), findsOneWidget);
    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text('Premiere'), findsOneWidget); // card badge only
    expect(find.text('Dandadan'), findsOneWidget);
    expect(find.text('New Finale'), findsOneWidget);
    expect(find.text('All'), findsNothing);
    expect(find.byTooltip('Previous week'), findsOneWidget);
    expect(find.byTooltip('Next week'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
