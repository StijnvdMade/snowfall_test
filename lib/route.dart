import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:latlong2/latlong.dart';

import 'common.dart';

/// Project only measured coordinates. Never bridge a pause or a GPS gap.
class TrackGeometry {
  final segments = <List<LatLng>>[];
  final events = <(LatLng, Data)>[];
  LatLngBounds? bounds;

  final bool focused;

  factory TrackGeometry.atFall(List<Data> points, Data fall) {
    final nearby = points
        .where((p) => (p['t'] - fall['t']).abs() <= 30000)
        .toList();
    return TrackGeometry(nearby, [fall], focused: true);
  }

  TrackGeometry(List<Data> points, List<Data> falls, {this.focused = false}) {
    LatLng? include(Data row) {
      final lat = row['lat'], lon = row['lon'];
      if (lat is! num ||
          lon is! num ||
          !lat.isFinite ||
          !lon.isFinite ||
          lat.abs() > 85.05112878 ||
          lon.abs() > 180)
        return null;
      final p = LatLng(lat.toDouble(), lon.toDouble());
      bounds ??= LatLngBounds(p, p);
      bounds!.extend(p);
      return p;
    }

    Object? segment;
    bool split = true;
    for (final row in points) {
      final p = include(row);
      if (p == null) {
        split = true;
        continue;
      }
      if (split || segment != row['segment']) segments.add([]);
      segment = row['segment'];
      split = false;
      segments.last.add(p);
    }
    for (final row in falls) {
      if (!focused && row['status'] == 'onjuist') continue;
      final p = include(row);
      if (p != null) events.add((p, row));
    }
    if (focused && events.isEmpty) bounds = null;
  }

  CameraFit get fit => CameraFit.bounds(
    bounds: bounds!,
    padding: const EdgeInsets.fromLTRB(40, 56, 40, 52),
    maxZoom: 18,
  );
}

class Track extends StatefulWidget {
  final TrackGeometry track;
  final ValueChanged<Data>? onFall;
  final bool online;
  final http.Client Function()? tileClient;
  final bool expanded;
  const Track(
    this.track,
    this.onFall, {
    super.key,
    required this.online,
    this.tileClient,
    this.expanded = false,
  });

  @override
  State<Track> createState() => _TrackState();
}

class _TrackState extends State<Track> {
  final controller = MapController();
  int attempt = 0;
  bool failed = false;

