import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const mint = Color(0xff70f5ce);
const coral = Color(0xffff906d);
const ice = Color(0xff91baff);
const night = Color(0xff08131e);
const panel = Color(0xff122332);
const muted = Color(0xffa4b9ca);
const channel = MethodChannel('snowfall');
typedef Data = Map<dynamic, dynamic>;
Future<dynamic> api(String action, [Data? args]) =>
    channel.invokeMethod(action, args);
final messenger = GlobalKey<ScaffoldMessengerState>();
void note(String text) {
  messenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<void> guard(Future<void> Function() task) async {
  try {
    await task();
  } on PlatformException catch (e) {
    note(e.message ?? e.code);
  }
}

String number(num? n, [int decimals = 1]) =>
    n?.toStringAsFixed(decimals) ?? '—';
String two(int n) => n.toString().padLeft(2, '0');
String duration(int ms) {
  final d = Duration(milliseconds: ms);
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

String clock(int epoch) {
  final d = DateTime.fromMillisecondsSinceEpoch(epoch);
  return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

String date(int epoch) {
  final d = DateTime.fromMillisecondsSinceEpoch(epoch);
  return '${two(d.day)}-${two(d.month)}-${d.year}';
}

num? average(Data ride) =>
    ride['moving'] > 0 ? ride['distance'] * 3600 / ride['moving'] : null;
Widget space([double h = 16]) => SizedBox(height: h);
Widget section(String text) => Padding(
  padding: const EdgeInsets.only(top: 22, bottom: 12),
  child: Text(
    text,
    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
  ),
);
Widget hint(String text) =>
    Text(text, style: const TextStyle(color: muted, height: 1.45));
Widget box(Widget child, {Color color = panel}) => Container(
  width: double.infinity,
  padding: const EdgeInsets.all(18),
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(22),
  ),
  child: child,
);
Widget button(
  String text,
  IconData icon,
  VoidCallback? onTap, {
  Color color = mint,
}) => FilledButton.icon(
  style: FilledButton.styleFrom(
    backgroundColor: color,
    foregroundColor: night,
    minimumSize: const Size(0, 58),
    textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
  ),
  onPressed: onTap,
  icon: Icon(icon),
  label: Text(text),
);
Widget stats(Map<String, String> values) => LayoutBuilder(
  builder: (_, c) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      for (final e in values.entries)
        SizedBox(
          width: (c.maxWidth - 10) / 2,
          child: box(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                hint(e.key),
                space(5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    e.value,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 23,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  ),
);
Map<String, String> summary(Data r) => {
  'Afstand': '${number(r["distance"] / 1000, 2)} km',
  'Vallen': '${r["falls"]}',
  'In beweging': duration(r['moving']),
  'Stil': duration(r['still']),
  'Gem. bewegend': '${number(average(r))} km/u',
  'Maximum': '${number(r["top"])} km/u',
  'Gestegen': r['hasAlt'] == true ? '${number(r["gain"], 0)} m' : '—',
  'Gedaald': r['hasAlt'] == true ? '${number(r["loss"], 0)} m' : '—',
};
Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuleren'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Doorgaan'),
          ),
        ],
      ),
    ) ??
    false;

class Plot extends StatelessWidget {
  final List<Offset> data;
  final Color color;
  final double height;
  const Plot(this.data, {super.key, this.color = mint, this.height = 100});
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: data.isEmpty
        ? Center(child: hint('Geen metingen'))
        : CustomPaint(painter: _Curve(data, color)),
  );
}

class _Curve extends CustomPainter {
  final List<Offset> data;
  final Color color;
  _Curve(this.data, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    double minY = data.first.dy, maxY = minY;
    for (final p in data) {
      if (p.dy > maxY) maxY = p.dy;
      if (p.dy < minY) minY = p.dy;
    }
    final start = data.first.dx, end = data.last.dx;
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()..color = muted.withAlpha(55),
      );
    }
    final path = Path();
    for (var i = 0; i < data.length; i++) {
      final p = data[i];
      final x = end == start
          ? size.width / 2
          : (p.dx - start) * size.width / (end - start);
      final y = maxY == minY
          ? size.height / 2
          : 5 + (maxY - p.dy) * (size.height - 10) / (maxY - minY);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      if (data.length < 60)
        canvas.drawCircle(Offset(x, y), 2, Paint()..color = color);
    }
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(_Curve old) => true;
}
