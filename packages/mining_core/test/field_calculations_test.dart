import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

const _kg = MiningUnit.kilogram;
const _g = MiningUnit.gram;
const _t = MiningUnit.tonne;
const _percent = MiningUnit.percent;
const _fraction = MiningUnit.fraction;
const _gl = MiningUnit.concentrationGL;
const _ml = MiningUnit.millilitre;
const _gPerT = MiningUnit.gramsPerDryTonne;

Measurement _dry(double value, [MiningUnit unit = _kg]) =>
    Measurement(value, unit, basis: dryMassBasis);

Measurement _grade(double value, [MiningUnit unit = _percent]) =>
    Measurement(value, unit, basis: 'Cu');

Matcher _formulaError(FormulaError code, String parameter) => throwsA(
  isA<FormulaException>()
      .having((error) => error.code, 'code', code)
      .having((error) => error.parameter, 'parameter', parameter),
);

void _expectMeasurement(
  Measurement measurement,
  MiningUnit unit,
  double value,
) {
  expect((measurement.unit, measurement.value), (unit, value));
}

void main() {
  test('single-product recovery names its actual denominator stream', () {
    final operation = calculateMetalRecovery(
      feedMass: _dry(100),
      feedGrade: _grade(0.02, _fraction),
      productMass: _dry(25),
      productGrade: _grade(5),
    );
    final original = calculateMetalRecovery(
      feedMass: _dry(200),
      feedGrade: _grade(2),
      productMass: _dry(25),
      productGrade: _grade(5),
      basis: RecoveryBasis.originalOre,
    );
    _expectMeasurement(operation.value, _percent, 62.5);
    _expectMeasurement(original.value, _percent, 31.25);
    expect(operation.resultLabel, '作业回收率');
    expect(original.resultLabel, '原矿回收率');
    expect(original.value.basis, '原矿中 Cu 的质量');
    expect(original.steps.join('\n'), contains('原矿中 Cu 的质量'));
  });

  test(
    'single-product recovery checks remaining material and exact equality',
    () {
      for (final basis in RecoveryBasis.values) {
        expect(
          () => calculateMetalRecovery(
            feedMass: _dry(100),
            feedGrade: _grade(20),
            productMass: _dry(90000, _g),
            productGrade: _grade(0.1, _fraction),
            basis: basis,
          ),
          _formulaError(FormulaError.gangueExceedsFeed, 'productGrade'),
        );
      }
      final boundary = calculateMetalRecovery(
        feedMass: _dry(100),
        feedGrade: _grade(20),
        productMass: _dry(80000, _g),
        productGrade: _grade(0),
      );
      _expectMeasurement(boundary.value, _percent, 0);
    },
  );

  test('selected products divide by component mass in all products', () {
    final products = [
      (mass: _dry(25), grade: _grade(8)),
      (mass: _dry(45000, _g), grade: _grade(0.02, _fraction)),
      (mass: _dry(0.03, _t), grade: _grade(1)),
      (mass: _dry(0), grade: _grade(100)),
    ];
    final result = calculateProductRecovery(
      products: products,
      selectedIndices: {0, 2},
    );
    expect(result.formulaId, 'product_recovery');
    expect(result.value.basis, '全部产品中 Cu 的总质量');
    _expectMeasurement(result.value, _percent, 71.875);
    expect(result.steps.join('\n'), contains('1、3'));
    expect(() => result.notes.clear(), throwsUnsupportedError);
    for (final (selection, expected) in [
      ({3}, 0.0),
      ({0, 1, 2, 3}, 100.0),
    ]) {
      final recovery = calculateProductRecovery(
        products: products,
        selectedIndices: selection,
      );
      _expectMeasurement(recovery.value, _percent, expected);
    }
  });

  test('product recovery validates selections and total component mass', () {
    final products = [(mass: _dry(100), grade: _grade(0))];
    for (final selection in <Set<int>>[
      {},
      {-1},
      {1},
    ]) {
      expect(
        () => calculateProductRecovery(
          products: products,
          selectedIndices: selection,
        ),
        _formulaError(FormulaError.invalidProductSelection, 'selectedIndices'),
      );
    }
    expect(
      () => calculateProductRecovery(products: const [], selectedIndices: {0}),
      _formulaError(FormulaError.emptyProducts, 'products'),
    );
    expect(
      () => calculateProductRecovery(products: products, selectedIndices: {0}),
      _formulaError(FormulaError.zeroDenominator, 'products'),
    );
  });

  test('weighted grade reports the dry mass and component mass totals', () {
    final result = calculateWeightedGrade(
      products: [
        (mass: _dry(25000, _g), grade: _grade(0.08, _fraction)),
        (mass: _dry(0.075, _t), grade: _grade(4)),
      ],
    );
    expect(result.formulaId, 'weighted_grade');
    expect(result.value.basis, 'Cu');
    // Output grade unit follows the first product's grade unit (kg/kg).
    _expectMeasurement(result.value, _fraction, 0.05);
    _expectMeasurement(result.additionalValues['干产品总质量']!, _kg, 100);
    _expectMeasurement(result.additionalValues['目标组分总质量']!, _kg, 5);
    expect(() => result.additionalValues.clear(), throwsUnsupportedError);

    final percentResult = calculateWeightedGrade(
      products: [
        (mass: _dry(25000, _g), grade: _grade(8)),
        (mass: _dry(0.075, _t), grade: _grade(0.04, _fraction)),
      ],
    );
    _expectMeasurement(percentResult.value, _percent, 5);

    final zero = calculateWeightedGrade(
      products: [(mass: _dry(1), grade: _grade(0))],
    );
    _expectMeasurement(zero.value, _percent, 0);
    _expectMeasurement(zero.additionalValues['目标组分总质量']!, _kg, 0);
  });

  test(
    'product calculations require dry mass, matching labels and a denominator',
    () {
      expect(
        () => calculateWeightedGrade(
          products: [(mass: _dry(0), grade: _grade(50))],
        ),
        _formulaError(FormulaError.zeroDenominator, 'products'),
      );
      expect(
        () => calculateWeightedGrade(
          products: [
            (mass: Measurement(5, _kg, basis: wetMassBasis), grade: _grade(4)),
          ],
        ),
        _formulaError(FormulaError.invalidBasis, 'products.0.mass'),
      );
      expect(
        () => calculateProductRecovery(
          products: [
            (mass: _dry(5), grade: _grade(4)),
            (mass: _dry(5), grade: Measurement(4, _percent, basis: 'Zn')),
          ],
          selectedIndices: {0},
        ),
        _formulaError(FormulaError.invalidBasis, 'products.1.grade'),
      );
    },
  );

  test('three grades determine concentrate yield and recovery', () {
    final result = calculateThreeGrade(
      feedGrade: _grade(0.05, _fraction),
      concentrateGrade: _grade(20),
      tailingsGrade: _grade(2),
    );
    expect(result.formulaId, 'three_grade');
    _expectMeasurement(result.value, _percent, 100 / 6);
    _expectMeasurement(result.additionalValues['精矿回收率']!, _percent, 200 / 3);
    expect(result.notes, isEmpty);

    for (final (feed, yieldPercent) in [(2.0, 0.0), (20.0, 100.0)]) {
      final boundary = calculateThreeGrade(
        feedGrade: _grade(feed),
        concentrateGrade: _grade(20),
        tailingsGrade: _grade(2),
      );
      _expectMeasurement(boundary.value, _percent, yieldPercent);
      _expectMeasurement(
        boundary.additionalValues['精矿回收率']!,
        _percent,
        yieldPercent,
      );
    }
  });

  test('three grades retain defined yield when feed component is zero', () {
    for (final (concentrate, tailings, yieldPercent) in [
      (20.0, 0.0, 0.0),
      (0.0, 20.0, 100.0),
    ]) {
      final result = calculateThreeGrade(
        feedGrade: _grade(0),
        concentrateGrade: _grade(concentrate),
        tailingsGrade: _grade(tailings),
      );
      _expectMeasurement(result.value, _percent, yieldPercent);
      expect(result.additionalValues, isEmpty);
      expect(result.notes.single, contains('精矿回收率无定义'));
    }
  });

  test('three grades permit a lower concentrate grade for an impurity', () {
    final result = calculateThreeGrade(
      feedGrade: _grade(5),
      concentrateGrade: _grade(2),
      tailingsGrade: _grade(20),
    );
    _expectMeasurement(result.value, _percent, 250 / 3);
    _expectMeasurement(result.additionalValues['精矿回收率']!, _percent, 100 / 3);
  });

  test('three grades reject infeasible or degenerate grade balances', () {
    for (final feed in [1.0, 21.0]) {
      expect(
        () => calculateThreeGrade(
          feedGrade: _grade(feed),
          concentrateGrade: _grade(20),
          tailingsGrade: _grade(2),
        ),
        _formulaError(FormulaError.invalidGradeOrder, 'feedGrade'),
      );
    }
    expect(
      () => calculateThreeGrade(
        feedGrade: _grade(2),
        concentrateGrade: _grade(0.02, _fraction),
        tailingsGrade: _grade(2),
      ),
      _formulaError(FormulaError.zeroDenominator, 'concentrateGrade'),
    );
  });

  test(
    'tare subtraction uses gross units and exact decimal mass comparison',
    () {
      final net = calculateNetMass(
        grossMass: Measurement(58.3, _g),
        tareMass: Measurement(0.03, _kg),
      );
      expect(net.formulaId, 'net_mass');
      _expectMeasurement(net.value, _g, 28.3);
      final equal = calculateNetMass(
        grossMass: Measurement(1.001, _kg),
        tareMass: Measurement(1001, _g),
      );
      _expectMeasurement(equal.value, _kg, 0);
      expect(
        () => calculateNetMass(
          grossMass: Measurement(1.000002, _kg),
          tareMass: Measurement(1000.0020000000001, _g),
        ),
        _formulaError(FormulaError.tareExceedsGross, 'tareMass'),
      );
    },
  );

  test('wet-basis moisture returns dry mass in the original mass unit', () {
    final wet = Measurement(100, _t, basis: wetMassBasis);
    for (final (moisture, expected) in [
      (Measurement(0.08, _fraction), 92.0),
      (Measurement(0, _percent), 100.0),
      (Measurement(100, _percent), 0.0),
    ]) {
      final dry = calculateDryMassFromMoisture(
        wetMass: wet,
        moisture: moisture,
      );
      expect(dry.formulaId, 'dry_mass_from_moisture');
      expect(dry.value.basis, dryMassBasis);
      _expectMeasurement(dry.value, _t, expected);
    }
    expect(
      () => calculateDryMassFromMoisture(
        wetMass: _dry(100),
        moisture: Measurement(8, _percent),
      ),
      _formulaError(FormulaError.invalidBasis, 'wetMass'),
    );
  });

  test(
    'moisture from wet and dry mass supports mixed units and validates bounds',
    () {
      final result = calculateMoistureFromWetAndDry(
        wetMass: Measurement(100, _g, basis: wetMassBasis),
        dryMass: _dry(0.092, _kg),
      );
      expect(result.formulaId, 'moisture_from_wet_dry');
      expect(result.formulaVersion, '1');
      expect(result.resultLabel, '湿基含水率');
      expect(result.value.basis, '湿样总质量');
      _expectMeasurement(result.value, _percent, 8);
      _expectMeasurement(result.additionalValues['水分质量']!, _g, 8);

      final zeroWater = calculateMoistureFromWetAndDry(
        wetMass: Measurement(1.001, _kg, basis: wetMassBasis),
        dryMass: _dry(1001, _g),
      );
      _expectMeasurement(zeroWater.value, _percent, 0);
      _expectMeasurement(zeroWater.additionalValues['水分质量']!, _kg, 0);

      final allWater = calculateMoistureFromWetAndDry(
        wetMass: Measurement(50, _g, basis: wetMassBasis),
        dryMass: _dry(0, _g),
      );
      _expectMeasurement(allWater.value, _percent, 100);
      _expectMeasurement(allWater.additionalValues['水分质量']!, _g, 50);

      expect(
        () => calculateMoistureFromWetAndDry(
          wetMass: Measurement(0, _g, basis: wetMassBasis),
          dryMass: _dry(0, _g),
        ),
        _formulaError(FormulaError.zeroDenominator, 'wetMass'),
      );
      expect(
        () => calculateMoistureFromWetAndDry(
          wetMass: Measurement(100, _g, basis: wetMassBasis),
          dryMass: _dry(100.001, _g),
        ),
        _formulaError(FormulaError.productExceedsFeed, 'dryMass'),
      );
      expect(
        () => calculateMoistureFromWetAndDry(
          wetMass: _dry(100, _g),
          dryMass: _dry(90, _g),
        ),
        _formulaError(FormulaError.invalidBasis, 'wetMass'),
      );
      expect(
        () => calculateMoistureFromWetAndDry(
          wetMass: Measurement(100, _g, basis: wetMassBasis),
          dryMass: Measurement(90, _g, basis: wetMassBasis),
        ),
        _formulaError(FormulaError.invalidBasis, 'dryMass'),
      );
    },
  );

  test('solution volume and dry-ore dosage are inverse calculations', () {
    final ore = _dry(450, _g);
    final dosage = calculateDosageFromVolume(
      dryOreMass: ore,
      concentration: Measurement(50, _gl),
      solutionVolume: Measurement(0.9, _ml),
    );
    expect(dosage.formulaId, 'dosage_from_volume');
    _expectMeasurement(dosage.value, _gPerT, 100);
    final volume = calculateVolumeFromDosage(
      dryOreMass: ore,
      concentration: Measurement(5, MiningUnit.percentMassVolume),
      dosage: dosage.value,
    );
    expect(volume.formulaId, 'volume_from_dosage');
    _expectMeasurement(volume.value, _ml, 0.9);
  });

  test('dosage formulae distinguish zero results from undefined division', () {
    final concentration = Measurement(50, _gl);
    final zeroVolume = Measurement(0, _ml);
    final zeroDosage = Measurement(0, _gPerT);
    _expectMeasurement(
      calculateDosageFromVolume(
        dryOreMass: _dry(450, _g),
        concentration: concentration,
        solutionVolume: zeroVolume,
      ).value,
      _gPerT,
      0,
    );
    _expectMeasurement(
      calculateVolumeFromDosage(
        dryOreMass: _dry(450, _g),
        concentration: concentration,
        dosage: zeroDosage,
      ).value,
      _ml,
      0,
    );
    expect(
      () => calculateDosageFromVolume(
        dryOreMass: _dry(0),
        concentration: concentration,
        solutionVolume: zeroVolume,
      ),
      _formulaError(FormulaError.zeroDenominator, 'dryOreMass'),
    );
    expect(
      () => calculateVolumeFromDosage(
        dryOreMass: _dry(450, _g),
        concentration: Measurement(0, _gl),
        dosage: zeroDosage,
      ),
      _formulaError(FormulaError.zeroDenominator, 'concentration'),
    );
    expect(
      () => calculateVolumeFromDosage(
        dryOreMass: Measurement(450, _g, basis: wetMassBasis),
        concentration: concentration,
        dosage: zeroDosage,
      ),
      _formulaError(FormulaError.invalidBasis, 'dryOreMass'),
    );
  });

  test('slurry target determines water to add, remove or leave in place', () {
    for (final (target, unit, targetWater, label, adjustment) in [
      (50.0, _percent, 60.0, '需加水量', 20.0),
      (0.6, _fraction, 40.0, '需调整水量', 0.0),
      (75.0, _percent, 20.0, '需减水量', 20.0),
      (1.0, _fraction, 0.0, '需减水量', 40.0),
    ]) {
      final result = calculateSlurryWaterAdjustment(
        drySolidsMass: _dry(60000, _g),
        currentWaterMass: Measurement(40, _kg),
        targetSolidsFraction: Measurement(target, unit),
      );
      expect(result.formulaId, 'slurry_water_adjustment');
      _expectMeasurement(result.value, _kg, targetWater);
      expect(result.additionalValues.keys, [label]);
      _expectMeasurement(result.additionalValues[label]!, _kg, adjustment);
    }
  });

  test(
    'slurry adjustment validates solids mass and the target denominator',
    () {
      expect(
        () => calculateSlurryWaterAdjustment(
          drySolidsMass: _dry(60),
          currentWaterMass: Measurement(0, _kg),
          targetSolidsFraction: Measurement(0, _percent),
        ),
        _formulaError(FormulaError.zeroDenominator, 'targetSolidsFraction'),
      );
      expect(
        () => calculateSlurryWaterAdjustment(
          drySolidsMass: _dry(0),
          currentWaterMass: Measurement(40, _kg),
          targetSolidsFraction: Measurement(50, _percent),
        ),
        _formulaError(FormulaError.nonPositiveValue, 'drySolidsMass'),
      );
    },
  );
}
