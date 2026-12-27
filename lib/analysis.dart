import 'dart:math' as math;
import 'common.dart';

/// A GPS or sensor outage does not stop the activity clock. A user pause does.
int activeAt(Data ride, List<Data> gaps, int time) {
  final start = ride['start'] as int;
  final instant = time.clamp(start, ride['end'] as int).toInt();
  int? pausedAt;
  var active = instant - start;
  for (final g in gaps) {
    final t = g['t'] as int;
    if (t > instant) break;
    if (g['reason'] == 'Pauze') pausedAt ??= t;
    if (g['reason'] == 'Hervat' && pausedAt != null) {
      active -= t - pausedAt;
      pausedAt = null;
    }
  }
  if (pausedAt != null) active -= instant - pausedAt;
  return active.clamp(0, ride['duration'] as int).toInt();
}

int longest(Data ride, List<Data> events, List<Data> gaps) {
  int previous = 0, best = 0;
  for (final f in events) {
    if (f['status'] == 'onjuist') continue;
    final now = activeAt(ride, gaps, f['t']);
    best = math.max(best, now - previous);
    previous = now;
  }
  return math.max(best, (ride['duration'] as int) - previous);
}

/// An estimated run needs 40 m net descent. A 25 m climb ends it.
(int, int) descents(List<Data> points, List<Data> falls) {
  int runs = 0, count = 0;
  Data? top, bottom;
  void finish() {
    if (top != null &&
        bottom != null &&
        top!['altitude'] - bottom!['altitude'] >= 40) {
      runs++;
      count += falls
          .where(
            (f) =>
                f['status'] != 'onjuist' &&
                f['t'] >= top!['t'] &&
                f['t'] <= bottom!['t'],
          )
          .length;
    }
    top = null;
    bottom = null;
  }

  for (final p in points) {
    if (p['altitude'] == null) continue;
    if (top != null && top!['segment'] != p['segment']) finish();
    if (bottom != null && p['altitude'] - bottom!['altitude'] >= 25) finish();
    if (top == null || p['altitude'] > top!['altitude']) {
      top = p;
      bottom = p;
    }
    if (p['altitude'] < bottom!['altitude']) bottom = p;
  }
  finish();
  return (runs, count);
}
