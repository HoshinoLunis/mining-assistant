import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

Matcher _formulaError(FormulaError code, String parameter) => throwsA(
  isA<FormulaException>()
      .having((error) => error.code, 'code', code)
      .having((error) => error.parameter, 'parameter', parameter),
);

Matcher _unitError(UnitError code) =>
    throwsA(isA<UnitException>().having((error) => error.code, 'code', code));

void _expectMeasurement(Measurement result, MiningUnit unit, double expected) {
  expect(result.unit, unit);
  expect(result.value, expected == 0 ? 0 : closeTo(expected, expected * 1e-14));
}

void main() {
  const percentMassVolume = MiningUnit.percentMassVolume;

  group('mass/volume percent', () {
    test('is a concentration unit with 1 percent equivalent to 10 g/L', () {
      expect(percentMassVolume.kind, QuantityKind.massConcentration);
      expect(percentMassVolume.symbol, '% (m/V)');
      final concentration = Measurement.parse(
        '3',
        percentMassVolume,
        basis: '溶液终体积',
      );
      final gramsPerLitre = concentration.inUnit(MiningUnit.concentrationGL);
      _expectMeasurement(gramsPerLitre, MiningUnit.concentrationGL, 30);
      expect(gramsPerLitre.basis, '溶液终体积');
      _expectMeasurement(
        gramsPerLitre.inUnit(percentMassVolume),
        percentMassVolume,
        3,
      );
    });

    test('is distinct from mass fraction and allows values above 100', () {
      final concentration = Measurement(125, percentMassVolume);
      _expectMeasurement(
        concentration.inUnit(MiningUnit.concentrationGL),
        MiningUnit.concentrationGL,
        1250,
      );
      expect(
        () => concentration.inUnit(MiningUnit.percent),
        _unitError(UnitError.incompatibleUnits),
      );
      expect(
        () => Measurement(125, MiningUnit.percent),
        _unitError(UnitError.fractionOutOfRange),
      );
      _expectMeasurement(
        calculateMassVolumePercent(
          reagentMass: Measurement(125, MiningUnit.gram),
          finalVolume: Measurement(100, MiningUnit.millilitre),
        ).value,
        percentMassVolume,
        125,
      );
    });
  });

  test(
    '3% (m/V) and 50 mL give 1.5 g and support both inverse calculations',
    () {
      final concentration = Measurement(3, percentMassVolume);
      final volume = Measurement(50, MiningUnit.millilitre);
      final mass = calculateReagentMassFromVolume(
        concentration: concentration,
        finalVolume: volume,
      );
      _expectMeasurement(mass.value, MiningUnit.gram, 1.5);
      _expectMeasurement(
        calculateFinalVolumeFromMass(
          concentration: concentration,
          reagentMass: mass.value,
        ).value,
        MiningUnit.millilitre,
        50,
      );
      _expectMeasurement(
        calculateMassVolumePercent(
          reagentMass: mass.value,
          finalVolume: volume,
        ).value,
        percentMassVolume,
        3,
      );
    },
  );

  test('30 g/L, 1500 mg and 0.05 L give the same formulation', () {
    final concentration = Measurement(30, MiningUnit.concentrationGL);
    final mass = Measurement(1500, MiningUnit.milligram);
    final volume = Measurement(0.05, MiningUnit.litre);
    _expectMeasurement(
      calculateReagentMassFromVolume(
        concentration: concentration,
        finalVolume: volume,
      ).value,
      MiningUnit.gram,
      1.5,
    );
    _expectMeasurement(
      calculateFinalVolumeFromMass(
        concentration: concentration,
        reagentMass: mass,
      ).value,
      MiningUnit.millilitre,
      50,
    );
    _expectMeasurement(
      calculateMassVolumePercent(reagentMass: mass, finalVolume: volume).value,
      percentMassVolume,
      3,
    );
  });

  test('solution mass multiplied by mass fraction gives reagent mass', () {
    _expectMeasurement(
      calculateReagentMassFromFraction(
        massFraction: Measurement(5, MiningUnit.percent),
        solutionMass: Measurement(20, MiningUnit.kilogram),
      ).value,
      MiningUnit.gram,
      1000,
    );
    _expectMeasurement(
      calculateReagentMassFromFraction(
        massFraction: Measurement(0.05, MiningUnit.fraction),
        solutionMass: Measurement(20000, MiningUnit.gram),
      ).value,
      MiningUnit.gram,
      1000,
    );
  });

  test('each supported dry-ore dosage unit works against dry ore mass', () {
    for (final (value, unit) in [
      (500.0, MiningUnit.gramsPerDryTonne),
      (500.0, MiningUnit.milligramsPerDryKg),
      (0.5, MiningUnit.kilogramsPerDryTonne),
    ]) {
      for (final (mass, massUnit) in [
        (2.0, MiningUnit.tonne),
        (2000.0, MiningUnit.kilogram),
      ]) {
        _expectMeasurement(
          calculateReagentConsumption(
            dosage: Measurement(value, unit),
            dryOreMass: Measurement(mass, massUnit, basis: dryMassBasis),
          ).value,
          MiningUnit.gram,
          1000,
        );
      }
    }
  });

  test(
    'all formulas carry distinct IDs, version and substituted Chinese steps',
    () {
      final concentration = Measurement(3, percentMassVolume);
      final mass = Measurement(1.5, MiningUnit.gram);
      final volume = Measurement(50, MiningUnit.millilitre);
      final results = [
        calculateReagentMassFromVolume(
          concentration: concentration,
          finalVolume: volume,
        ),
        calculateFinalVolumeFromMass(
          concentration: concentration,
          reagentMass: mass,
        ),
        calculateMassVolumePercent(reagentMass: mass, finalVolume: volume),
        calculateReagentMassFromFraction(
          massFraction: Measurement(5, MiningUnit.percent),
          solutionMass: Measurement(20, MiningUnit.kilogram),
        ),
        calculateReagentConsumption(
          dosage: Measurement(500, MiningUnit.gramsPerDryTonne),
          dryOreMass: Measurement(2, MiningUnit.tonne, basis: dryMassBasis),
        ),
      ];
      expect(results.map((result) => result.formulaId).toSet(), hasLength(5));
      final number = RegExp(r'\d+(?:\.\d+)?(?:[eE][+-]?\d+)?');
      final operator = RegExp(r'[×÷*]|\s/\s');
      for (final result in results) {
        expect(result.formulaId, isNotEmpty);
        expect(result.formulaVersion, '1');
        final steps = result.steps.join('\n');
        expect(steps, matches(RegExp(r'[\u3400-\u9fff]')));
        expect(
          result.steps.any(
            (step) => step
                .split('=')
                .any(
                  (part) =>
                      number.allMatches(part).length >= 2 &&
                      operator.hasMatch(part),
                ),
          ),
          isTrue,
          reason: 'Teaching steps should show a numerical substitution: $steps',
        );
        expect(() => result.steps.add('附加步骤'), throwsUnsupportedError);
      }
      final repeated = calculateReagentMassFromVolume(
        concentration: Measurement(15, MiningUnit.concentrationGL),
        finalVolume: volume,
      );
      expect(repeated.formulaId, results.first.formulaId);
    },
  );

  test('each formula rejects the wrong dimensions for either input', () {
    final concentration = Measurement(3, percentMassVolume);
    final fraction = Measurement(3, MiningUnit.percent);
    final mass = Measurement(2, MiningUnit.gram);
    final volume = Measurement(50, MiningUnit.millilitre);
    final density = Measurement(30, MiningUnit.densityKgM3);
    final dosage = Measurement(500, MiningUnit.gramsPerDryTonne);
    final ore = Measurement(2, MiningUnit.tonne, basis: dryMassBasis);
    for (final invoke in [
      () => calculateReagentMassFromVolume(
        concentration: fraction,
        finalVolume: volume,
      ),
      () => calculateReagentMassFromVolume(
        concentration: density,
        finalVolume: volume,
      ),
      () => calculateReagentMassFromVolume(
        concentration: concentration,
        finalVolume: mass,
      ),
      () => calculateFinalVolumeFromMass(
        concentration: fraction,
        reagentMass: mass,
      ),
      () => calculateFinalVolumeFromMass(
        concentration: concentration,
        reagentMass: volume,
      ),
      () =>
          calculateMassVolumePercent(reagentMass: volume, finalVolume: volume),
      () => calculateMassVolumePercent(reagentMass: mass, finalVolume: mass),
      () => calculateReagentMassFromFraction(
        massFraction: concentration,
        solutionMass: mass,
      ),
      () => calculateReagentMassFromFraction(
        massFraction: fraction,
        solutionMass: volume,
      ),
      () => calculateReagentConsumption(dosage: concentration, dryOreMass: ore),
      () => calculateReagentConsumption(dosage: dosage, dryOreMass: volume),
    ]) {
      expect(invoke, _unitError(UnitError.incompatibleUnits));
    }
  });

  test('dosage requires an explicit dry basis on the dry ore mass', () {
    for (final basis in ['', '湿基']) {
      expect(
        () => calculateReagentConsumption(
          dosage: Measurement(
            500,
            MiningUnit.gramsPerDryTonne,
            basis: dryMassBasis,
          ),
          dryOreMass: Measurement(2, MiningUnit.tonne, basis: basis),
        ),
        _formulaError(FormulaError.invalidBasis, 'dryOreMass'),
      );
    }
  });

  test('zero denominators use formula errors with their parameter names', () {
    final mass = Measurement(1.5, MiningUnit.gram);
    final zeroMass = Measurement(0, MiningUnit.gram);
    for (final reagentMass in [mass, zeroMass]) {
      expect(
        () => calculateFinalVolumeFromMass(
          concentration: Measurement(0, percentMassVolume),
          reagentMass: reagentMass,
        ),
        _formulaError(FormulaError.zeroDenominator, 'concentration'),
      );
      expect(
        () => calculateMassVolumePercent(
          reagentMass: reagentMass,
          finalVolume: Measurement(0, MiningUnit.millilitre),
        ),
        _formulaError(FormulaError.zeroDenominator, 'finalVolume'),
      );
    }
  });

  test('zero numerators and factors produce zero in the requested units', () {
    final zeroMass = Measurement(0, MiningUnit.gram);
    final concentration = Measurement(3, percentMassVolume);
    final volume = Measurement(50, MiningUnit.millilitre);
    for (final (result, unit) in [
      (
        calculateReagentMassFromVolume(
          concentration: Measurement(0, percentMassVolume),
          finalVolume: volume,
        ),
        MiningUnit.gram,
      ),
      (
        calculateReagentMassFromVolume(
          concentration: concentration,
          finalVolume: Measurement(0, MiningUnit.millilitre),
        ),
        MiningUnit.gram,
      ),
      (
        calculateFinalVolumeFromMass(
          concentration: concentration,
          reagentMass: zeroMass,
        ),
        MiningUnit.millilitre,
      ),
      (
        calculateMassVolumePercent(reagentMass: zeroMass, finalVolume: volume),
        percentMassVolume,
      ),
      (
        calculateReagentMassFromFraction(
          massFraction: Measurement(0, MiningUnit.percent),
          solutionMass: Measurement(20, MiningUnit.kilogram),
        ),
        MiningUnit.gram,
      ),
      (
        calculateReagentConsumption(
          dosage: Measurement(500, MiningUnit.gramsPerDryTonne),
          dryOreMass: Measurement(0, MiningUnit.tonne, basis: dryMassBasis),
        ),
        MiningUnit.gram,
      ),
    ]) {
      _expectMeasurement(result.value, unit, 0);
    }
  });

  test('numeric results retain precision beyond displayed digits', () {
    _expectMeasurement(
      calculateFinalVolumeFromMass(
        concentration: Measurement(3, percentMassVolume),
        reagentMass: Measurement(1, MiningUnit.gram),
      ).value,
      MiningUnit.millilitre,
      100 / 3,
    );
    _expectMeasurement(
      calculateMassVolumePercent(
        reagentMass: Measurement(1, MiningUnit.gram),
        finalVolume: Measurement(3, MiningUnit.millilitre),
      ).value,
      percentMassVolume,
      100 / 3,
    );
  });

  test(
    'finite final results survive overflow and underflow of intermediate units',
    () {
      _expectMeasurement(
        calculateReagentMassFromVolume(
          concentration: Measurement(1e308, percentMassVolume),
          finalVolume: Measurement(1e-4, MiningUnit.millilitre),
        ).value,
        MiningUnit.gram,
        1e302,
      );
      final tiny = calculateReagentConsumption(
        dosage: Measurement(1000, MiningUnit.gramsPerDryTonne),
        dryOreMass: Measurement(
          double.minPositive,
          MiningUnit.kilogram,
          basis: dryMassBasis,
        ),
      );
      expect(tiny.value.unit, MiningUnit.gram);
      expect(tiny.value.value, double.minPositive);
    },
  );

  test(
    'the smallest positive mass can yield a representable mass/volume percent',
    () {
      final result = calculateMassVolumePercent(
        reagentMass: Measurement(double.minPositive, MiningUnit.gram),
        finalVolume: Measurement(100, MiningUnit.millilitre),
      );

      expect(result.value.unit, percentMassVolume);
      expect(result.value.value, double.minPositive);
    },
  );

  test(
    'positive results outside the representable range fail with outOfRange',
    () {
      for (final invoke in [
        () => calculateReagentMassFromVolume(
          concentration: Measurement(double.maxFinite, percentMassVolume),
          finalVolume: Measurement(1, MiningUnit.litre),
        ),
        () => calculateFinalVolumeFromMass(
          concentration: Measurement(double.minPositive, percentMassVolume),
          reagentMass: Measurement(1, MiningUnit.gram),
        ),
        () => calculateMassVolumePercent(
          reagentMass: Measurement(double.minPositive, MiningUnit.gram),
          finalVolume: Measurement(double.maxFinite, MiningUnit.litre),
        ),
        () => calculateReagentMassFromFraction(
          massFraction: Measurement(double.minPositive, MiningUnit.percent),
          solutionMass: Measurement(1, MiningUnit.gram),
        ),
        () => calculateReagentConsumption(
          dosage: Measurement(double.maxFinite, MiningUnit.gramsPerDryTonne),
          dryOreMass: Measurement(2, MiningUnit.tonne, basis: dryMassBasis),
        ),
      ]) {
        expect(invoke, _unitError(UnitError.outOfRange));
      }
    },
  );
}
