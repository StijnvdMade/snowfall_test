import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'common.dart';
import 'analysis.dart';
import 'route.dart';

class Details extends StatefulWidget {
  final Data ride;
  const Details(this.ride, {super.key});
  @override
  State<Details> createState() => _DetailsState();
}

class _DetailsState extends State<Details> {
  Data get ride => widget.ride;
  int get id => ride['id'];
  List<Data> points = [], falls = [], gaps = [], heart = [];
  bool loaded = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() => guard(() async {
    final Data data = await api('details', {'id': id});
    List<Data> rows(String key) => (data[key] as List).cast<Data>();
    if (mounted)
      setState(() {
        points = rows('points');
        falls = rows('falls');
        gaps = rows('gaps');
        heart = rows('heart');
        loaded = true;
      });
  });
  Future<void> manual() async {
    final start = ride['start'] as int;
    final end = ride['end'] as int;
    final controller = TextEditingController(text: clock(start));
    final t = await showDialog<int>(
      context: context,
      builder: (ctx) {
        int day = 0;
        String? error;
        return StatefulBuilder(
          builder: (ctx, update) {
            final date0 = DateTime.fromMillisecondsSinceEpoch(start);
            final day0 = DateTime(date0.year, date0.month, date0.day + day);
            return AlertDialog(
              title: const Text('Handmatige val'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => update(
                      () => day =
                          day0
                                  .add(const Duration(days: 1))
                                  .millisecondsSinceEpoch <=
                              end
                          ? day + 1
                          : 0,
                    ),
                    child: Text(date(day0.millisecondsSinceEpoch)),
                  ),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.datetime,
                    decoration: InputDecoration(
                      labelText: 'Tijd • UU:MM:SS',
                      errorText: error,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Annuleren'),
                ),
                FilledButton(
                  onPressed: () {
                    final text = controller.text.trim();
                    final parts = text.split(':').map(int.tryParse).toList();
                    if (parts.length == 3 && !parts.contains(null)) {
                      final dt = DateTime(
                        day0.year,
                        day0.month,
                        day0.day,
                        parts[0]!,
                        parts[1]!,
                        parts[2]!,
                      );
                      final ms = dt.millisecondsSinceEpoch;
                      if (clock(ms) == text &&
                          ms >= start - start % 1000 &&
                          ms <= end) {
                        Navigator.pop(ctx, math.max(start, ms));
                        return;
                      }
                    }
                    update(() => error = 'Kies een tijd binnen de rit');
                  },
                  child: const Text('Toevoegen'),
                ),
              ],
            );
          },
        );
      },
    );
    if (t != null)
      await guard(() async {
        await api('manual', {'id': id, 't': t});
        await load();
      });
  }

  void showFall(Data f) async {
    final around = heart
        .where((p) => (p['t'] - f['t']).abs() <= 30000)
        .toList();
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            section('${clock(f["t"])}   /   ${f["status"]}'),
            hint(
              f['lat'] == null
                  ? 'Locatie onbekend'
                  : '${number(f["lat"], 6)}, ${number(f["lon"], 6)}   ± ${number(f["accuracy"], 0)} m',
            ),
            space(),
            stats({
              'Voor de val': '${number(f["speed"])} km/u',
              'Piek': '${number(f["peak"], 2)} g',
              'Rotatie': '${number(f["spin"])} rad/s',
              'Impact': '${f["impact"] ?? "—"} / 100',
              'Zekerheid': '${f["confidence"] ?? "—"} / 100',
              'Detector': f['version'] ?? '—',
            }),
            space(),
            hint('Impact beschrijft de beweging van de telefoon, geen letsel.'),
            if (around.isNotEmpty) ...[
              section('Hartslag ± 30 s'),
              heartPlot(around),
            ],
            if (f['config'] != null) ...[
              ExpansionTile(
                title: const Text('Gebruikte instellingen'),
                children: [SelectableText(f['config'])],
              ),
              OutlinedButton(
                onPressed: () => Navigator.pop(ctx, 'replay'),
                child: const Text('Herhaal met huidige instellingen'),
              ),
            ],
            space(),
            button(
              'Bevestigen',
              Icons.check,
              () => Navigator.pop(ctx, 'bevestigd'),
            ),
            space(10),
            button(
              'Onterecht gemeld',
              Icons.close,
              () => Navigator.pop(ctx, 'onjuist'),
              color: ice,
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'verwijder'),
              child: const Text('Verwijderen', style: TextStyle(color: coral)),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'verwijder' &&
        !await confirm(
          context,
          'Val verwijderen?',
          'Ook dit sensorvenster wordt verwijderd.',
        ))
      return;
    await guard(() async {
      if (choice == 'replay') {
        final Data result = await api('replay', {'id': f['id']});
        note(
          result['confidence'] == null
              ? 'Geen detectie binnen dit venster van ${number(result["span"] / 1000)} s. Een langer venster kan ontbreken.'
              : 'Opnieuw herkend • score ${result["confidence"]}/100',
        );
      } else {
        await api('review', {'id': f['id'], 'status': choice});
        await load();
      }
    });
  }

  Widget heartPlot(List<Data> samples) {
    final values = samples.map<int>((e) => e['bpm']);
    return box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Gem. ${number(values.reduce((a, b) => a + b) / samples.length, 0)}   •   max. ${values.reduce(math.max)} bpm',
          ),
          Plot([
            for (final p in samples)
              Offset(p['t'].toDouble(), p['bpm'].toDouble()),
          ], color: coral),
          hint(
            '${clock(samples.first["t"])} – ${clock(samples.last["t"])}   •   ${samples.length} metingen',
          ),
        ],
      ),
    );
  }

  void sync() async {
    if (await confirm(
      context,
      'Hartslag importeren?',
      'Lees alleen hartslag uit Samsung Health via Health Connect voor deze rit. Metingen worden lokaal opgeslagen. Een nieuwe niet-lege import vervangt de vorige.',
    )) {
      await guard(() async {
        final int n = await api('health', {'id': id});
        note(
          n == 0
              ? 'Geen metingen gevonden. Controleer Samsung Health en probeer later opnieuw.'
              : '$n metingen ingelezen',
        );
        await load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid = falls.where((f) => f['status'] != 'onjuist').length;
    final (runs, runFalls) = descents(points, falls);
    return Scaffold(
      appBar: AppBar(
        title: Text(date(ride['start'])),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Exporteren',
            icon: const Icon(Icons.ios_share),
            onSelected: (kind) => guard(() async {
              if (await api('export', {'id': id, 'kind': kind}))
                note('Export opgeslagen');
            }),
            itemBuilder: (_) => [
              for (final e in const {
                'gpx': 'Route • GPX',
                'csv': 'Vallen • CSV',
                'json': 'Vallen • JSON',
                'raw': 'Sensoren • CSV',
              }.entries)
                PopupMenuItem(value: e.key, child: Text(e.value)),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: !loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  hint(
                    '${clock(ride["start"])} – ${clock(ride["end"])}    •    ${duration(ride["duration"])} actief',
                  ),
                  section('Route'),
                  Track(points, falls, showFall),
                  space(8),
                  hint(
                    'Eigen GPS • wit start, blauw einde, oranje val. Knijp om te zoomen en tik op een val.',
                  ),
                  space(),
                  stats({
                    ...summary({
                      ...ride,
                      'falls': valid,
                      'hasAlt': points.any((p) => p['altitude'] != null),
                    }),
                    'Langst valvrij': duration(longest(ride, falls, gaps)),
                    'Vallen / afdaling': runs == 0
                        ? '—'
                        : number(runFalls / runs, 2),
                  }),
                  space(),
                  hint(
                    '$runs geschatte afdalingen op basis van GPS-hoogte. Tijd zonder betrouwbare snelheid blijft ongeclassificeerd.',
                  ),
                  if (points.any((p) => p['altitude'] != null)) ...[
                    section('Hoogte • m'),
                    box(
                      Column(
                        children: [
                          Plot([
                            for (final p in points)
                              if (p['altitude'] != null)
                                Offset(p['t'].toDouble(), p['altitude']),
                          ], color: ice),
                          hint(
                            'Min. ${number(points.map((p) => p["altitude"]).whereType<num>().reduce(math.min), 0)}   •   max. ${number(points.map((p) => p["altitude"]).whereType<num>().reduce(math.max), 0)}',
                          ),
                        ],
                      ),
                    ),
                  ],
                  section('Vallen   /   $valid'),
                  for (final f in falls)
                    ListTile(
                      onTap: () => showFall(f),
                      leading: Icon(
                        Icons.adjust,
                        color: f['status'] == 'onjuist' ? muted : coral,
                      ),
                      title: Text('${clock(f["t"])}  •  ${f["status"]}'),
                      subtitle: Text(
                        '${number(f["speed"])} km/u    ${number(f["peak"])} g    impact ${f["impact"] ?? "—"}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  button('Val toevoegen', Icons.add, manual),
                  section('Hartslag'),
                  hint(
                    'Achteraf via Samsung Health en Health Connect. Geen liveverbinding.',
                  ),
                  space(),
                  if (heart.isNotEmpty) heartPlot(heart),
                  space(),
                  button(
                    'Hartslag synchroniseren',
                    Icons.favorite_outline,
                    sync,
                    color: ice,
                  ),
                  if (gaps.isNotEmpty)
                    ExpansionTile(
                      title: Text('Onderbrekingen • ${gaps.length}'),
                      children: [
                        for (final g in gaps)
                          ListTile(
                            title: Text(g['reason']),
                            subtitle: Text(clock(g['t'])),
                          ),
                      ],
                    ),
                  space(36),
                ],
              ),
      ),
    );
  }
}
