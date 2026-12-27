import 'dart:async';
import 'package:flutter/material.dart';
import 'common.dart';
import 'details.dart';
import 'settings.dart';

void main() => runApp(const Snowfall());

class Snowfall extends StatelessWidget {
  const Snowfall({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Snowfall',
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: messenger,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: night,
      colorScheme: ColorScheme.fromSeed(
        seedColor: mint,
        brightness: Brightness.dark,
        surface: night,
        primary: mint,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: panel,
        indicatorColor: Color(0xff215954),
      ),
      listTileTheme: const ListTileThemeData(minVerticalPadding: 14),
    ),
    home: const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int tab = 0;
  Data live = {};
  List<Data> rides = [];
  Timer? timer;
  bool busy = false, polling = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          (live['id'] != null || busy))
        refresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> refresh() async {
    if (polling) return;
    polling = true;
    try {
      await guard(() async {
        final Data s = await api('status');
        final wasLive = live['id'] != null;
        if (s['id'] == null) {
          rides = (await api('rides') as List).cast<Data>();
          if (wasLive) tab = 1;
        }
        if (mounted) setState(() => live = s);
      });
    } finally {
      polling = false;
    }
  }

  void action(String name) async {
    if (busy) return;
    if (name == 'stop' &&
        !await confirm(
          context,
          'Rit afsluiten?',
          'De rit wordt lokaal opgeslagen.',
        ))
      return;
    if (!mounted) return;
    setState(() => busy = true);
    await guard(() async {
      await api(name);
      for (int i = 0; i < 15; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await refresh();
        if ((name == 'start' && live['id'] != null) ||
            (name == 'stop' && live['id'] == null) ||
            (name == 'pause' && live['paused'] == true) ||
            (name == 'resume' && live['paused'] == false))
          break;
      }
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> open(Data r) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => Details(r)),
    );
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final active = live['id'] != null;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.landscape_rounded, size: 34, color: mint),
            SizedBox(width: 8),
            Text(
              'SNOWFALL',
              style: TextStyle(
                letterSpacing: 3,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sensoren',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const Sensors()),
            ),
            icon: const Icon(Icons.monitor_heart_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: active
            ? recording()
            : switch (tab) {
                0 => dashboard(),
                1 => history(),
                _ => const Tuning(),
              },
      ),
      bottomNavigationBar: active
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  label: 'Overzicht',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history),
                  label: 'Logboek',
                ),
                NavigationDestination(
                  icon: Icon(Icons.tune),
                  label: 'Instellingen',
                ),
              ],
            ),
    );
  }

  Widget dashboard() {
    final km = rides.fold<double>(0, (n, r) => n + r['distance'] / 1000);
    final falls = rides.fold<int>(0, (n, r) => n + (r['falls'] as int));
    double? best(String key) {
      final nums = rides.map((r) => r[key]).whereType<num>();
      return nums.isEmpty
          ? null
          : nums.reduce((a, b) => a > b ? a : b).toDouble();
    }

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (live['error'] != null)
          Text(live['error'], style: const TextStyle(color: coral)),
        ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: CustomPaint(
            painter: _Ridge(),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'JE SEIZOEN   /   ALLE RITTEN',
                    style: TextStyle(
                      letterSpacing: 1.6,
                      color: mint,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  space(12),
                  FittedBox(
                    child: Text(
                      '${number(km)} km',
                      style: const TextStyle(
                        fontSize: 50,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -2,
                      ),
                    ),
                  ),
                  Text('${rides.length} ritten  •  $falls vallen'),
                  space(76),
                  SizedBox(
                    width: double.infinity,
                    child: button(
                      busy ? 'Even geduld…' : 'Start rit',
                      Icons.play_arrow_rounded,
                      busy ? null : () => action('start'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        space(12),
        hint(
          'Start buiten met precieze locatie. Laat je telefoon in dezelfde zak.',
        ),
        section('Op de piste'),
        stats({
          'Vallen / km': number(km > 0 ? falls / km : null, 2),
          'Topsnelheid': '${number(best("top"))} km/u',
          'Hoogste piek': '${number(best("peak"))} g',
          'Snelste val': '${number(best("fastest"))} km/u',
        }),
        if (rides.isNotEmpty) ...[section('Laatste rit'), tile(rides.first)],
        space(),
        hint(
          'Impact meet telefoonbeweging. Geen medische beoordeling of noodmelding.',
        ),
      ],
    );
  }

  Widget tile(Data r) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: panel,
      borderRadius: BorderRadius.circular(18),
      child: ListTile(
        onTap: () => open(r),
        title: Text('${date(r["start"])}   ${clock(r["start"])}'),
        subtitle: Text(
          '${number(r["distance"] / 1000, 2)} km   •   ${r["falls"]} vallen\n${duration(r["duration"])}   •   ${r["state"]}',
        ),
        leading: const Icon(Icons.snowboarding, color: mint),
        trailing: const Icon(Icons.chevron_right),
      ),
    ),
  );
  Widget history() {
    final days = <String, List<num>>{};
    for (final r in rides.reversed) {
      final d = days.putIfAbsent(date(r['start']), () => [0, 0]);
      d[0] += r['falls'];
      d[1] += r['distance'] / 1000;
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        section('Snowboarddagen'),
        if (days.isEmpty)
          hint(
            'Na je eerste rit zie je hier je route, vallen en dagvergelijking.',
          ),
        if (days.isNotEmpty)
          box(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                hint('Vallen per dag   •   oudste links'),
                Plot([
                  for (final e in days.values.indexed)
                    Offset(e.$1.toDouble(), e.$2.first.toDouble()),
                ], color: coral),
                for (final e in days.entries.toList().reversed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      '${e.key}    ${number(e.value[1])} km    ${e.value[0]} vallen',
                    ),
                  ),
              ],
            ),
          ),
        section('Alle ritten'),
        ...rides.map(tile),
      ],
    );
  }

  Widget recording() {
    final paused = live['paused'] == true;
    Widget signal(String label, String key) => Text(
      '● $label',
      style: TextStyle(
        color: live[key] == true ? mint : coral,
        fontWeight: FontWeight.bold,
      ),
    );
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Center(
                child: Text(
                  '${paused ? "PAUZE" : "OPNAME"}    ${duration(live["duration"])}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                    color: paused ? coral : mint,
                  ),
                ),
              ),
              Center(
                child: Text(
                  number(live['speed']),
                  style: const TextStyle(
                    fontSize: 84,
                    fontWeight: FontWeight.w900,
                    height: 1.2,
                  ),
                ),
              ),
              Center(
                child: hint(
                  'km/u    •    ${number(live["altitude"], 0)} m hoogte',
                ),
              ),
              space(22),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 15,
                runSpacing: 10,
                children: [
                  signal('Service', 'service'),
                  if (!paused) ...[
                    signal('GPS', 'gps'),
                    signal('Accel', 'acc'),
                    signal('Gyro', 'gyro'),
                  ],
                ],
              ),
              if (live['notifications'] != true)
                hint('Meldingen uit. Schakel ze in via de apprechten.'),
              space(),
              stats(summary(live)),
              space(),
              hint(
                'Oranje betekent geen recent signaal. Een val verschijnt na het meetvenster.',
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: button(
                  paused ? 'Hervat' : 'Pauze',
                  paused ? Icons.play_arrow : Icons.pause,
                  busy ? null : () => action(paused ? 'resume' : 'pause'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: button(
                  'Stop',
                  Icons.stop,
                  busy ? null : () => action('stop'),
                  color: coral,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Ridge extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff16374b), Color(0xff286264)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(rect),
    );
    canvas.drawCircle(
      Offset(s.width * .81, s.height * .27),
      34,
      Paint()..color = const Color(0xfffbc08a),
    );
    for (var i = 0; i < 3; i++) {
      final path = Path()..moveTo(0, s.height);
      for (final p in [
        const Offset(0, .61),
        const Offset(.19, .46),
        const Offset(.33, .56),
        const Offset(.63, .24),
        const Offset(.72, .38),
        const Offset(.8, .33),
        const Offset(1, .51),
      ]) {
        path.lineTo(
          p.dx * s.width,
          (p.dy + i * .12 + (i == 1 ? p.dx * .06 : 0)) * s.height,
        );
      }
      path.lineTo(s.width, s.height);
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..color = [
            const Color(0xff80bfc7),
            const Color(0xff296076),
            const Color(0xff103041),
          ][i],
      );
    }
  }

  @override
  bool shouldRepaint(_Ridge old) => false;
}
