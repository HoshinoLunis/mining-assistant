import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

const _percent = MiningUnit.percent;
const _fraction = MiningUnit.fraction;
const _ml = MiningUnit.millilitre;
const _l = MiningUnit.litre;
const _g = MiningUnit.gram;
const _kg = MiningUnit.kilogram;
const _t = MiningUnit.tonne;
const _gl = MiningUnit.concentrationGL;
const _mv = MiningUnit.percentMassVolume;
const _gPerT = MiningUnit.gramsPerDryTonne;

Measurement _dry(double value, [MiningUnit unit = _kg]) =>
    Measurement(value, unit, basis: dryMassBasis);

Measurement _grade(
  double value, {
  MiningUnit unit = _percent,
  String basis = 'Fe',
}) => Measurement(value, unit, basis: basis);

Matcher _formulaError(FormulaError code, String parameter) => throwsA(
  isA<FormulaException>()
      .having((error) => error.code, 'code', code)
      .having((error) => error.parameter, 'parameter', parameter),
);

Matcher _unitError(UnitError code) =>
    throwsA(isA<UnitException>().having((error) => error.code, 'code', code));

void _expectMeasurement(Measurement actual, MiningUnit unit, double expected) {
  expect(actual.unit, unit);
  expect(
    actual.value,
    expected == 0 ? 0 : closeTo(expected, expected.abs() * 1e-12),
  );
}

