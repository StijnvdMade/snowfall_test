import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:snowfall/common.dart';
import 'package:snowfall/route.dart';

void main() {
  const first = {'lat': 46.11, 'lon': 6.2, 'segment': 0};
  const end = {'lat': 46.12, 'lon': 6.21, 'segment': 1};
  const fall = {'lat': 46.115, 'lon': 6.205, 't': 9000, 'status': 'bevestigd'};

  test(
    'Valkaart vereist echte positie en toont alleen de halve minuut aan weerszijden',
    () {
      final points = [
        for (final t in [0, 10000, 40000, 70000, 71000]) {...first, 't': t},
      ];
      final selected = TrackGeometry.atFall(points, {...fall, 't': 40000});
      expect(selected.segments.single.length, 3);
      expect(selected.events.single.$1.latitude, fall['lat']);
      expect(TrackGeometry.atFall(points, {'t': 40000}).bounds, isNull);
    },
  );
  test('Pauzes, ongeldige locaties en afgewezen vallen', () {
    final track = TrackGeometry(
      [
        first,
        first,
        end,
        {'lat': double.nan, 'lon': 0},
        end,
      ],
      [
        fall,
        {...fall, 'status': 'onjuist'},
        {'lat': null},
      ],
    );
    expect(track.segments.map((path) => path.length), [2, 1, 1]);
    expect(track.events.single.$2, fall);
    expect(TrackGeometry([], []).bounds, isNull);
  });

  testWidgets(
    'Zonder toestemming geen tegels, ook één positie blijft selecteerbaar',
    (tester) async {
      Data? selected;
      final track = TrackGeometry([], [fall]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Track(track, (f) => selected = f, online: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TileLayer), findsNothing);
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      expect(map.mapController!.camera.zoom, 18);
      await tester.tap(find.bySemanticsLabel('Val om ${clock(9000)}'));
      expect(selected, fall);
      await tester.tap(find.byTooltip('Hele route'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Kaartstoring laat route en val staan, opnieuw laden herstelt kaart',
    (tester) async {
      final track = TrackGeometry(
        [
          first,
          {...end, 'segment': 0},
        ],
        [fall],
      );
      final requests = <Uri>[];
      bool available = false;
      Data? selected;
      final client = MockClient((request) async {
        requests.add(request.url);
        if (!available) return http.Response('offline', 503);
        return http.Response.bytes(
          TileProvider.transparentImage,
          200,
          headers: {'content-type': 'image/png'},
        );
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 330,
              height: 320,
              child: Track(
                track,
                (f) => selected = f,
                online: true,
                tileClient: () => client,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests, isNotEmpty);
      for (final url in requests) {
        expect(url.host, 'tile.openstreetmap.org');
        expect(url.scheme, 'https');
        expect(url.query, isEmpty);
        expect(url.path, matches(RegExp(r'^/\d+/\d+/\d+\.png$')));
      }
      expect(find.byType(PolylineLayer), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Val om ${clock(9000)}'));
      expect(selected, fall);
      final before = requests.length;
      available = true;
      await tester.tap(find.text('Kaart opnieuw laden'));
      await tester.pumpAndSettle();
      expect(requests.length, greaterThan(before));
      expect(find.text('Kaart opnieuw laden'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
