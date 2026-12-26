import 'dart:math' as math;

import 'package:mining_core/mining_core.dart';
import 'package:mining_core/src/exact_amount.dart';
import 'package:test/test.dart';

void main() {
  // Each expected value is a fixed reference, independent of the converter.
  final cases = [
    (MiningUnit.milligram, 1000.0, MiningUnit.gram, 1.0),
    (MiningUnit.kilogram, 1.0, MiningUnit.gram, 1000.0),
    (MiningUnit.tonne, 1.0, MiningUnit.kilogram, 1000.0),
    (MiningUnit.litre, 1.0, MiningUnit.millilitre, 1000.0),
    (MiningUnit.cubicMetre, 1.0, MiningUnit.litre, 1000.0),
    (MiningUnit.millimetre, 1.0, MiningUnit.micrometre, 1000.0),
    (MiningUnit.percent, 12.5, MiningUnit.fraction, 0.125),
    (MiningUnit.gradeGramsPerTonne, 100.0, MiningUnit.percent, 0.01),
    (MiningUnit.gradeGramsPerTonne, 100.0, MiningUnit.fraction, 0.0001),
    (MiningUnit.percent, 1.0, MiningUnit.gradeGramsPerTonne, 10000.0),
    (MiningUnit.densityGcm3, 2.65, MiningUnit.densityKgM3, 2650.0),
    (MiningUnit.densityKgL, 1.2, MiningUnit.densityGcm3, 1.2),
    (MiningUnit.concentrationGL, 1.0, MiningUnit.concentrationKgM3, 1.0),
    (MiningUnit.concentrationMgL, 25.0, MiningUnit.concentrationGL, 0.025),
    (MiningUnit.gramsPerDryTonne, 150.0, MiningUnit.milligramsPerDryKg, 150.0),
    (MiningUnit.kilogramsPerDryTonne, 0.5, MiningUnit.gramsPerDryTonne, 500.0),
  ];
  for (final (source, value, target, expected) in cases) {
    test('${source.name} ⇄ ${target.name}', () {
      final result = Measurement(value, source).inUnit(target);
      expect(result.value, closeTo(expected, expected * 1e-12));
      expect(result.inUnit(source).value, closeTo(value, value * 1e-12));
    });
  }

  Matcher error(UnitError code) =>
      throwsA(isA<UnitException>().having((e) => e.code, 'code', code));

  test('parsing and conversion preserve precision and material basis', () {
    final measured = Measurement.parse(
      ' 0.123456789 ',
      MiningUnit.kilogram,
      basis: '干矿',
    );
    final result = measured.inUnit(MiningUnit.gram);
    expect(result.value, closeTo(123.456789, 1e-12));
    expect(result.basis, '干矿');
  });

  test('invalid and nonfinite input is rejected', () {
    for (final raw in ['', ' ', 'abc', 'NaN', 'Infinity', '1e400']) {
      expect(
        () => Measurement.parse(raw, MiningUnit.gram),
        error(UnitError.invalidNumber),
      );
    }
    expect(
      () => Measurement(-1, MiningUnit.gram),
      error(UnitError.negativeValue),
    );
  });

  test('valid mass fractions include both endpoints', () {
    for (final p in [0.0, 100.0]) {
      expect(
        Measurement(p, MiningUnit.percent).inUnit(MiningUnit.fraction).value,
        p / 100,
      );
    }
    expect(
      Measurement(
        100.0,
        MiningUnit.gradeGramsPerTonne,
      ).inUnit(MiningUnit.percent).value,
      0.01,
    );
    expect(
      Measurement(
        1000000.0,
        MiningUnit.gradeGramsPerTonne,
      ).inUnit(MiningUnit.fraction).value,
      1.0,
    );
    expect(
      () => Measurement(1000000.01, MiningUnit.gradeGramsPerTonne),
      error(UnitError.fractionOutOfRange),
    );
    expect(
      () => Measurement(100.01, MiningUnit.percent),
      error(UnitError.fractionOutOfRange),
    );
    expect(
      () => Measurement(1.01, MiningUnit.fraction),
      error(UnitError.fractionOutOfRange),
    );
  });

  test(
    'every crossing of quantity kinds requires a separate physical relation',
    () {
      for (final source in MiningUnit.values) {
        for (final target in MiningUnit.values.where(
          (u) => u.kind != source.kind,
        )) {
          expect(
            () => Measurement(1, source).inUnit(target),
            error(UnitError.incompatibleUnits),
          );
        }
      }
    },
  );

  test('unrepresentable conversion is rejected', () {
    expect(
      () => Measurement.parse('1e-999', MiningUnit.gram),
      error(UnitError.outOfRange),
    );
    expect(Measurement.parse('0e-999', MiningUnit.gram).value, 0);
    expect(
      () => Measurement(
        double.maxFinite,
        MiningUnit.tonne,
      ).inUnit(MiningUnit.gram),
      error(UnitError.outOfRange),
    );
    expect(
      () => Measurement(
        double.minPositive,
        MiningUnit.milligram,
      ).inUnit(MiningUnit.tonne),
      error(UnitError.outOfRange),
    );
  });

  test('measurements compare by value, unit and basis', () {
    expect(
      Measurement(1, MiningUnit.kilogram),
      Measurement(1, MiningUnit.kilogram),
    );
    expect(
      Measurement(1, MiningUnit.kilogram),
      isNot(Measurement(1, MiningUnit.gram)),
    );
    expect(
      Measurement(1, MiningUnit.kilogram, basis: '干基'),
      isNot(Measurement(1, MiningUnit.kilogram)),
    );
    expect(Measurement(-0.0, MiningUnit.gram), Measurement(0, MiningUnit.gram));
    expect(
      Measurement(-0.0, MiningUnit.gram).hashCode,
      Measurement(0, MiningUnit.gram).hashCode,
    );
    expect({
      Measurement(0, MiningUnit.gram),
    }, contains(Measurement(-0.0, MiningUnit.gram)));
  });

  test('unit scaleExponent matches every unit pair and rejects mismatch', () {
    for (final source in MiningUnit.values) {
      for (final target in MiningUnit.values) {
        if (source.kind != target.kind) {
          expect(
            () => ExactAmount(Measurement(1, source), target),
            error(UnitError.incompatibleUnits),
          );
          continue;
        }
        final expected = math.pow(
          10.0,
          source.scaleExponent - target.scaleExponent,
        );
        expect(
          ExactAmount(Measurement(1, source), target).toDouble(),
          closeTo(expected, expected * 1e-12),
        );
      }
    }
  });

  test('ExactAmount and ExactRatio handle large powers and ties-to-even', () {
    // Exponents beyond the 10^0..10^36 lookup table still scale accurately.
    final tiny = ExactAmount(
      Measurement(1e-40, MiningUnit.gram),
      MiningUnit.kilogram,
    );
    final huge = ExactAmount(
      Measurement(1e40, MiningUnit.tonne),
      MiningUnit.milligram,
    );
    expect(tiny.toDouble(), closeTo(1e-43, 1e-55));
    expect(huge.toDouble(), closeTo(1e49, 1e37));
    expect(
      ExactAmount(
        Measurement(2, MiningUnit.kilogram),
        MiningUnit.gram,
      ).dividedBy(
        ExactAmount(Measurement(1, MiningUnit.gram), MiningUnit.gram),
      ),
      2000,
    );

    // _roundQuotient branches around 2^53 (ULP = 2): <0.5, >0.5, ==0.5 even, ==0.5 odd.
    final two53 = BigInt.one << 53;
    final evenHalf = ExactRatio(two53 + BigInt.one, BigInt.one);
    final oddHalf = ExactRatio(two53 + BigInt.from(3), BigInt.one);
    final belowHalf = ExactRatio(
      (two53 + BigInt.two) * BigInt.from(4) + BigInt.one,
      BigInt.from(4),
    );
    final aboveHalf = ExactRatio(
      two53 * BigInt.two + BigInt.from(3),
      BigInt.two,
    );

    expect(evenHalf.toDouble(), two53.toDouble());
    expect(oddHalf.toDouble(), (two53 + BigInt.from(4)).toDouble());
    expect(belowHalf.toDouble(), (two53 + BigInt.two).toDouble());
    expect(aboveHalf.toDouble(), (two53 + BigInt.two).toDouble());
  });
}
