import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'common.dart';

const parameters = <String, (String, double, double, double, double, String)>{
  'impact': ('Impact • g', 1.3, 6, .1, 2.4, 'Piek inclusief zwaartekracht'),
  'spin': ('Rotatie • rad/s', .5, 10, .1, 3, 'Snel draaien van de telefoon'),
  'drop': (
    'Snelheidsverlies • km/u',
    1,
    35,
    1,
    7,
    'Verschil voor en na de impact',
  ),
  'rest': (
    'Rust • s',
    .5,
    5,
    .5,
    1.5,
    'Aaneengesloten rustige metingen na impact',
  ),
  'cooldown': (
    'Tussen vallen • s',
    3,
    60,
    1,
    10,
    'Blokkeer herhaling na een detectie',
  ),
  'sensitivity': (
    'Gevoeligheid • ×',
    .7,
    1.3,
    .05,
    1,
    'Hoger verlaagt impact- en rotatiedrempels',
  ),
  'hz': ('Sensorfrequentie • Hz', 10, 100, 5, 50, 'Hoger vraagt meer energie'),
  'gps': ('GPS-interval • s', 1, 10, 1, 1, 'Lager geeft meer routepunten'),
  'before': (
    'Snelheidsvenster • s',
    1,
    15,
    1,
    4,
    'Maximale leeftijd van de snelheid vóór impact',
  ),
  'buffer': (
    'Sensorbuffer • s per kant',
    3,
    15,
    1,
    5,
    'Minimum voor en na impact',
  ),
  'minimum': (
    'Minimumscore • /100',
    50,
    100,
    5,
    70,
    'Heuristische zekerheid, geen kanspercentage',
  ),
};
Map<String, double> preset(String name) => {
  for (final e in parameters.entries) e.key: e.value.$5,
  if (name == 'Hoog') ...{'sensitivity': 1.2, 'minimum': 60, 'rest': 1},
  if (name == 'Laag') ...{'sensitivity': .8, 'minimum': 85, 'rest': 2},
};

class Tuning extends StatefulWidget {
  const Tuning({super.key});
  @override
  State<Tuning> createState() => _TuningState();
}

class _TuningState extends State<Tuning> {
  Map<String, double>? values;
  @override
  void initState() {
    super.initState();
    guard(() async {
      final Data m = await api('config');
      if (mounted)
        setState(
          () => values = {
            for (final k in parameters.keys) k: (m[k] as num).toDouble(),
          },
        );
    });
  }

  void save(Map<String, double> v) {
    setState(() => values = v);
    guard(() async {
      await api('save', {'config': v});
    });
  }

