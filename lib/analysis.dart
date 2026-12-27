import 'dart:math' as math;
import 'common.dart';

/// Active time only, excluding explicitly recorded pauses.
int longest(Data ride, List<Data> events, List<Data> gaps) {
  int start = ride['start'], end = ride['end'];
  int best = 0;
  final pauses = <(int, int)>[];
  int? pause;
  for (final g in gaps) {
    if (g['reason'] == 'Pauze') pause = g['t'];
    if (g['reason'] == 'Hervat' && pause != null) {
      pauses.add((pause, g['t']));
      pause = null;
    }
  }
  if (pause != null) pauses.add((pause, end));
  for (final time in [
    ...events.where((f) => f['status'] != 'onjuist').map<int>((e) => e['t']),
    end,
  ]) {
    var span = time - start;
    for (final (a, b) in pauses) {
      span -= math.max(0, math.min(time, b) - math.max(start, a));
    }
    best = math.max(best, span);
    start = time;
  }
  return math.min(best, ride['duration'] as int);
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
