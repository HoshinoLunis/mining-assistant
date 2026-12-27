import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

void main() {
  test('exact 5% boundaries are inclusive across grade units', () {
    for (final (grade, expected, warn) in [
      (1.89999999, -5.0000005, true),
      (1.9, -5.0, false),
      (1.90000001, -4.9999995, false),
      (2.09999999, 4.9999995, false),
      (2.1, 5.0, false),
      (2.10000001, 5.0000005, true),
    ]) {
      final result = compareFeedGrades(
        calculated: Measurement(grade, MiningUnit.percent),
        measured: Measurement(20000, MiningUnit.gradeGramsPerTonne),
      );
      expect(result.difference, closeTo(expected * 200, 1e-10));
      expect(result.relativePercent, expected);
      expect(result.exceedsFivePercent, warn);
    }
  });

  test('zero reference differs from a genuine zero deviation', () {
    final grade = Measurement(6, MiningUnit.percent);
    final missing = compareFeedGrades(
      calculated: grade,
      measured: Measurement(0, MiningUnit.percent),
    );
    expect(missing.difference, 6);
    expect(missing.relativePercent, isNull);
    expect(missing.exceedsFivePercent, isFalse);
    final same = compareFeedGrades(
      calculated: grade,
      measured: Measurement(0.06, MiningUnit.fraction),
    );
    expect(same.difference, 0);
    expect(same.relativePercent, 0);
    expect(same.exceedsFivePercent, isFalse);
  });

  test('reagent dosage is never accepted as grade g/t', () {
    final dosage = Measurement(1, MiningUnit.gramsPerDryTonne);
    final grade = Measurement(1, MiningUnit.gradeGramsPerTonne);
    expect(
      () => compareFeedGrades(calculated: dosage, measured: grade),
      throwsA(isA<UnitException>()),
    );
    expect(
      () => compareFeedGrades(calculated: dosage, measured: dosage),
      throwsA(isA<UnitException>()),
    );
  });
}
