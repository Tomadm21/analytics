/// Local estimates, separate from the legacy 30-minute trough and session
/// RMSSD. No weights or constants have been fitted to an individual score.
library;

import 'dart:math' as math;
import 'onehz.dart';

typedef RecoveryNight = ({
  double pulse,
  double? hrv,
  int windows,
  int hrvWindows
});

/// Overlapping windows are for smoothing, never counted as independent
/// nights. Only full sleep windows can contribute. Weight later windows
/// up to twice as much as early ones, with a modest deep-sleep preference
/// only when staging is usable. These weights are engineering choices.
RecoveryNight? recoveryNight({
  required int onset,
  required int end,
  required List<String> stages,
  required List<int> seconds,
  required List<int> hr,
  required List<double> rr,
  required List<double> beatMs,
  required bool useDepth,
  required bool sessionHrvAccepted,
}) {
  final duration = end - onset;
  if (onset <= 0 ||
      duration < 10800 ||
      duration > 86400 ||
      hr.length != seconds.length ||
      stages.length < duration - 1 ||
      seconds.length < 1800) return null;
  final pulse = List<int>.filled(duration, 0);
  for (var i = 0; i < seconds.length; i++) {
    final k = seconds[i] - onset;
    if (k < 0 || k >= duration) continue;
    if (hr[i] >= 25 && hr[i] <= 220) pulse[k] = hr[i];
  }
  var allowHrv =
      sessionHrvAccepted && rr.length == beatMs.length && rr.isNotEmpty;
  if (allowHrv) {
    for (var i = 0; i < beatMs.length; i++) {
      if (!rr[i].isFinite ||
          !beatMs[i].isFinite ||
          i > 0 && beatMs[i] < beatMs[i - 1]) {
        allowHrv = false;
        break;
      }
    }
  }
  var total = 0.0, weight = 0.0, variability = 0.0, hrvWeight = 0.0;
  var windows = 0, hrvWindows = 0, left = 0, right = 0;
  // Distinct seconds, so repeated offsets cannot inflate coverage.
  var pulseUntil = 0, rrUntil = 0, pulseCoverage = 0, rrSeconds = 0;
  for (var a = 0; a + 300 <= duration && a + 300 <= stages.length; a += 30) {
    var deep = 0, sum = 0, n = 0;
    for (var i = a; i < a + 300; i++) {
      final stage = stages[i];
      if (stage != 'light' &&
          stage != 'nrem' &&
          stage != 'rem' &&
          stage != 'deep') {
        n = 0;
        break;
      }
      if (stage == 'deep') deep++;
      if (pulse[i] > 0) {
        sum += pulse[i];
        n++;
      }
    }
    if (n < 270) continue;
    final w = (1 + (a + 150) / duration) * (useDepth ? 1 + deep / 600 : 1);
    total += w * sum / n;
    weight += w;
    windows++;
    pulseCoverage += a + 300 - math.max(pulseUntil, a);
    pulseUntil = a + 300;
    if (!allowHrv) continue;
    final start = onset + a;
    while (left < beatMs.length && beatMs[left] < start * 1000) {
      left++;
    }
    right = math.max(right, left);
    while (right < beatMs.length && beatMs[right] < (start + 300) * 1000) {
      right++;
    }
    if (right - left < 2 || beatMs[right - 1] - beatMs[left] < 270000) continue;
    // Session coverage requires a longer span. For a five-minute window
    // check the elapsed time represented by plausible intervals directly.
    var capturedMs = 0.0;
    for (var i = left; i < right; i++) {
      if (rr[i] >= 300 && rr[i] <= 2400) capturedMs += rr[i];
    }
    if (capturedMs < 255000 || capturedMs > 301000 * kRrCoverageCeiling)
      continue;
    final result = sleepSessionRmssdDetail(
        rr.sublist(left, right), beatMs.sublist(left, right),
        startSec: start, endSec: start + 300);
    final v = result.value;
    if (!result.present ||
        v == null ||
        v.rmssd <= 0 ||
        v.rmssd > 500 ||
        !v.rmssd.isFinite) continue;
    variability += w * v.rmssd;
    hrvWeight += w;
    hrvWindows++;
    rrSeconds += a + 300 - math.max(rrUntil, a);
    rrUntil = a + 300;
  }
  if (pulseCoverage < duration * .5 || weight == 0) return null;
  return (
    pulse: total / weight,
    hrv: rrSeconds >= duration * .3 && hrvWeight > 0
        ? variability / hrvWeight
        : null,
    windows: windows,
    hrvWindows: hrvWindows
  );
}

/// Reject isolated counter bursts during recorded sleep and single
/// unsupported ticks in verified stillness. Preserve walking bouts, batch
/// updates after gaps and increments corroborated by another pedometer.
/// Counter resets and wraps are resolved by the caller before this step.
bool keepWristIncrement({
  required int steps,
  required int gapSeconds,
  required bool sleeping,
  required bool isolated,
  required bool stationary,
  required bool corroborated,
}) {
  if (steps <= 0 || gapSeconds <= 0) return false;
  if (corroborated || gapSeconds > 2 || !isolated) return true;
  return !(sleeping || stationary && steps <= 2);
}
