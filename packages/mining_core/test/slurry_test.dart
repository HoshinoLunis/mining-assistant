import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

Matcher _formulaError(FormulaError code, String parameter) => throwsA(
  isA<FormulaException>()
      .having((error) => error.code, 'code', code)
      .having((error) => error.parameter, 'parameter', parameter),
);

Matcher _unitError(UnitError code) =>
    throwsA(isA<UnitException>().having((error) => error.code, 'code', code));

Measurement _dryMass(double value, [MiningUnit unit = MiningUnit.kilogram]) =>
    Measurement(value, unit, basis: dryMassBasis);

void _expectMeasurement(Measurement actual, MiningUnit unit, double value) {
  expect(actual.unit, unit);
  expect(actual.value, value);
}

void main() {
  const kilogram = MiningUnit.kilogram;
  const litre = MiningUnit.litre;
  const percent = MiningUnit.percent;
  const densityUnit = MiningUnit.densityKgM3;
  const concentrationUnit = MiningUnit.concentrationKgM3;

  group('density flask', () {
    Measurement density(double value) => Measurement(value, densityUnit);
    FormulaResult weighed({
      Measurement? solid,
      Measurement? volume,
      Measurement? empty,
      Measurement? filled,
      Measurement? liquid,
    }) => calculateSlurryDensityFlask(
      solidDensity: solid ?? Measurement(3, MiningUnit.densityGcm3),
      flaskVolume: volume ?? Measurement(1000, MiningUnit.millilitre),
      emptyFlaskMass: empty ?? Measurement(200, MiningUnit.gram),
      filledFlaskMass: filled ?? Measurement(1700, MiningUnit.gram),
      liquidDensity: liquid,
    );

    test('weighed slurry with default water returns four labeled results', () {
      final result = weighed();
      expect(result.formulaId, 'slurry_density_flask');
      expect(result.formulaVersion, '1');
      expect(result.resultLabel, '固体质量分数');
      _expectMeasurement(result.value, percent, 50);
      expect(result.value.basis, '矿浆总质量');
      _expectMeasurement(result.additionalValues['矿浆密度']!, densityUnit, 1500);
      _expectMeasurement(
        result.additionalValues['固体质量浓度']!,
        concentrationUnit,
        750,
      );
      expect(result.additionalValues['固体质量浓度']!.basis, '矿浆总体积');
      expect(result.additionalScalars['液固比'], (
        value: 1.0,
        unit: '',
        basis: '液体质量与干固体质量之比',
      ));
      expect(result.notes, ['按固液两相体积加和（无夹气）计算。']);
      expect(
        result.steps.join('\n'),
        matches(r'矿浆净重 = 1\.70* kg − 0\.20* kg = 1\.50* kg'),
      );
    });

    test(
      'tared mixed units and measured density agree for a custom liquid',
      () {
        final liquid = Measurement(1.2, MiningUnit.densityKgL);
        final fromWeight = weighed(
          solid: density(3000),
          volume: Measurement(2, litre),
          empty: Measurement(0, MiningUnit.gram),
          filled: Measurement(3, kilogram),
          liquid: liquid,
        );
        final fromDensity = calculateFlaskSolidsFromDensity(
          solidDensity: density(3000),
          slurryDensity: Measurement(1.5, MiningUnit.densityGcm3),
          liquidDensity: liquid,
        );
        for (final result in [fromWeight, fromDensity]) {
          _expectMeasurement(result.value, percent, 100 / 3);
          expect(result.additionalValues['固体质量浓度']!.value, 500);
          expect(result.additionalScalars['液固比']!.value, 2);
        }
        expect(fromDensity.additionalValues.keys, ['固体质量浓度']);
        expect(fromDensity.steps.join('\n'), contains('实测矿浆密度'));
      },
    );

    test('endpoints distinguish undefined liquid-solid ratio from zero', () {
      for (final (mass, solids, ratio) in [(1.001, 0, null), (3.003, 100, 0)]) {
        final weighedResult = weighed(
          volume: Measurement(1.001, litre),
          empty: Measurement(0, kilogram),
          filled: Measurement(mass, kilogram),
        );
        final measuredResult = calculateFlaskSolidsFromDensity(
          solidDensity: density(3000),
          slurryDensity: density(solids == 0 ? 1000 : 3000),
        );
        for (final result in [weighedResult, measuredResult]) {
          expect(result.value.value, solids);
          expect(result.additionalScalars['液固比']?.value, ratio);
          expect(result.additionalValues['固体质量浓度']!.value, solids * 30);
          expect(result.notes.contains('矿浆固体质量分数为零，液固比无定义。'), ratio == null);
        }
      }
    });

    test('direct rational evaluation preserves a tiny excess over water', () {
      final result = weighed(
        volume: Measurement(0.30000000000000004, MiningUnit.cubicMetre),
        empty: Measurement(0, kilogram),
        filled: Measurement(300.00000000000006, kilogram),
      );
      expect(result.value.value, closeTo(1e-14, 1e-28));
      expect(result.additionalValues['固体质量浓度']!.value, closeTo(1e-13, 1e-27));
      expect(result.additionalScalars['液固比']!.value, closeTo(1e16, 2));
    });

    test('weighing compares tare and both density limits exactly', () {
      expect(
        () => weighed(empty: Measurement(1.701, kilogram)),
        _formulaError(FormulaError.tareExceedsGross, 'emptyFlaskMass'),
      );
      expect(
        () => weighed(empty: Measurement(1.7, kilogram)),
        _formulaError(FormulaError.nonPositiveValue, 'filledFlaskMass'),
      );
      for (final mass in [1.0009999999999997, 3.0030000000000006]) {
        expect(
          () => weighed(
            volume: Measurement(1.001, litre),
            empty: Measurement(0, kilogram),
            filled: Measurement(mass, kilogram),
          ),
          _formulaError(FormulaError.slurryDensityOutOfRange, 'slurryDensity'),
        );
      }
    });

    test('rejects zero amounts, inverted densities and measured outliers', () {
      expect(
        () => weighed(volume: Measurement(0, litre)),
        _formulaError(FormulaError.zeroDenominator, 'flaskVolume'),
      );
      expect(
        () => weighed(solid: density(0)),
        _formulaError(FormulaError.nonPositiveValue, 'solidDensity'),
      );
      expect(
        () => weighed(liquid: density(0)),
        _formulaError(FormulaError.nonPositiveValue, 'liquidDensity'),
      );
      for (final solid in [999.0, 1000.0]) {
        expect(
          () => weighed(solid: density(solid)),
          _formulaError(FormulaError.solidNotDenserThanLiquid, 'solidDensity'),
        );
      }
      for (final (slurry, error) in [
        (0.0, FormulaError.nonPositiveValue),
        (999.0, FormulaError.slurryDensityOutOfRange),
        (3001.0, FormulaError.slurryDensityOutOfRange),
      ]) {
        expect(
          () => calculateFlaskSolidsFromDensity(
            solidDensity: density(3000),
            slurryDensity: density(slurry),
          ),
          _formulaError(error, 'slurryDensity'),
        );
      }
    });

    test('rejects incompatible units in both entry points', () {
      final wrong = Measurement(1, concentrationUnit);
      for (final calculate in [
        () => weighed(solid: wrong),
        () => weighed(volume: wrong),
        () => weighed(empty: wrong),
        () => weighed(filled: wrong),
        () => weighed(liquid: wrong),
        () => calculateFlaskSolidsFromDensity(
          solidDensity: density(3000),
          slurryDensity: wrong,
        ),
      ]) {
        expect(calculate, _unitError(UnitError.incompatibleUnits));
      }
    });
  });

  test('fixed slurry examples calculate 60%, 2000 kg/m³ and 1200 g/L', () {
    final fraction = calculateSlurrySolidsFraction(
      drySolidsMass: _dryMass(60),
      liquidMass: Measurement(40, kilogram),
    );
    final density = calculateSlurryDensity(
      slurryMass: Measurement(100, kilogram),
      slurryVolume: Measurement(0.05, MiningUnit.cubicMetre),
    );
    final concentration = calculateSolidsMassConcentration(
      solidsFraction: fraction.value,
      slurryDensity: density.value,
    );
    final fromConcentration = calculateSolidsFractionFromConcentration(
      solidsConcentration: concentration.value.inUnit(
        MiningUnit.concentrationGL,
      ),
      slurryDensity: density.value,
    );

    _expectMeasurement(fraction.value, percent, 60);
    _expectMeasurement(density.value, densityUnit, 2000);
    _expectMeasurement(concentration.value, concentrationUnit, 1200);
    _expectMeasurement(
      concentration.value.inUnit(MiningUnit.concentrationGL),
      MiningUnit.concentrationGL,
      1200,
    );
    _expectMeasurement(fromConcentration.value, percent, 60);
    expect(fraction.value.basis, '矿浆总质量');
    expect(fromConcentration.value.basis, '矿浆总质量');
    expect(density.value.basis, '矿浆总体积');
    expect(concentration.value.basis, '矿浆总体积');
  });

  test(
    'formulas work with mixed input units and support result conversion',
    () {
      final fraction = calculateSlurrySolidsFraction(
        drySolidsMass: _dryMass(60000, MiningUnit.gram),
        liquidMass: Measurement(0.04, MiningUnit.tonne),
      );
      final density = calculateSlurryDensity(
        slurryMass: Measurement(0.1, MiningUnit.tonne),
        slurryVolume: Measurement(50000, MiningUnit.millilitre),
      );
      _expectMeasurement(
        fraction.value.inUnit(MiningUnit.fraction),
        MiningUnit.fraction,
        0.6,
      );
      _expectMeasurement(
        density.value.inUnit(MiningUnit.densityGcm3),
        MiningUnit.densityGcm3,
        2,
      );

      for (final densityUnit in [
        MiningUnit.densityGcm3,
        MiningUnit.densityKgL,
      ]) {
        final slurryDensity = Measurement(2, densityUnit);
        _expectMeasurement(
          calculateSolidsMassConcentration(
            solidsFraction: Measurement(0.6, MiningUnit.fraction),
            slurryDensity: slurryDensity,
          ).value,
          concentrationUnit,
          1200,
        );
        for (final (value, unit) in [
          (1200000.0, MiningUnit.concentrationMgL),
          (120.0, MiningUnit.percentMassVolume),
        ]) {
          _expectMeasurement(
            calculateSolidsFractionFromConcentration(
              solidsConcentration: Measurement(value, unit),
              slurryDensity: slurryDensity,
            ).value,
            percent,
            60,
          );
        }
      }
    },
  );

  test('formula IDs, versions and Chinese numerical steps are stable', () {
    for (final mass in [2.0, 3.0]) {
      final results = {
        'slurry_solids_fraction': calculateSlurrySolidsFraction(
          drySolidsMass: _dryMass(mass),
          liquidMass: Measurement(1, kilogram),
        ),
        'slurry_density': calculateSlurryDensity(
          slurryMass: Measurement(mass, kilogram),
          slurryVolume: Measurement(1, litre),
        ),
        'solids_mass_concentration': calculateSolidsMassConcentration(
          solidsFraction: Measurement(50, percent),
          slurryDensity: Measurement(mass, MiningUnit.densityKgL),
        ),
        'solids_fraction_from_concentration':
            calculateSolidsFractionFromConcentration(
              solidsConcentration: Measurement(mass * 500, concentrationUnit),
              slurryDensity: Measurement(mass, MiningUnit.densityKgL),
            ),
      };
      final number = RegExp(r'\d+(?:\.\d+)?(?:[eE][+-]?\d+)?');
      final operator = RegExp(r'[×÷*]|\s/\s');
      for (final entry in results.entries) {
        final result = entry.value;
        expect(result.formulaId, entry.key);
        expect(result.formulaVersion, '1');
        expect(result.steps.join('\n'), matches(RegExp(r'[\u3400-\u9fff]')));
        expect(
          result.steps
              .expand((step) => step.split('='))
              .any(
                (part) =>
                    number.allMatches(part).length >= 2 &&
                    operator.hasMatch(part),
              ),
          isTrue,
          reason: 'Expected numerical substitution in ${result.steps}',
        );
        expect(() => result.steps.add('附加步骤'), throwsUnsupportedError);
      }
    }
  });

  test('dry solid mass requires an explicit dry basis', () {
    for (final basis in ['', '湿基', '矿浆总质量']) {
      expect(
        () => calculateSlurrySolidsFraction(
          drySolidsMass: Measurement(60, kilogram, basis: basis),
          liquidMass: Measurement(40, kilogram, basis: dryMassBasis),
        ),
        _formulaError(FormulaError.invalidBasis, 'drySolidsMass'),
      );
    }
  });

  test('every input checks its quantity kind, even for identical symbols', () {
    final mass = Measurement(100, kilogram);
    final volume = Measurement(50, litre);
    final density = Measurement(2000, densityUnit);
    final concentration = Measurement(1200, concentrationUnit);
    final fraction = Measurement(60, percent);
    expect(density.unit.symbol, concentration.unit.symbol);
    for (final invoke in [
      () => calculateSlurrySolidsFraction(
        drySolidsMass: Measurement(60, litre, basis: dryMassBasis),
        liquidMass: mass,
      ),
      () => calculateSlurrySolidsFraction(
        drySolidsMass: _dryMass(60),
        liquidMass: volume,
      ),
      () => calculateSlurryDensity(slurryMass: volume, slurryVolume: volume),
      () => calculateSlurryDensity(slurryMass: mass, slurryVolume: mass),
      () => calculateSolidsMassConcentration(
        solidsFraction: Measurement(60, MiningUnit.percentMassVolume),
        slurryDensity: density,
      ),
      () => calculateSolidsMassConcentration(
        solidsFraction: fraction,
        slurryDensity: concentration,
      ),
      () => calculateSolidsFractionFromConcentration(
        solidsConcentration: density,
        slurryDensity: density,
      ),
      () => calculateSolidsFractionFromConcentration(
        solidsConcentration: concentration,
        slurryDensity: Measurement(2000, concentrationUnit),
      ),
    ]) {
      expect(invoke, _unitError(UnitError.incompatibleUnits));
    }
  });

  test('zero and complete solids are valid mass fractions', () {
    _expectMeasurement(
      calculateSlurrySolidsFraction(
        drySolidsMass: _dryMass(0),
        liquidMass: Measurement(40, kilogram),
      ).value,
      percent,
      0,
    );
    _expectMeasurement(
      calculateSlurrySolidsFraction(
        drySolidsMass: _dryMass(60),
        liquidMass: Measurement(0, kilogram),
      ).value,
      percent,
      100,
    );
    expect(
      () => calculateSlurrySolidsFraction(
        drySolidsMass: _dryMass(0),
        liquidMass: Measurement(0, kilogram),
      ),
      _formulaError(FormulaError.zeroDenominator, 'slurryMass'),
    );
  });

  test('zero slurry volume and zero slurry mass identify their own inputs', () {
    expect(
      () => calculateSlurryDensity(
        slurryMass: Measurement(100, kilogram),
        slurryVolume: Measurement(0, litre),
      ),
      _formulaError(FormulaError.zeroDenominator, 'slurryVolume'),
    );
    expect(
      () => calculateSlurryDensity(
        slurryMass: Measurement(0, kilogram),
        slurryVolume: Measurement(50, litre),
      ),
      _formulaError(FormulaError.nonPositiveValue, 'slurryMass'),
    );
  });

  test('both conversion directions require strictly positive density', () {
    final zeroDensity = Measurement(0, densityUnit);
    for (final solids in [0.0, 60.0]) {
      expect(
        () => calculateSolidsMassConcentration(
          solidsFraction: Measurement(solids, percent),
          slurryDensity: zeroDensity,
        ),
        _formulaError(FormulaError.nonPositiveValue, 'slurryDensity'),
      );
      expect(
        () => calculateSolidsFractionFromConcentration(
          solidsConcentration: Measurement(solids, concentrationUnit),
          slurryDensity: zeroDensity,
        ),
        _formulaError(FormulaError.nonPositiveValue, 'slurryDensity'),
      );
    }
  });

  test('zero and complete solids work in both concentration conversions', () {
    final density = Measurement(2, MiningUnit.densityKgL);
    for (final (fraction, concentration) in [(0.0, 0.0), (100.0, 2000.0)]) {
      _expectMeasurement(
        calculateSolidsMassConcentration(
          solidsFraction: Measurement(fraction, percent),
          slurryDensity: density,
        ).value,
        concentrationUnit,
        concentration,
      );
      _expectMeasurement(
        calculateSolidsFractionFromConcentration(
          solidsConcentration: Measurement(concentration, concentrationUnit),
          slurryDensity: density,
        ).value,
        percent,
        fraction,
      );
    }
  });

  test('equivalent concentrations and densities yield exactly 100%', () {
    for (final (solidsConcentration, slurryDensity) in [
      (
        Measurement(1001, concentrationUnit),
        Measurement(1.001, MiningUnit.densityGcm3),
      ),
      (
        Measurement(1001000, MiningUnit.concentrationMgL),
        Measurement(1001, densityUnit),
      ),
      (
        Measurement(1000.002, MiningUnit.concentrationGL),
        Measurement(1.000002, MiningUnit.densityKgL),
      ),
    ]) {
      _expectMeasurement(
        calculateSolidsFractionFromConcentration(
          solidsConcentration: solidsConcentration,
          slurryDensity: slurryDensity,
        ).value,
        percent,
        100,
      );
    }
  });

  test(
    'concentration above density fails even when conversion rounds equal',
    () {
      final density = Measurement(1.000002, MiningUnit.densityKgL);
      final concentration = Measurement(1000.0020000000001, concentrationUnit);
      expect(density.inUnit(densityUnit).value, concentration.value);
      expect(
        () => calculateSolidsFractionFromConcentration(
          solidsConcentration: concentration,
          slurryDensity: density,
        ),
        _formulaError(FormulaError.solidsExceedSlurry, 'solidsConcentration'),
      );
    },
  );

  test(
    'a mass sum larger than double still yields a representable fraction',
    () {
      for (final unit in [kilogram, MiningUnit.tonne]) {
        final result = calculateSlurrySolidsFraction(
          drySolidsMass: _dryMass(double.maxFinite, unit),
          liquidMass: Measurement(double.maxFinite, unit),
        );
        _expectMeasurement(result.value, percent, 50);
      }
    },
  );

  test(
    'representable results survive extreme intermediate unit conversion',
    () {
      _expectMeasurement(
        calculateSlurryDensity(
          slurryMass: Measurement(1e307, MiningUnit.tonne),
          slurryVolume: Measurement(1e307, MiningUnit.cubicMetre),
        ).value,
        densityUnit,
        1000,
      );
      _expectMeasurement(
        calculateSolidsMassConcentration(
          solidsFraction: Measurement(0.001, MiningUnit.fraction),
          slurryDensity: Measurement(1e308, MiningUnit.densityGcm3),
        ).value,
        concentrationUnit,
        1e308,
      );
      _expectMeasurement(
        calculateSolidsFractionFromConcentration(
          solidsConcentration: Measurement(1e308, MiningUnit.percentMassVolume),
          slurryDensity: Measurement(1e307, MiningUnit.densityGcm3),
        ).value,
        percent,
        10,
      );
    },
  );

  test('small positive results survive conversions that underflow early', () {
    _expectMeasurement(
      calculateSlurrySolidsFraction(
        drySolidsMass: _dryMass(double.minPositive, MiningUnit.gram),
        liquidMass: Measurement(0.1, kilogram),
      ).value,
      percent,
      double.minPositive,
    );
    _expectMeasurement(
      calculateSlurryDensity(
        slurryMass: Measurement(double.minPositive, MiningUnit.gram),
        slurryVolume: Measurement(1, litre),
      ).value,
      densityUnit,
      double.minPositive,
    );
    _expectMeasurement(
      calculateSolidsMassConcentration(
        solidsFraction: Measurement(double.minPositive, percent),
        slurryDensity: Measurement(100, densityUnit),
      ).value,
      concentrationUnit,
      double.minPositive,
    );
    _expectMeasurement(
      calculateSolidsFractionFromConcentration(
        solidsConcentration: Measurement(
          double.minPositive,
          MiningUnit.concentrationMgL,
        ),
        slurryDensity: Measurement(0.1, densityUnit),
      ).value,
      percent,
      double.minPositive,
    );
  });

  test('unrepresentable positive outputs report a numeric range error', () {
    for (final invoke in [
      () => calculateSlurrySolidsFraction(
        drySolidsMass: _dryMass(double.minPositive),
        liquidMass: Measurement(double.maxFinite, kilogram),
      ),
      () => calculateSlurryDensity(
        slurryMass: Measurement(double.maxFinite, kilogram),
        slurryVolume: Measurement(1, litre),
      ),
      () => calculateSlurryDensity(
        slurryMass: Measurement(double.minPositive, kilogram),
        slurryVolume: Measurement(double.maxFinite, MiningUnit.cubicMetre),
      ),
      () => calculateSolidsMassConcentration(
        solidsFraction: Measurement(100, percent),
        slurryDensity: Measurement(double.maxFinite, MiningUnit.densityKgL),
      ),
      () => calculateSolidsMassConcentration(
        solidsFraction: Measurement(double.minPositive, percent),
        slurryDensity: Measurement(double.minPositive, densityUnit),
      ),
      () => calculateSolidsFractionFromConcentration(
        solidsConcentration: Measurement(double.minPositive, concentrationUnit),
        slurryDensity: Measurement(double.maxFinite, densityUnit),
      ),
    ]) {
      expect(invoke, _unitError(UnitError.outOfRange));
    }
  });
}
