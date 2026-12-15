import 'package:openstrap_analytics/onehz.dart';
import 'package:openstrap_analytics/wrist_activity.dart';
import 'package:test/test.dart';

void main() {
  final bursts = <WristTick>[
    for (var j = 0; j < 5; j++)
      for (var i = 0; i < 10; i++)
        (second: j * 90 + i, steps: 2, largeRotation: i.isOdd)
  ];
  bool replace(List<WristTick> data, {int phone = 15}) =>
      preferPhoneForFragmentedMotion(phoneSteps: phone, ticks: data);
  test('Fragmented conflicting counter with several independent rotations', () {
    expect(replace(bursts), isTrue);
    expect(replace(bursts, phone: 0), isFalse);
    expect(replace(bursts, phone: 75), isFalse);
    expect(replace(bursts.reversed.toList()), isFalse);
    expect(
        replace([
          for (final t in bursts)
            (second: t.second, steps: t.steps, largeRotation: false)
        ]),
        isFalse);
    expect(replace([...bursts, (second: 800, steps: 1, largeRotation: null)]),
        isFalse);
    expect(replace([...bursts, (second: 800, steps: 70, largeRotation: true)]),
        isFalse);
    expect(
        replace([
          ...bursts,
          for (var i = 0; i < 30; i++)
            (second: 500 + i, steps: 2, largeRotation: true)
        ]),
        isFalse);
    expect(largeWristRotation(0, .1, .1), isFalse);
    expect(largeWristRotation(0, .6, .7), isTrue);
  });

  List<int> times(List<double> v) => List.generate(v.length, (i) => 100 + i);
  List<double>? curve(List<double> v, {List<int>? keys, bool daily = true}) =>
      strainCurveFromSeries(v,
          restingHr: 50,
          maxHr: 190,
          quietHrr: .3,
          sex: Sex.female,
          bankDailyLoad: daily,
          minuteKeys: keys);
  final rest = List.filled(12, 65.0), active = List.filled(8, 88.0);
  test('Timestamped daily curve accepts a sustained rise and never adds rest',
      () {
    final v = [...rest, ...active, ...rest];
    final c = curve(v, keys: times(v))!;
    expect(c[13], 0);
    expect(c[14], greaterThan(0));
    expect(c[19], c.last);
    expect(c.last, greaterThan(curve(v)!.last));
    for (var i = 1; i < c.length; i++) {
      expect(c[i], greaterThanOrEqualTo(c[i - 1]));
    }
    expect(curve(v, keys: times(v), daily: false), curve(v, daily: false));
    final score = strainScoreFromSeries(v,
        restingHr: 50,
        maxHr: 190,
        quietHrr: .3,
        sex: Sex.female,
        bankDailyLoad: true,
        minuteKeys: times(v),
        quietSettled: true);
    expect(score.value, c.last);
  });
  test('No evidence across missing minutes, invalid samples, or a single spike',
      () {
    final v = [...rest, 88.0, 88.0, 88.0];
    final gaps = times(v)..last += 30;
    expect(curve(v, keys: gaps)!.last, 0);
    expect(curve(v, keys: [1]), isNull);
    for (final x in [0.0, double.nan, 65.0]) {
      final interrupted = [...rest, 88.0, x, 88.0, 88.0];
      expect(curve(interrupted, keys: times(interrupted))!.last, 0);
    }
    final noise = [
      ...rest,
      for (var i = 0; i < 100; i++) ...[88.0, 65.0]
    ];
    expect(curve(noise, keys: times(noise))!.last, 0);
  });
  test('An exercise interval cannot be charged twice', () {
    final v = [...rest, ...List.filled(20, 144.0), ...rest];
    expect(curve(v, keys: times(v)), curve(v));
  });
}
