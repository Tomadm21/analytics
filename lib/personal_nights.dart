/// Personal, retrospective estimates. Scores from other devices are labels,
/// never physiological observations. No prediction feeds the training data.
library;

import 'dart:math' as math;
import 'onehz.dart' show median;

typedef NightFit = ({
  double score,
  int tested,
  double error,
  double baseline,
  int nights
});
typedef _Sample = ({List<double> x, double y});

/// A local calendar label is represented by its ordinal, not an instant.
class ReferenceNight {
  final int day;
  final double? hrv, pulse, respiration, minutes, efficiency, need;
  final double? recovery, performance;
  const ReferenceNight(this.day,
      {this.hrv,
      this.pulse,
      this.respiration,
      this.minutes,
      this.efficiency,
      this.need,
      this.recovery,
      this.performance});

  List<double>? _features(bool sleep) {
    final t = minutes;
    if (t == null || !(t >= 180 && t <= 960)) return null;
    if (sleep) {
      final e = efficiency, n = need;
      if (e == null ||
          n == null ||
          !(e > 0 && e <= 100 && n >= 180 && n <= 960)) return null;
      return [math.min(t / n, 1.0), e, t];
    }
    final h = hrv, p = pulse, r = respiration;
    if (h == null ||
        p == null ||
        r == null ||
        !(h >= 1 && h <= 500 && p >= 25 && p <= 150 && r >= 5 && r <= 40))
      return null;
    return [math.log(h), p, r, t];
  }
}

/// Compare the 15 closest prior nights in standard deviation units. Recent
/// medians translate device-specific changes onto the scale of the export.
/// Time asleep is absolute. Engineering gates are not clinical thresholds.
NightFit? estimatePersonalNight({
  required ReferenceNight current,
  required List<ReferenceNight> history,
  required bool sleep,
  List<List<double>> localVitals = const [],
}) {
  final query = current._features(sleep);
  if (query == null) return null;
  final n = localVitals.length;
  if (!sleep &&
      (n < 5 ||
          n > 28 ||
          localVitals.any((v) => v.length != 3 || v.any((x) => !x.isFinite))))
    return null;
  final samples = <int, _Sample>{};
  for (final row in history) {
    if (row.day >= current.day || row.day < current.day - 365) continue;
    final y = sleep ? row.performance : row.recovery;
    final x = row._features(sleep);
    if (x == null || y == null || !(y >= (sleep ? 0 : 1) && y <= 100)) continue;
    if (samples.containsKey(row.day)) return null;
    samples[row.day] = (x: x, y: y);
  }
  final dates = samples.keys.toList()..sort();
  if (dates.length < 180 || current.day - dates.last > 28) return null;
  final rows = [for (final d in dates) samples[d]!];

  double? predict(int stop, List<double> x, {bool live = false}) {
    final q = [...x];
    final variance = <double>[];
    for (var k = 0; k < q.length; k++) {
      final values = [for (var i = 0; i < stop; i++) rows[i].x[k]];
      final mean = values.reduce((a, b) => a + b) / stop;
      final v =
          values.fold<double>(0, (s, a) => s + (a - mean) * (a - mean)) / stop;
      if (!v.isFinite || v <= 1e-10) return null;
      variance.add(v);
      if (!sleep && k < 3) {
        final local = live
            ? [for (final a in localVitals) a[k]]
            : values.sublist(stop - n);
        q[k] += median(values.sublist(stop - 30))! - median(local)!;
      }
    }
    final distances = <(double, int)>[];
    for (var i = 0; i < stop; i++) {
      var d = 0.0;
      for (var k = 0; k < q.length; k++) {
        final delta = q[k] - rows[i].x[k];
        d += delta * delta / variance[k];
      }
      distances.add((d, i));
    }
    distances.sort(
        (a, b) => a.$1 == b.$1 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1));
    // Refuse to extrapolate when even nearby examples are unlike tonight.
    if (distances[14].$1 > q.length * 2) return null;
    return distances.take(15).fold<double>(0, (s, p) => s + rows[p.$2].y) / 15;
  }

  final score = predict(rows.length, query, live: true);
  if (score == null) return null;
  var error = 0.0, base = 0.0, tested = 0;
  // Walk forward, training only on dates preceding each held-out outcome.
  for (var i = rows.length - 60; i < rows.length; i++) {
    if (dates[i] - dates[i - 1] > 28) continue;
    final estimate = predict(i, rows[i].x);
    if (estimate == null) continue;
    final typical = median([for (var j = i - 30; j < i; j++) rows[j].y])!;
    base += (typical - rows[i].y).abs();
    error += (estimate - rows[i].y).abs();
    tested++;
  }
  if (tested < 45 || error >= base * .9 || error / tested > (sleep ? 10 : 15))
    return null;
  return (
    score: score,
    tested: tested,
    error: error / tested,
    baseline: base / tested,
    nights: rows.length
  );
}
