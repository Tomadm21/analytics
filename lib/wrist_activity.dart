/// Cross-check an independent phone pedometer against a wrist counter over
/// the SAME interval. Neither device is ground truth. These are engineering
/// gates for discordant, fragmented wrist motion, not a gait classifier.
library;

typedef WristTick = ({int second, int steps, bool? largeRotation});

/// Keep the wrist when a phone is absent or stationary (left behind), a
/// counter gap or batch makes timing unreliable, motion is missing, or a
/// sustained walk is present. Never manufacture a count from acceleration.
bool preferPhoneForFragmentedMotion({
  required int phoneSteps,
  required List<WristTick> ticks,
}) {
  if (phoneSteps <= 0 || ticks.length < 12) return false;
  int total = 0, rotations = 0, bursts = 0;
  int? last;
  var rotatingBursts = 0, rotated = false;
  var start = 0;
  for (final t in ticks) {
    if (t.steps <= 0 || t.steps > 20 || t.largeRotation == null) return false;
    if (last != null && t.second <= last) return false;
    if (last == null || t.second - last > 4) {
      start = t.second;
      bursts++;
      rotated = false;
    }
    if (t.second - start >= 29) return false;
    last = t.second;
    total += t.steps;
    if (t.largeRotation!) {
      rotations++;
      if (!rotated) rotatingBursts++;
      rotated = true;
    }
  }
  return bursts >= 4 &&
      total >= 4 * phoneSteps &&
      total - phoneSteps >= 50 &&
      rotations >= 8 &&
      rotatingBursts >= 3 &&
      rotatingBursts * 2 >= bursts;
}

/// Change in measured orientation between adjacent one-second observations.
/// A strong change alone says nothing about whether a step was taken.
bool largeWristRotation(double dx, double dy, double dz) =>
    dx * dx + dy * dy + dz * dz > .65 * .65;
