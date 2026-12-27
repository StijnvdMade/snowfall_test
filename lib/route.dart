import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'common.dart';

/// Local equirectangular projection. North is up. No external tile requests.
class Track extends StatelessWidget {
  final List<Data> points, falls;
  final ValueChanged<Data> onFall;
  const Track(this.points, this.falls, this.onFall, {super.key});
  @override
  Widget build(BuildContext context) {
    final markers = falls
        .where((f) => f['lat'] != null && f['status'] != 'onjuist')
        .toList();
    if (points.isEmpty && markers.isEmpty)
      return box(hint('Geen bruikbare GPS-punten.'));
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(
        color: panel,
        child: SizedBox(
          height: 310,
          child: LayoutBuilder(
            builder: (_, c) {
              final painter = _TrackPainter(points, markers, c.biggest);
              return InteractiveViewer(
                maxScale: 12,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (event) {
                    Data? best;
                    var distance = 28.0;
                    for (final f in markers) {
                      final d =
                          (painter.project(f) - event.localPosition).distance;
                      if (d < distance) {
                        distance = d;
                        best = f;
                      }
                    }
                    if (best != null) onFall(best);
                  },
                  child: CustomPaint(size: c.biggest, painter: painter),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  final List<Data> points, falls;
  final Size size;
  late final double lon, lat, widthFactor, scale;
  late final Offset center;
  _TrackPainter(this.points, this.falls, this.size) {
    final first = points.firstOrNull ?? falls.first;
    lon = first['lon'];
    lat = first['lat'];
    widthFactor = 111320 * math.cos(lat * math.pi / 180);
    double minX = 0, maxX = 0, minY = 0, maxY = 0;
    for (final p in points.followedBy(falls)) {
      final v = meters(p);
      minX = math.min(minX, v.dx);
      maxX = math.max(maxX, v.dx);
      minY = math.min(minY, v.dy);
      maxY = math.max(maxY, v.dy);
    }
    center = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    scale = math.min(
      (size.width - 54) / math.max(30, maxX - minX),
      (size.height - 60) / math.max(30, maxY - minY),
    );
  }
  Offset meters(Data p) =>
      Offset((p['lon'] - lon) * widthFactor, (lat - p['lat']) * 111320);
  Offset project(Data p) =>
      (meters(p) - center) * scale + size.center(Offset.zero);
  @override
  void paint(Canvas canvas, Size size) {
    double grid = 1;
    while (grid * scale < 42) {
      grid *= 2;
    }
    final line = Paint()..color = muted.withAlpha(35);
    for (double x = 0; x < size.width; x += grid * scale) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (double y = 0; y < size.height; y += grid * scale) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    final path = Path();
    dynamic segment;
    for (final p in points) {
      final v = project(p);
      if (p['segment'] != segment) {
        path.moveTo(v.dx, v.dy);
        segment = p['segment'];
      } else {
        path.lineTo(v.dx, v.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = mint
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
    if (points.isNotEmpty) {
      canvas.drawCircle(
        project(points.first),
        6,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(project(points.last), 5, Paint()..color = ice);
    }
    for (final f in falls) {
      canvas.drawCircle(project(f), 10, Paint()..color = night);
      canvas.drawCircle(project(f), 7, Paint()..color = coral);
    }
    final label = TextPainter(
      text: TextSpan(
        text: '↑ N   ·   raster ${grid.toInt()} m',
        style: const TextStyle(color: muted, fontSize: 12),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, const Offset(12, 9));
  }

  @override
  bool shouldRepaint(_TrackPainter old) => true;
}
