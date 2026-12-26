import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

const _kg = MiningUnit.kilogram;
const _g = MiningUnit.gram;
const _t = MiningUnit.tonne;
const _percent = MiningUnit.percent;
const _fraction = MiningUnit.fraction;

Measurement _dry(double value, [MiningUnit unit = _kg]) =>
    Measurement(value, unit, basis: dryMassBasis);

Measurement _component(double value, [MiningUnit unit = _kg]) =>
    Measurement(value, unit, basis: 'Cu');

Measurement _grade(double value, [MiningUnit unit = _percent]) =>
    Measurement(value, unit, basis: 'Cu');

Matcher _formulaError(FormulaError code, String parameter) => throwsA(
  isA<FormulaException>()
      .having((error) => error.code, 'code', code)
      .having((error) => error.parameter, 'parameter', parameter),
);

Matcher _unitError(UnitError code) =>
    throwsA(isA<UnitException>().having((error) => error.code, 'code', code));

void _expectValue(FormulaResult result, MiningUnit unit, double value) {
  expect(result.value.unit, unit);
  expect(result.value.value, value);
}

void main() {
  test('fixed Cu balance gives 25% yield and 62.5% recovery', () {
    final feed = _dry(100);
    final product = _dry(25);
    final feedGrade = _grade(2);
    final productGrade = _grade(5);
    final feedCu = calculateContainedMass(
      drySampleMass: feed,
      grade: feedGrade,
    );
    final productCu = calculateContainedMass(
      drySampleMass: product,
      grade: productGrade,
    );
    _expectValue(feedCu, _kg, 2);
    _expectValue(productCu, _kg, 1.25);
    _expectValue(calculateDryYield(feed: feed, product: product), _percent, 25);

    final measuredFeedGrade = calculateGrade(
      componentMass: feedCu.value,
      drySampleMass: feed,
    );
    final measuredProductGrade = calculateGrade(
      componentMass: productCu.value,
      drySampleMass: product,
    );
    _expectValue(measuredFeedGrade, _percent, 2);
    _expectValue(measuredProductGrade, _percent, 5);
    for (final result in [
      feedCu,
      productCu,
      measuredFeedGrade,
      measuredProductGrade,
    ]) {
      expect(result.value.basis, 'Cu');
    }

    final recovery = calculateMetalRecovery(
      feedMass: feed,
      feedGrade: measuredFeedGrade.value,
      productMass: product,
      productGrade: measuredProductGrade.value,
    );
    _expectValue(recovery, _percent, 62.5);
    expect(recovery.value.basis, '作业给矿中 Cu 的质量');
  });

  test('mixed mass and grade units preserve calculated values', () {
    final feed = _dry(0.1, _t);
    final product = _dry(25000, _g);
    final feedGrade = calculateGrade(
      componentMass: _component(2000000, MiningUnit.milligram),
      drySampleMass: feed,
    );
    _expectValue(feedGrade, _percent, 2);
    expect(feedGrade.value.inUnit(_fraction).value, 0.02);
    final contained = calculateContainedMass(
      drySampleMass: product,
      grade: _grade(0.05, _fraction),
    );
    _expectValue(contained, _kg, 1.25);
    expect(contained.value.inUnit(_g).value, 1250);
    _expectValue(
      calculateMetalRecovery(
        feedMass: feed,
        feedGrade: feedGrade.value.inUnit(_fraction),
        productMass: product,
        productGrade: _grade(5),
      ),
      _percent,
      62.5,
    );
  });

  test('formula IDs, versions and Chinese substitution steps are stable', () {
    for (final product in [_dry(20), _dry(30)]) {
      final results = {
        'component_grade': calculateGrade(
          componentMass: _component(1),
          drySampleMass: product,
        ),
        'contained_component_mass': calculateContainedMass(
          drySampleMass: product,
          grade: _grade(5),
        ),
        'metal_recovery': calculateMetalRecovery(
          feedMass: _dry(100),
          feedGrade: _grade(2),
          productMass: product,
          productGrade: _grade(5),
        ),
      };
      final number = RegExp(r'\d+(?:\.\d+)?(?:[eE][+-]?\d+)?');
      final operator = RegExp(r'[×÷*]|\s/\s');
      for (final entry in results.entries) {
        final result = entry.value;
        expect(result.formulaId, entry.key);
        expect(
          result.formulaVersion,
          entry.key == 'metal_recovery' ? '2' : '1',
        );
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

  test('every sample mass requires an explicit dry basis', () {
    for (final basis in ['', '湿基']) {
      final wet = Measurement(25, _kg, basis: basis);
      for (final (invoke, parameter) in [
        (
          () =>
              calculateGrade(componentMass: _component(1), drySampleMass: wet),
          'drySampleMass',
        ),
        (
          () => calculateContainedMass(drySampleMass: wet, grade: _grade(1)),
          'drySampleMass',
        ),
        (
          () => calculateMetalRecovery(
            feedMass: wet,
            feedGrade: _grade(5),
            productMass: _dry(10),
            productGrade: _grade(5),
          ),
          'feedMass',
        ),
        (
          () => calculateMetalRecovery(
            feedMass: _dry(100),
            feedGrade: _grade(5),
            productMass: wet,
            productGrade: _grade(5),
          ),
          'productMass',
        ),
      ]) {
        expect(invoke, _formulaError(FormulaError.invalidBasis, parameter));
      }
    }
  });

  test('standalone grade accepts an optional component label', () {
    for (final label in ['', ' \t ', ' Cu ']) {
      final grade = calculateGrade(
        componentMass: Measurement(2, _kg, basis: label),
        drySampleMass: _dry(100),
      );
      _expectValue(grade, _percent, 2);
      expect(grade.value.basis, label.trim());
      expect(
        grade.steps.last,
        startsWith(label.trim().isEmpty ? '干基品位' : 'Cu 品位'),
      );
    }
  });

  test(
    'other component formulas allow optional labels and reject mismatch',
    () {
      for (final blank in ['', ' \t ']) {
        final unlabeled = Measurement(2, _percent, basis: blank);
        final contained = calculateContainedMass(
          drySampleMass: _dry(100),
          grade: unlabeled,
        );
        _expectValue(contained, _kg, 2);
        expect(contained.value.basis, isEmpty);

        final recovery = calculateMetalRecovery(
          feedMass: _dry(100),
          feedGrade: unlabeled,
          productMass: _dry(25),
          productGrade: Measurement(5, _percent, basis: blank),
        );
        _expectValue(recovery, _percent, 62.5);
        expect(recovery.value.basis, '作业给矿中目标组分的质量');
        expect(recovery.steps.join('\n'), isNot(contains('  ')));

        final threeGrade = calculateThreeGrade(
          feedGrade: Measurement(4, _percent, basis: blank),
          concentrateGrade: Measurement(10, _percent, basis: blank),
          tailingsGrade: Measurement(2, _percent, basis: blank),
        );
        _expectValue(threeGrade, _percent, 25);

        final weighted = calculateWeightedGrade(
          products: [
            (
              mass: _dry(2),
              grade: Measurement(
                100,
                MiningUnit.gradeGramsPerTonne,
                basis: blank,
              ),
            ),
            (
              mass: _dry(8),
              grade: Measurement(
                50,
                MiningUnit.gradeGramsPerTonne,
                basis: blank,
              ),
            ),
          ],
        );
        _expectValue(weighted, MiningUnit.gradeGramsPerTonne, 60);
        expect(weighted.value.basis, isEmpty);

        // One blank and one labeled component still must be rejected.
        expect(
          () => calculateMetalRecovery(
            feedMass: _dry(100),
            feedGrade: unlabeled,
            productMass: _dry(25),
            productGrade: _grade(2),
          ),
          _formulaError(FormulaError.invalidBasis, 'productGrade'),
        );
        expect(
          () => calculateMetalRecovery(
            feedMass: _dry(100),
            feedGrade: _grade(2),
            productMass: _dry(25),
            productGrade: unlabeled,
          ),
          _formulaError(FormulaError.invalidBasis, 'productGrade'),
        );
      }

      final feedGrade = calculateGrade(
        componentMass: Measurement(2, _kg, basis: ' Cu '),
        drySampleMass: _dry(100),
      );
      final contained = calculateContainedMass(
        drySampleMass: _dry(100),
        grade: Measurement(2, _percent, basis: ' Cu\t'),
      );
      expect(feedGrade.value.basis, 'Cu');
      expect(contained.value.basis, 'Cu');
      _expectValue(
        calculateMetalRecovery(
          feedMass: _dry(100),
          feedGrade: feedGrade.value,
          productMass: _dry(25),
          productGrade: Measurement(5, _percent, basis: ' Cu '),
        ),
        _percent,
        62.5,
      );

      for (final different in ['cu', 'Zn']) {
        expect(
          () => calculateMetalRecovery(
            feedMass: _dry(100),
            feedGrade: _grade(2),
            productMass: _dry(25),
            productGrade: Measurement(5, _percent, basis: different),
          ),
          _formulaError(FormulaError.invalidBasis, 'productGrade'),
        );
      }
    },
  );

  test('each argument rejects a different physical quantity', () {
    final volume = Measurement(1, MiningUnit.litre, basis: dryMassBasis);
    final concentration = Measurement(
      2,
      MiningUnit.percentMassVolume,
      basis: 'Cu',
    );
    final sample = _dry(100);
    final product = _dry(25);
    final grade = _grade(2);
    for (final invoke in [
      () => calculateGrade(componentMass: grade, drySampleMass: sample),
      () => calculateGrade(componentMass: _component(2), drySampleMass: volume),
      () => calculateContainedMass(drySampleMass: volume, grade: grade),
      () => calculateContainedMass(drySampleMass: sample, grade: concentration),
      () => calculateMetalRecovery(
        feedMass: volume,
        feedGrade: grade,
        productMass: product,
        productGrade: grade,
      ),
      () => calculateMetalRecovery(
        feedMass: sample,
        feedGrade: concentration,
        productMass: product,
        productGrade: grade,
      ),
      () => calculateMetalRecovery(
        feedMass: sample,
        feedGrade: grade,
        productMass: volume,
        productGrade: grade,
      ),
      () => calculateMetalRecovery(
        feedMass: sample,
        feedGrade: grade,
        productMass: product,
        productGrade: concentration,
      ),
    ]) {
      expect(invoke, _unitError(UnitError.incompatibleUnits));
    }
  });

  test('grade validates the denominator and exact mixed-unit upper limit', () {
    expect(
      () =>
          calculateGrade(componentMass: _component(0), drySampleMass: _dry(0)),
      _formulaError(FormulaError.zeroDenominator, 'drySampleMass'),
    );
    for (final (mass, sample) in [
      (_component(1001, _g), _dry(1.001)),
      (_component(1.001), _dry(1001, _g)),
    ]) {
      _expectValue(
        calculateGrade(componentMass: mass, drySampleMass: sample),
        _percent,
        100,
      );
    }
    final sample = _dry(1.000002);
    final extra = _component(1000.0020000000001, _g);
    expect(sample.inUnit(_g).value, 1000.002);
    expect(
      () => calculateGrade(componentMass: extra, drySampleMass: sample),
      _formulaError(FormulaError.componentExceedsSample, 'componentMass'),
    );
  });

  test('recovery identifies a zero feed or zero feed grade', () {
    expect(
      () => calculateMetalRecovery(
        feedMass: _dry(0),
        feedGrade: _grade(2),
        productMass: _dry(0),
        productGrade: _grade(0),
      ),
      _formulaError(FormulaError.zeroFeed, 'feedMass'),
    );
    expect(
      () => calculateMetalRecovery(
        feedMass: _dry(100),
        feedGrade: _grade(0),
        productMass: _dry(25),
        productGrade: _grade(0),
      ),
      _formulaError(FormulaError.zeroDenominator, 'feedGrade'),
    );
  });

  test('recovery applies separate total-mass and component-mass limits', () {
    expect(
      () => calculateMetalRecovery(
        feedMass: _dry(1.000002),
        feedGrade: _grade(2),
        productMass: _dry(1000.0020000000001, _g),
        productGrade: _grade(0),
      ),
      _formulaError(FormulaError.productExceedsFeed, 'productMass'),
    );
    expect(
      () => calculateMetalRecovery(
        feedMass: _dry(2),
        feedGrade: _grade(49.99999999999999),
        productMass: _dry(1000, _g),
        productGrade: _grade(1, _fraction),
      ),
      _formulaError(FormulaError.componentExceedsFeed, 'productGrade'),
    );
    _expectValue(
      calculateMetalRecovery(
        feedMass: _dry(2),
        feedGrade: _grade(50),
        productMass: _dry(1000, _g),
        productGrade: _grade(1, _fraction),
      ),
      _percent,
      100,
    );
    _expectValue(
      calculateMetalRecovery(
        feedMass: _dry(1.001),
        feedGrade: _grade(2),
        productMass: _dry(1001, _g),
        productGrade: _grade(0.02, _fraction),
      ),
      _percent,
      100,
    );
  });

  test('zero and complete component content are valid outputs', () {
    final sample = _dry(100);
    _expectValue(
      calculateGrade(componentMass: _component(0), drySampleMass: sample),
      _percent,
      0,
    );
    _expectValue(
      calculateContainedMass(drySampleMass: sample, grade: _grade(0)),
      _kg,
      0,
    );
    _expectValue(
      calculateContainedMass(drySampleMass: _dry(0), grade: _grade(100)),
      _kg,
      0,
    );
    _expectValue(
      calculateContainedMass(drySampleMass: sample, grade: _grade(100)),
      _kg,
      100,
    );
    for (final (mass, grade) in [(_dry(0), _grade(5)), (_dry(25), _grade(0))]) {
      _expectValue(
        calculateMetalRecovery(
          feedMass: sample,
          feedGrade: _grade(2),
          productMass: mass,
          productGrade: grade,
        ),
        _percent,
        0,
      );
    }
  });

  test('equivalent extreme component masses still yield exact recovery', () {
    _expectValue(
      calculateMetalRecovery(
        feedMass: _dry(1e-280),
        feedGrade: _grade(1e-100, _fraction),
        productMass: _dry(5e-278, _g),
        productGrade: _grade(2e-98),
      ),
      _percent,
      100,
    );
    _expectValue(
      calculateMetalRecovery(
        feedMass: _dry(1e308, _t),
        feedGrade: _grade(50),
        productMass: _dry(5e307, _t),
        productGrade: _grade(1, _fraction),
      ),
      _percent,
      100,
    );
    expect(
      () => calculateMetalRecovery(
        feedMass: _dry(1e-280),
        feedGrade: _grade(1e-100, _fraction),
        productMass: _dry(5e-278, _g),
        productGrade: _grade(2.0000000000000004e-98),
      ),
      _formulaError(FormulaError.componentExceedsFeed, 'productGrade'),
    );
  });

  test(
    'a representable result survives intermediate overflow or underflow',
    () {
      _expectValue(
        calculateGrade(
          componentMass: _component(1e308),
          drySampleMass: _dry(1e307, _t),
        ),
        _percent,
        1,
      );
      _expectValue(
        calculateContainedMass(
          drySampleMass: _dry(1e308, _t),
          grade: _grade(0.1),
        ),
        _kg,
        1e308,
      );
      _expectValue(
        calculateGrade(
          componentMass: _component(double.minPositive, _g),
          drySampleMass: _dry(0.1),
        ),
        _percent,
        double.minPositive,
      );
      _expectValue(
        calculateContainedMass(
          drySampleMass: _dry(100),
          grade: _grade(double.minPositive),
        ),
        _kg,
        double.minPositive,
      );
    },
  );

  test('unrepresentable positive outputs report a numeric range error', () {
    for (final invoke in [
      () => calculateGrade(
        componentMass: _component(double.minPositive, _g),
        drySampleMass: _dry(double.maxFinite, _t),
      ),
      () => calculateContainedMass(
        drySampleMass: _dry(double.maxFinite, _t),
        grade: _grade(100),
      ),
      () => calculateContainedMass(
        drySampleMass: _dry(double.minPositive, _g),
        grade: _grade(100),
      ),
      () => calculateMetalRecovery(
        feedMass: _dry(double.maxFinite, _t),
        feedGrade: _grade(100),
        productMass: _dry(double.minPositive, _g),
        productGrade: _grade(100),
      ),
    ]) {
      expect(invoke, _unitError(UnitError.outOfRange));
    }
  });
}
