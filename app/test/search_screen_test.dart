import 'dart:convert';

import 'package:anitrack/screens/discover/search_screen.dart';
import 'package:anitrack/utils/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Search omits unset filters and sends only the relevant minimum', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final requests = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final variables = body['variables'] as Map<String, dynamic>;
      requests.add(variables);
      if (variables.containsValue(null)) {
        return http.Response(
          '{"errors":[{"message":"Illegal operator and value combination."}]}',
          400,
        );
      }
      return http.Response(
        jsonEncode({
          'data': {
            'Page': {
              'media': [
                if (variables['search'] == 'lotm')
                  {
                    'type': variables['type'],
                    'title': {'english': 'Lord of Mysteries'},
                  },
              ],
            },
          },
        }),
        200,
      );
    });
    // Initialize the shared API client in the mock HTTP zone.
    http.runWithClient(() => ApiService.instance.clearCache(), () => client);
    await tester.binding.setSurfaceSize(const Size(390, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: SearchScreen()));
    await tester.pumpAndSettle();
    expect(requests.single['sort'], ['TRENDING_DESC']);
    expect(requests.single.containsKey('search'), isFalse);

    await tester.enterText(find.byType(TextField), 'lotm');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('Lord of Mysteries'), findsOneWidget);
    expect(requests.last['type'], 'ANIME');
    expect(requests.last['sort'], ['SEARCH_MATCH']);
    expect(requests.last['isAdult'], isFalse);
    expect(requests.last.containsKey('episodesGreater'), isFalse);
    expect(requests.last.containsKey('chaptersGreater'), isFalse);
    expect(requests.last.containsKey('averageScoreGreater'), isFalse);

    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Genre'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Action'));
    await tester.pumpAndSettle();
    final slider = find.byType(Slider);
    await tester.drag(slider, const Offset(120, 0));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Apply'));
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(requests.last['genre'], 'Action');
    expect(requests.last['averageScoreGreater'], isA<int>());
    expect(requests.last.containsKey('episodesGreater'), isFalse);
    expect(requests.last.containsKey('chaptersGreater'), isFalse);

    await tester.tap(find.text('Manga'));
    await tester.pumpAndSettle();
    expect(requests.last['type'], 'MANGA');
    expect(requests.last['genre'], 'Action');
    expect(requests.last.containsKey('episodesGreater'), isFalse);
    expect(
      requests.every((variables) => !variables.containsValue(null)),
      isTrue,
    );
    expect(find.text('Lord of Mysteries'), findsOneWidget);
  });
}
