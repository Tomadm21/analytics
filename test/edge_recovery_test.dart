import 'dart:math' as math;
import 'package:openstrap_analytics/edge_recovery.dart';
import 'package:openstrap_analytics/onehz.dart';
import 'package:test/test.dart';

void main() {
  const start = 100000;
  const length = 14400;
  RecoveryNight? sample(
      {bool allowed = true,
      bool depth = false,
      bool gap = false,
      bool sparse = false}) {
    final rr = <double>[], times = <double>[];
    double t = start * 1000.0;
    while (t < (start + length) * 1000) {
      final v = 950 + 60 * math.sin(rr.length * .7);
      rr.add(v);
      times.add(t);
      t += v;
    }
    return recoveryNight(
        onset: start,
        end: start + length,
        stages: List.generate(
            length,
            (i) => gap
                ? 'unknown'
                : i < 3600
                    ? 'wake'
                    : i < 9000
                        ? 'light'
                        : 'deep'),
        seconds: List.generate(length, (i) => start + i),
        hr: List.generate(
            length,
            (i) => sparse
                ? 0
                : i < 3600
                    ? 125
                    : i < 9000
                        ? 70
                        : 50),
        rr: rr,
        beatMs: times,
        useDepth: depth,
        sessionHrvAccepted: allowed);
  }

  test(
      'sleep-only windows weight later observations and respect uncertain staging',
      () {
    final flat = sample()!;
    expect(flat.pulse, inExclusiveRange(50, 60));
    expect(sample(depth: true)!.pulse, lessThan(flat.pulse));
    expect(flat.hrv, isNotNull);
    expect(flat.windows, greaterThan(36));
  });
  test('rejected RR, missing stages and absent pulse stay absent', () {
    expect(sample(allowed: false)!.hrv, isNull);
    expect(sample(gap: true), isNull);
    expect(sample(sparse: true), isNull);
  });
  test(
      'isolated sleep ticks are distinct from walks, gaps and corroborated counts',
      () {
    bool keep(
            {bool sleep = true,
            bool isolated = true,
            bool live = false,
            int gap = 1,
            int n = 9,
            bool still = false}) =>
        keepWristIncrement(
            steps: n,
            gapSeconds: gap,
            sleeping: sleep,
            isolated: isolated,
            stationary: still,
            corroborated: live);
    expect(keep(), isFalse);
    expect(keep(isolated: false), isTrue);
    expect(keep(live: true), isTrue);
    expect(keep(gap: 50), isTrue);
    expect(keep(n: 1, sleep: false, still: true), isFalse);
    expect(keep(sleep: false), isTrue);
  });
  test(
      'daily load retains ordinary effort without adding every pulse fluctuation',
      () {
    final minutes = [
      ...List.filled(20, 99.0),
      ...List.filled(90, 60.0),
      ...List.filled(20, 150.0)
    ];
    final curve = strainCurveFromSeries(minutes,
        restingHr: 50,
        maxHr: 190,
        quietHrr: .2,
        sex: Sex.male,
        bankDailyLoad: true)!;
    expect(curve[19], greaterThan(0));
    expect(curve[109], curve[19]);
    expect(curve.last, greaterThan(curve[109]));
    final net = netTrimpAboveQuiet(minutes,
        restingHr: 50,
        maxHr: 190,
        quietHrr: .2,
        sex: Sex.male,
        bankDailyLoad: true)!;
    expect(curve.last, strainFromNetTrimp(net.net));
    expect(
        curve.last,
        strainScoreFromSeries(minutes,
                restingHr: 50,
                maxHr: 190,
                quietHrr: .2,
                sex: Sex.male,
                quietSettled: true,
                bankDailyLoad: true)
            .value);
    expect(
        netTrimpAboveQuiet(minutes,
            restingHr: 50,
            maxHr: 190,
            quietHrr: null,
            sex: Sex.male,
            bankDailyLoad: true),
        isNull);
  });
}