void main() {
  group('yield-grade-recovery triangle', () {
    test('solves all four targets with consistent enrichment ratio', () {
      final rec = calculateYieldGradeRecovery(
        target: YieldGradeRecoveryTarget.recovery,
        yieldRate: Measurement(36, _percent),
        feedGrade: _grade(0.30, unit: _fraction),
        concentrateGrade: _grade(65),
      );
      expect(rec.formulaId, 'yield_grade_recovery');
      expect(rec.formulaVersion, '1');
      expect(rec.resultLabel, '精矿回收率');
      _expectMeasurement(rec.value, _percent, 78);
      expect(rec.additionalScalars['富集比']!.value, closeTo(65 / 30, 1e-12));

      final yld = calculateYieldGradeRecovery(
        target: YieldGradeRecoveryTarget.yieldRate,
        feedGrade: _grade(30),
        concentrateGrade: _grade(65),
        recovery: Measurement(0.78, _fraction),
      );
      expect(yld.resultLabel, '精矿产率');
      _expectMeasurement(yld.value, _percent, 36);

      final conc = calculateYieldGradeRecovery(
        target: YieldGradeRecoveryTarget.concentrateGrade,
        yieldRate: Measurement(36, _percent),
        feedGrade: _grade(30),
        recovery: Measurement(78, _percent),
      );
      expect(conc.resultLabel, '精矿品位');
      expect(conc.value.basis, 'Fe');
      _expectMeasurement(conc.value, _percent, 65);

      final feed = calculateYieldGradeRecovery(
        target: YieldGradeRecoveryTarget.feedGrade,
        yieldRate: Measurement(36, _percent),
        concentrateGrade: _grade(65),
        recovery: Measurement(78, _percent),
      );
      expect(feed.resultLabel, '给矿品位');
      expect(feed.value.basis, 'Fe');
      _expectMeasurement(feed.value, _percent, 30);

      // Output grade follows the input grade unit (including g/t).
      final feedGt = calculateYieldGradeRecovery(
        target: YieldGradeRecoveryTarget.feedGrade,
        yieldRate: Measurement(25, _percent),
        concentrateGrade: _grade(
          200,
          unit: MiningUnit.gradeGramsPerTonne,
          basis: '',
        ),
        recovery: Measurement(50, _percent),
      );
      expect(feedGt.value.basis, isEmpty);
      _expectMeasurement(feedGt.value, MiningUnit.gradeGramsPerTonne, 100);
    });

    test('validates denominators, conservation, labels and unit kinds', () {
      expect(
        () => calculateYieldGradeRecovery(
          target: YieldGradeRecoveryTarget.recovery,
          yieldRate: Measurement(10, _percent),
          feedGrade: _grade(0),
          concentrateGrade: _grade(20),
        ),
        _formulaError(FormulaError.zeroDenominator, 'feedGrade'),
      );
      expect(
        () => calculateYieldGradeRecovery(
          target: YieldGradeRecoveryTarget.yieldRate,
          feedGrade: _grade(2),
          concentrateGrade: _grade(0),
          recovery: Measurement(50, _percent),
        ),
        _formulaError(FormulaError.zeroDenominator, 'concentrateGrade'),
      );
      expect(
        () => calculateYieldGradeRecovery(
          target: YieldGradeRecoveryTarget.concentrateGrade,
          yieldRate: Measurement(0, _percent),
          feedGrade: _grade(2),
          recovery: Measurement(50, _percent),
        ),
        _formulaError(FormulaError.zeroDenominator, 'yieldRate'),
      );
      expect(
        () => calculateYieldGradeRecovery(
          target: YieldGradeRecoveryTarget.feedGrade,
          yieldRate: Measurement(10, _percent),
          concentrateGrade: _grade(20),
          recovery: Measurement(0, _percent),
        ),
        _formulaError(FormulaError.zeroDenominator, 'recovery'),
      );
      expect(
        () => calculateYieldGradeRecovery(
          target: YieldGradeRecoveryTarget.recovery,
          yieldRate: Measurement(50, _percent),
          feedGrade: _grade(10),
          concentrateGrade: _grade(25),
        ),
        _formulaError(FormulaError.componentExceedsFeed, 'concentrateGrade'),
      );
      _expectMeasurement(
        calculateYieldGradeRecovery(
          target: YieldGradeRecoveryTarget.yieldRate,
          feedGrade: _grade(5),
          concentrateGrade: _grade(50),
          recovery: Measurement(99, _percent),
        ).value,
        _percent,
        9.9,
      );
      expect(
        () => calculateYieldGradeRecovery(
          target: YieldGradeRecoveryTarget.recovery,
          yieldRate: Measurement(90, _percent),
          feedGrade: _grade(20),
          concentrateGrade: _grade(10),
        ),
        // gangue = 0.9 * 0.9 = 0.81 > 0.80
        _formulaError(FormulaError.gangueExceedsFeed, 'concentrateGrade'),
      );
      expect(
        () => calculateYieldGradeRecovery(
          target: YieldGradeRecoveryTarget.recovery,
          yieldRate: Measurement(20, _percent),
          feedGrade: _grade(2, basis: 'Cu'),
          concentrateGrade: _grade(5, basis: 'Zn'),
        ),
        _formulaError(FormulaError.invalidBasis, 'concentrateGrade'),
      );
      expect(
        calculateYieldGradeRecovery(
          target: YieldGradeRecoveryTarget.feedGrade,
          yieldRate: Measurement(20, _percent),
          concentrateGrade: _grade(0),
          recovery: Measurement(100, _percent),
        ).notes.single,
        contains('富集比无定义'),
      );
      expect(
        () => calculateYieldGradeRecovery(
          target: YieldGradeRecoveryTarget.recovery,
          yieldRate: Measurement(20, _kg),
          feedGrade: _grade(2),
          concentrateGrade: _grade(5),
        ),
        _unitError(UnitError.incompatibleUnits),
      );
    });
  });

  group('enhanced three-grade balance', () {
    test('reports enrichment ratio and optional raw-ore yield', () {
      final v1 = calculateThreeGrade(
        feedGrade: _grade(4, basis: 'Cu'),
        concentrateGrade: _grade(10, basis: 'Cu'),
        tailingsGrade: _grade(2, basis: 'Cu'),
      );
      expect(v1.formulaVersion, '1');
      expect(v1.additionalScalars['富集比']!.value, 2.5);
      expect(v1.additionalValues.containsKey('精矿对原矿产率'), isFalse);

      final v2 = calculateThreeGrade(
        feedGrade: _grade(0.30, unit: _fraction, basis: 'Fe'),
        concentrateGrade: _grade(65, basis: 'Fe'),
        tailingsGrade: _grade(10, basis: 'Fe'),
        feedYieldToOriginal: Measurement(55, _percent),
      );
      expect(v2.formulaVersion, '2');
      // yield = 20 / 55 = 36.3636...%, to raw ore = (20/55)*0.55 = 20%
      _expectMeasurement(v2.additionalValues['精矿对原矿产率']!, _percent, 20);
      expect(v2.additionalScalars['富集比']!.value, closeTo(65 / 30, 1e-12));

      final zeroFeed = calculateThreeGrade(
        feedGrade: _grade(0, basis: 'Fe'),
        concentrateGrade: _grade(20, basis: 'Fe'),
        tailingsGrade: _grade(0, basis: 'Fe'),
        feedYieldToOriginal: Measurement(0.5, _fraction),
      );
      expect(zeroFeed.additionalScalars, isEmpty);
      _expectMeasurement(zeroFeed.additionalValues['精矿对原矿产率']!, _percent, 0);
      expect(zeroFeed.notes.single, contains('精矿回收率无定义'));
    });
  });

  group('multi-stage reagent dosage', () {
    test('sums multiple stages and computes total mass and dry-ore dosage', () {
      final result = calculateDosageFromVolumes(
        dryOreMass: _dry(450, _g),
        concentration: Measurement(5, _mv),
        stages: [
          (name: '粗Ⅰ', volume: Measurement(0.4, _ml)),
          (name: '精Ⅰ', volume: Measurement(0.3, _ml)),
          (name: '精Ⅱ', volume: Measurement(0.0002, _l)),
        ],
      );
      expect(result.formulaId, 'dosage_from_volume');
      expect(result.formulaVersion, '2');
      _expectMeasurement(result.value, _gPerT, 100);
      _expectMeasurement(result.additionalValues['合计溶液体积']!, _ml, 0.9);
      _expectMeasurement(result.additionalValues['药剂总质量']!, _g, 0.045);
      expect(result.steps.join('\n'), contains('粗Ⅰ 加药体积'));
      expect(result.steps.join('\n'), contains('精Ⅱ 加药体积'));
    });

    test('validates stages, dry basis and zero dry ore mass', () {
      expect(
        () => calculateDosageFromVolumes(
          dryOreMass: _dry(2, _t),
          concentration: Measurement(50, _gl),
          stages: const [],
        ),
        _formulaError(FormulaError.emptyProducts, 'stages'),
      );
      expect(
        () => calculateDosageFromVolumes(
          dryOreMass: _dry(0),
          concentration: Measurement(50, _gl),
          stages: [(name: '', volume: Measurement(10, _ml))],
        ),
        _formulaError(FormulaError.zeroDenominator, 'dryOreMass'),
      );
      expect(
        () => calculateDosageFromVolumes(
          dryOreMass: Measurement(2, _t, basis: wetMassBasis),
          concentration: Measurement(50, _gl),
          stages: [(name: '', volume: Measurement(10, _ml))],
        ),
        _formulaError(FormulaError.invalidBasis, 'dryOreMass'),
      );
    });
  });
}
