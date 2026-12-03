import 'package:flutter_test/flutter_test.dart';
import 'package:mining_assistant/presentation/result_format.dart';
import 'package:mining_core/mining_core.dart';

void main() {
  test('conversion steps show exact, rounded and bounded quantities', () {
    final grams = Measurement(1000, MiningUnit.gram);
    expect(
      formatUnitConversionStep('', grams, grams.inUnit(MiningUnit.kilogram), 3),
      '单位换算：1000 g = 1 kg。',
    );
    final kilograms = Measurement(1.23456, MiningUnit.kilogram);
    expect(
      formatUnitConversionStep(
        '干产品总质量',
        kilograms,
        kilograms.inUnit(MiningUnit.gram),
        2,
      ),
      '干产品总质量单位换算：1.23 kg ≈ 1234.56 g。',
    );
    final millilitres = Measurement(50, MiningUnit.millilitre);
    expect(
      formatUnitConversionStep(
        '',
        millilitres,
        millilitres.inUnit(MiningUnit.cubicMetre),
        3,
      ),
      '单位换算：50 mL < 0.001 m³。',
    );
    final tiny = Measurement(0.00012, MiningUnit.gram);
    expect(
      formatUnitConversionStep('', tiny, tiny.inUnit(MiningUnit.milligram), 3),
      '单位换算：原结果 <0.001 g，换算后 0.12 mg。',
    );
  });

  test(
    'quantity formatting rounds to 0–6 places and trims fractional zeros',
    () {
      expect(formatQuantity(12.3456789, 'kg', -1), '12 kg');
      expect(formatQuantity(12.3456789, 'kg', 2), '12.35 kg');
      expect(formatQuantity(12.3456789, 'kg', 7), '12.345679 kg');
      expect(formatQuantity(12.5, '% (m/V)', 6), '12.5 % (m/V)');
      expect(formatQuantity(1000, '', 6), '1000');
      expect(formatQuantity(0, 'g', 6), '0 g');
      expect(formatQuantity(-0.0, 'g', 6), '0 g');
    },
  );

  test(
    'very small positive quantities and very large values stay meaningful',
    () {
      expect(formatQuantity(0.00032, 'g', 3), '<0.001 g');
      expect(formatQuantity(0.00052, 'g', 3), '0.001 g');
      expect(formatQuantity(0.001, 'g', 3), '0.001 g');
      expect(formatQuantity(0.123, 'g', 0), '<1 g');
      expect(formatQuantity(double.minPositive, 'g', 6), '<0.000001 g');
      expect(formatQuantity(double.maxFinite, 'g', 3), '1.798e+308 g');
      expect(formatQuantity(1.2e22, 'g', 6), '1.2e+22 g');
    },
  );

  test(
    'steps round matching right-hand results while preserving input text',
    () {
      expect(
        formatCalculationStep(
          '品位 = (1.123456 kg ÷ 5.67891 kg) × 100% = 19.783% 。',
          2,
          results: const [(value: 19.783, unit: '%')],
        ),
        '品位 = (1.123456 kg ÷ 5.67891 kg) × 100% ≈ 19.78% 。',
      );
      expect(
        formatCalculationStep(
          '0.0001 kg = 0.0001 kg。',
          3,
          results: const [(value: 0.0001, unit: 'kg')],
        ),
        '0.0001 kg < 0.001 kg。',
      );
      expect(
        formatCalculationStep(
          'D80 = 100 μm。',
          3,
          results: const [(value: 100, unit: 'μm')],
        ),
        'D80 = 100 μm。',
      );
      expect(
        formatCalculationStep(
          '采样 A1.001 = 0.0001。',
          3,
          results: const [(value: 1, unit: 'kg')],
        ),
        '采样 A1.001 = 0.0001。',
      );
    },
  );

  test('intermediate step quantities are rounded without touching inputs', () {
    expect(
      formatCalculationStep(
        '粗Ⅰk：净干重 150.0 g，产率 37.5 %，Zn 分配率 19.148936170212767 %。',
        2,
        results: const [],
        stepQuantities: const [
          (value: 150.0, unit: 'g'),
          (value: 37.5, unit: '%'),
          (value: 19.148936170212767, unit: '%'),
        ],
      ),
      '粗Ⅰk：净干重 150 g，产率 37.5 %，Zn 分配率 19.15 %。',
    );
    expect(
      formatCalculationStep(
        '插值比例 = (75.5% − 61.0%) ÷ (90.0% − 61.0%) = 0.7142857142857143。',
        2,
        results: const [],
        stepQuantities: const [(value: 0.7142857142857143, unit: '')],
      ),
      '插值比例 = (75.5% − 61.0%) ÷ (90.0% − 61.0%) ≈ 0.71。',
    );
    expect(
      formatCalculationStep(
        '采样 A1.001 = 0.0001。',
        3,
        results: const [(value: 1, unit: 'kg')],
      ),
      '采样 A1.001 = 0.0001。',
    );
  });

  test('embedded quantities do not rewrite the left side of an equation', () {
    expect(
      formatCalculationStep(
        '第 2 股含水量 = 0.1234 kg × (1 − 50 %) ÷ 50 % = 0.1234 kg。',
        2,
        results: const [],
        stepQuantities: const [(value: 0.1234, unit: 'kg')],
      ),
      '第 2 股含水量 = 0.1234 kg × (1 − 50 %) ÷ 50 % ≈ 0.12 kg。',
    );
  });

  test(
    'Dx interpolation rounds position in both steps and drops trailing .0',
    () {
      final result = calculateParticleSizeDx(
        points: [
          (
            aperture: Measurement(400, MiningUnit.micrometre),
            passing: Measurement(90, MiningUnit.percent),
          ),
          (
            aperture: Measurement(60, MiningUnit.micrometre),
            passing: Measurement(61, MiningUnit.percent),
          ),
        ],
        targetPassing: Measurement(76, MiningUnit.percent),
      );
      final steps = result.steps
          .map(
            (step) => formatCalculationStep(
              step,
              2,
              results: [
                (value: result.value.value, unit: result.value.unit.symbol),
              ],
              stepQuantities: result.stepQuantities,
            ),
          )
          .join('\n');
      expect(steps, contains('插值比例'));
      expect(steps, contains('0.52'));
      expect(steps, isNot(contains('0.5172413793103449')));
      expect(steps, contains('ln(60)'));
      expect(steps, contains('ln(400)'));
      expect(steps, isNot(contains('ln(60.0)')));
      expect(steps, isNot(contains('ln(400.0)')));
    },
  );

  test('formatCalculationSteps matches repeated single-step formatting', () {
    const rawSteps = [
      '粗Ⅰk：净干重 150.0 g，产率 37.5 %，Zn 分配率 19.148936170212767 %。',
      '插值比例 = (75.5% − 61.0%) ÷ (90.0% − 61.0%) = 0.7142857142857143。',
      '第 2 股含水量 = 0.1234 kg × (1 − 50 %) ÷ 50 % = 0.1234 kg。',
      '精矿产率 = 精矿干重 ÷ 合计干重 × 100% = 50.0 %。',
    ];
    const results = [(value: 50.0, unit: '%'), (value: 0.1234, unit: 'kg')];
    const stepQuantities = [
      (value: 150.0, unit: 'g'),
      (value: 37.5, unit: '%'),
      (value: 19.148936170212767, unit: '%'),
      (value: 0.7142857142857143, unit: ''),
      (value: 0.7142857142857143, unit: ''),
      (value: 0.1234, unit: 'kg'),
    ];
    final batch = formatCalculationSteps(
      rawSteps,
      2,
      results: results,
      stepQuantities: stepQuantities,
    );
    final single = [
      for (final step in rawSteps)
        formatCalculationStep(
          step,
          2,
          results: results,
          stepQuantities: stepQuantities,
        ),
    ];
    expect(batch, single);
  });
}
