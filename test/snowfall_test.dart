import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snowfall/analysis.dart';
import 'package:snowfall/common.dart';
import 'package:snowfall/main.dart';
import 'package:snowfall/settings.dart';
import 'package:snowfall/details.dart';

void main() {
  test('Val na 45 actieve minuten met meerdere pauzes en GPS-uitval', () {
    const ride = {'start': 10000, 'end': 3610000, 'duration': 3300000};
    const gaps = [
      {'t': 70000, 'reason': 'Pauze'},
      {'t': 130000, 'reason': 'Hervat'},
      {'t': 150000, 'reason': 'Geen GPS'},
      {'t': 200000, 'reason': 'Pauze'},
      {'t': 440000, 'reason': 'Hervat'},
    ];
    expect(activeAt(ride, gaps, 10000), 0);
    expect(activeAt(ride, gaps, 80000), 60000);
    expect(activeAt(ride, gaps, 3010000), 2700000);
    expect(activeAt(ride, gaps, 3610000), 3300000);
  });
  test('Pauzes en onjuiste detecties tellen niet mee', () {
    expect(
      longest(
        {'start': 0, 'end': 100, 'duration': 80},
        [
          {'t': 10, 'status': 'onjuist'},
          {'t': 65, 'status': 'bevestigd'},
        ],
        [
          {'t': 20, 'reason': 'Pauze'},
          {'t': 40, 'reason': 'Hervat'},
        ],
      ),
      45,
    );
  });
  test('Afzonderlijke GPS-segmenten maken geen fictieve afdaling', () {
    final points = [
      {'t': 0, 'segment': 0, 'altitude': 1200.0},
      {'t': 10, 'segment': 1, 'altitude': 1050.0},
      {'t': 11, 'segment': 1, 'altitude': null},
    ];
    expect(descents(points, []), (0, 0));
    points.add({'t': 20, 'segment': 1, 'altitude': 1000.0});
    expect(
      descents(points, [
        {'t': 15},
        {'t': 8},
      ]),
      (1, 1),
    );
  });
  test('Onbekende en geldige snelheid', () {
    expect(average({'moving': 0, 'distance': 0}), isNull);
    expect(average({'moving': 3600000, 'distance': 23000.0}), 23);
    expect(number(null), '—');
    expect(duration(3601000), '01:00:01');
  });
  test('Alle presets binnen grenzen', () {
    for (final name in ['Hoog', 'Laag', 'Gebalanceerd']) {
      final v = preset(name);
      for (final e in parameters.entries) {
        expect(v[e.key], inInclusiveRange(e.value.$2, e.value.$3));
      }
    }
  });
  final ride = {
    'id': 1,
    'start': 10000,
    'end': 20000,
    'duration': 10000,
    'moving': 9000,
    'still': 1000,
    'distance': 45.0,
    'top': 23.0,
    'gain': 0.0,
    'loss': 0.0,
    'falls': 1,
    'state': 'klaar',
  };
  testWidgets('Dashboard, opname en pauze op smal scherm', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    bool live = false, paused = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      c,
    ) async {
      switch (c.method) {
        case 'rides':
          return [ride];
        case 'status':
          return live
              ? {
                  ...ride,
                  'paused': paused,
                  'service': true,
                  'speed': 22.0,
                  'notifications': true,
                }
              : {};
        case 'start':
          live = true;
        case 'pause':
          paused = true;
      }
      return null;
    });
    await tester.pumpWidget(const Snowfall());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start rit'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('22.0'), findsOneWidget);
    await tester.tap(find.text('Pauze'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Hervat'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Ritdetail met route en onbekende valwaarden', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (c) async => {
        'points': [
          {
            't': 10000,
            'lat': 45.0,
            'lon': 6.0,
            'segment': 0,
            'altitude': 1250.0,
          },
        ],
        'falls': [
          {'t': 15000, 'status': 'handmatig', 'lat': 45.0, 'lon': 6.0},
        ],
        'gaps': [],
        'heart': [
          {'t': 12000, 'bpm': 90},
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(home: Details(ride)));
    await tester.pumpAndSettle();
    expect(find.text('Route'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('handmatig'), 300);
    await tester.tap(find.textContaining('handmatig'));
    await tester.pumpAndSettle();
    expect(find.text('0 min 05 s actief'), findsWidgets);
    expect(find.text('Route ± 30 s'), findsOneWidget);
    expect(find.byTooltip('Naar val'), findsOneWidget);
    expect(find.text('— g'), findsOneWidget);
    expect(find.text('Hartslag ± 30 s'), findsOneWidget);
  });
}
