import 'dart:math' as math;
import 'package:openstrap_analytics/personal_nights.dart';
import 'package:test/test.dart';

ReferenceNight night(int day, {bool constant = false}) {
  final k = (day % 11).toDouble();
  return ReferenceNight(day,
      hrv: 40 + 4 * k,
      pulse: 70 - k,
      respiration: 18 - .2 * k,
      minutes: 300 + 20 * k,
      need: 510,
      efficiency: 80 + k,
      recovery: constant ? 60 : 25 + 6 * k,
      performance: constant ? 75 : 45 + 4 * k);
}

void main() {
  final past = List.generate(240, (i) => night(i));
  for (final sleep in [true, false]) {
    NightFit? run(List<ReferenceNight> history, {int day = 240}) =>
        estimatePersonalNight(
            current: night(day),
            history: history,
            sleep: sleep,
            localVitals: [
              for (final v in past.skip(233))
                [math.log(v.hrv!), v.pulse!, v.respiration!]
            ]);
    test('rolling evaluation beats a median; no current/future labels ($sleep)',
        () {
      final fit = run(past)!;
      expect(fit.score, greaterThan(65));
      expect(fit.error, lessThan(fit.baseline));
      expect(fit.tested, 60);
      expect(
          run([...past.reversed, night(240, constant: true), night(241)]), fit);
      expect(run([...past, night(131)]), isNull);
    });
    test('sparse, stale, uninformative or unsupported inputs abstain ($sleep)',
        () {
      expect(run(past.take(170).toList()), isNull);
      expect(run(past, day: 300), isNull);
      expect(run(List.generate(240, (i) => night(i, constant: true))), isNull);
      expect(
          estimatePersonalNight(
              current: const ReferenceNight(240, minutes: double.nan),
              history: past,
              sleep: sleep),
          isNull);
      expect(
          estimatePersonalNight(
              current: const ReferenceNight(240,
                  minutes: 950, efficiency: 10, need: 900),
              history: past,
              sleep: sleep),
          isNull);
    });
  }
}