  @override
  Widget build(BuildContext context) {
    final v = values;
    if (v == null) return const Center(child: CircularProgressIndicator());
    const options = ['Hoog', 'Gebalanceerd', 'Laag'];
    final active =
        options
            .where(
              (name) =>
                  v.keys.every((k) => (v[k]! - preset(name)[k]!).abs() < .001),
            )
            .firstOrNull ??
        'Aangepast';
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        section('Valdetectie'),
        hint('Gevoeligheid · $active   /   Automatisch opgeslagen'),
        space(),
        Wrap(
          spacing: 8,
          children: [
            for (final name in options)
              ChoiceChip(
                label: Text(name),
                selected: active == name,
                onSelected: (_) => save(preset(name)),
              ),
          ],
        ),
        space(),
        button(
          'Sensorlab',
          Icons.monitor_heart,
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const Sensors()),
          ),
        ),
        for (final e in parameters.entries) ...[
          space(),
          box(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${e.value.$1}    ${number(v[e.key], e.value.$4 < 1 ? 2 : 0)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
                Slider(
                  padding: const EdgeInsets.symmetric(
                    vertical: 20,
                    horizontal: 6,
                  ),
                  value: v[e.key]!.clamp(e.value.$2, e.value.$3),
                  min: e.value.$2,
                  max: e.value.$3,
                  divisions: ((e.value.$3 - e.value.$2) / e.value.$4).round(),
                  onChanged: (x) => setState(() => v[e.key] = x),
                  onChangeEnd: (x) => save({...v, e.key: x}),
                ),
                hint(e.value.$6),
              ],
            ),
          ),
        ],
        space(),
        button(
          'Standaard herstellen',
          Icons.restart_alt,
          () => save(preset('Gebalanceerd')),
          color: ice,
        ),
        section('Achtergrond'),
        hint(
          'Kies in OxygenOS bij appbeheer voor achtergrondgebruik toestaan. Controleer je batterijverbruik tijdens een korte proefrit.',
        ),
        TextButton(
          onPressed: () => guard(() async {
            await api('battery');
          }),
          child: const Text('Batterijoptimalisatie openen'),
        ),
        section('Privacy'),
        hint(
          'Het GPS-spoor, bewegingsdata en hartslag blijven lokaal. Wanneer je de kaart inschakelt, ziet OpenStreetMap het bekeken gebied en je IP-adres. Kies Raster bij een rit om dit uit te zetten. Een back-up bevat alle ritten en instellingen. Bewaar dit bestand privé.',
        ),
        space(),
        button(
          'SQLite-back-up',
          Icons.save_alt,
          () => guard(() async {
            if (await api('export', {'kind': 'sqlite'}))
              note('Back-up opgeslagen');
          }),
          color: ice,
        ),
      ],
    );
  }
}

class Sensors extends StatefulWidget {
  const Sensors({super.key});
  @override
  State<Sensors> createState() => _SensorsState();
}

class _SensorsState extends State<Sensors> {
  Timer? timer;
  List<List> readings = [];
  int? calibration;
  bool waiting = false;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (waiting ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
        return;
      waiting = true;
      guard(() async {
        final data = (await api('graph') as List).cast<List>();
        if (mounted) setState(() => readings = data);
      }).whenComplete(() => waiting = false);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    api('closeGraph');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = readings.lastOrNull;
    final samples = readings
        .where((r) => calibration != null && r[0] >= calibration)
        .toList();
    final peak = samples.isEmpty
        ? null
        : samples.map((r) => r[1] as double).reduce(math.max);
    final noise = samples.isEmpty
        ? null
        : math.sqrt(
            samples.fold<double>(0, (n, r) => n + math.pow(r[1] - 1, 2)) /
                samples.length,
          );
    return Scaffold(
      appBar: AppBar(title: const Text('Sensorlab')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            hint('DEBUG   /   Live • laatste 200 weergavepunten'),
            for (var i = 1; i <= 2; i++) ...[
              section(
                i == 1
                    ? 'Versnelling   ${number(last?[1], 2)} g'
                    : 'Rotatie   ${number(last?[2], 2)} rad/s',
              ),
              box(
                Plot(
                  [
                    for (final r in readings)
                      if (r[i] != null) Offset(r[0].toDouble(), r[i]),
                  ],
                  color: i == 1 ? mint : ice,
                  height: 130,
                ),
              ),
            ],
            space(),
            hint(
              'X / Y / Z   •   m/s²\n${number(last?[3])}     ${number(last?[4])}     ${number(last?[5])}',
            ),
            section('Kalibratie'),
            hint(
              'Leg je telefoon stil om de ruis rond 1 g te meten. Probeer daarna normale bewegingen in je zak. Vergelijk je piek met de ingestelde drempel.',
            ),
            space(),
            button(
              'Nieuwe meting',
              Icons.speed,
              last == null ? null : () => setState(() => calibration = last[0]),
            ),
            if (calibration != null) ...[
              space(),
              stats({
                'Piek': '${number(peak, 2)} g',
                'RMS rond 1 g': '${number(noise, 3)} g',
              }),
              hint('Lopend grafiekvenster. Geen automatische aanpassing.'),
            ],
          ],
        ),
      ),
    );
  }
}