  @override
  void didUpdateWidget(Track oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.online) failed = false;
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Marker dot(LatLng p, Color color, {Data? fall}) {
    final size = fall == null ? 16.0 : 21.0;
    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(width: 3, color: night),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 3)],
      ),
    );
    return Marker(
      point: p,
      width: 46,
      height: 46,
      child: fall == null || widget.onFall == null
          ? IgnorePointer(child: Center(child: circle))
          : Semantics(
              label: 'Val om ${clock(fall["t"])}',
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onFall!(fall),
                child: Center(child: circle),
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final segments = track.segments;
    if (track.bounds == null) return box(hint('Geen bruikbare GPS-punten.'));
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        fit: StackFit.expand,
        children: [
          FlutterMap(
            mapController: controller,
            options: MapOptions(
              initialCameraFit: track.focused ? null : track.fit,
              initialCenter: track.focused
                  ? track.events.single.$1
                  : track.bounds!.center,
              initialZoom: 17,
              minZoom: 1,
              maxZoom: 21,
              backgroundColor: panel,
              interactionOptions: InteractionOptions(
                flags: widget.expanded
                    ? InteractiveFlag.all & ~InteractiveFlag.rotate
                    : InteractiveFlag.pinchZoom |
                          InteractiveFlag.pinchMove |
                          InteractiveFlag.doubleTapZoom,
              ),
            ),
            children: [
              const _Grid(),
              if (widget.online)
                _Tiles(
                  key: ValueKey(attempt),
                  clientFactory: widget.tileClient,
                  onFailure: () {
                    if (mounted && widget.online && !failed)
                      setState(() => failed = true);
                  },
                ),
              if (track.focused && track.events.single.$2['accuracy'] is num)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: track.events.single.$1,
                      radius: track.events.single.$2['accuracy'].toDouble(),
                      useRadiusInMeter: true,
                      color: coral.withAlpha(40),
                      borderColor: coral,
                      borderStrokeWidth: 1,
                    ),
                  ],
                ),
              PolylineLayer(
                polylines: [
                  for (final path in segments)
                    if (path.length > 1)
                      Polyline(
                        points: path,
                        strokeWidth: 4.5,
                        color: mint,
                        borderColor: night,
                        borderStrokeWidth: 2,
                      ),
                ],
              ),
              MarkerLayer(
                markers: [
                  if (!track.focused && segments.isNotEmpty) ...[
                    dot(segments.first.first, Colors.white),
                    dot(segments.last.last, ice),
                  ],
                  for (final (point, fall) in track.events)
                    dot(point, coral, fall: fall),
                ],
              ),
            ],
          ),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton.filled(
              tooltip: track.focused ? 'Naar val' : 'Hele route',
              onPressed: () {
                if (track.focused) {
                  controller.move(track.events.single.$1, 17);
                } else {
                  controller.fitCamera(track.fit);
                }
              },
              icon: const Icon(Icons.center_focus_strong),
              style: IconButton.styleFrom(
                backgroundColor: night,
                foregroundColor: mint,
              ),
            ),
          ),
          if (widget.online && failed)
            Positioned(
              left: 8,
              top: 8,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: night,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => setState(() {
                  failed = false;
                  attempt++;
                }),
                icon: const Icon(Icons.refresh),
                label: const Text('Kaart opnieuw laden'),
              ),
            ),
          if (widget.online)
            Align(
              alignment: Alignment.bottomRight,
              child: Material(
                color: night,
                child: InkWell(
                  onTap: () => guard(() async {
                    await api('mapCredits');
                  }),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text(
                      '© OpenStreetMap contributors',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One client per mounted tile layer. Dispose outstanding requests on exit.
/// The disk cache respects server freshness and conditional requests.
class _Tiles extends StatefulWidget {
  final VoidCallback onFailure;
  final http.Client Function()? clientFactory;
  const _Tiles({super.key, required this.onFailure, this.clientFactory});
  @override
  State<_Tiles> createState() => _TilesState();
}

class _TilesState extends State<_Tiles> {
  late final client = _TileClient(
    widget.clientFactory?.call() ??
        IOClient(
          HttpClient()
            ..connectionTimeout = const Duration(seconds: 7)
            ..idleTimeout = const Duration(seconds: 10)
            ..maxConnectionsPerHost = 3,
        ),
    () {
      if (mounted) widget.onFailure();
    },
  );
  late final provider = NetworkTileProvider(
    headers: {
      'User-Agent':
          'Snowfall/1.1 (nl.stijn.snowfall; https://github.com/StijnvdMade/snowfall_test)',
    },
    httpClient: client,
    silenceExceptions: true,
    attemptDecodeOfHttpErrorResponses: false,
    cachingProvider: widget.clientFactory == null
        ? BuiltInMapCachingProvider.getOrCreateInstance(
            maxCacheSize: 100 * 1024 * 1024,
          )
        : const DisabledMapCachingProvider(),
  );

  @override
  void dispose() {
    client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TileLayer(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'nl.stijn.snowfall',
    tileProvider: provider,
    panBuffer: 0,
    maxNativeZoom: 19,
    evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
  );
}

/// Abort stalled downloads without cancelling other visible tiles.
class _TileClient extends http.BaseClient {
  final http.Client delegate;
  final VoidCallback unavailable;
  _TileClient(this.delegate, this.unavailable);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final abort = Completer<void>();
    final timeout = Timer(const Duration(seconds: 12), () {
      unavailable();
      abort.complete();
    });
    final outgoing = http.AbortableRequest(
      'GET',
      request.url,
      abortTrigger: Future.any([
        abort.future,
        if (request is http.Abortable && request.abortTrigger != null)
          request.abortTrigger!,
      ]),
    )..headers.addAll(request.headers);
    try {
      final result = await delegate.send(outgoing);
      final bytes = await result.stream.toBytes();
      if (result.statusCode != 200 && result.statusCode != 304) unavailable();
      return http.StreamedResponse(
        Stream.value(bytes),
        result.statusCode,
        headers: result.headers,
        contentLength: bytes.length,
      );
    } on http.RequestAbortedException {
      rethrow;
    } catch (_) {
      unavailable();
      rethrow;
    } finally {
      timeout.cancel();
    }
  }

  @override
  void close() => delegate.close();
}

/// Drawn below the tiles so missing images cannot hide the recorded route.
class _Grid extends StatelessWidget {
  const _Grid();
  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final perPixel =
        40075016.686 *
        math.cos(camera.center.latitude * math.pi / 180) /
        camera.getWorldWidthAtZoom();
    final meters = math
        .pow(2, (math.log(perPixel * 45) / math.ln2).ceil())
        .toDouble();
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _GridPainter(camera.pixelOrigin, meters / perPixel, meters),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  final Offset origin;
  final double spacing, meters;
  _GridPainter(this.origin, this.spacing, this.meters);
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()..color = muted.withAlpha(35);
    for (double x = -origin.dx % spacing; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (double y = -origin.dy % spacing; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    final label = TextPainter(
      text: TextSpan(
        text: '↑ N   ·   raster ≈ ${meters.round()} m',
        style: const TextStyle(color: muted, fontSize: 12),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, const Offset(12, 9));
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.origin != origin || old.spacing != spacing || old.meters != meters;
}
