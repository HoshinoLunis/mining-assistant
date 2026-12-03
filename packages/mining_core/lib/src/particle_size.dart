import 'dart:math' as math;

import 'exact_amount.dart';
import 'formula_result.dart';
import 'units.dart';
import 'validation.dart';

typedef _SievePoint = ({ExactAmount aperture, ExactAmount passing});

/// Calculates fines and oversize from the dry mass of a single sieve test.
FormulaResult calculateSingleSieveFineness({
  required Measurement sampleMass,
  required Measurement oversizeMass,
}) {
  const basis = '取样干重';
  final unit = sampleMass.unit;
  final sample = ExactAmount(sampleMass, unit);
  final oversize = ExactAmount(oversizeMass, unit);
  requireDryMass(sampleMass, 'sampleMass');
  requireDryMass(oversizeMass, 'oversizeMass');
  if (sampleMass.value == 0) {
    throw const FormulaException(FormulaError.zeroDenominator, 'sampleMass');
  }
  if (oversize.compareValues(sample) > 0) {
    throw const FormulaException(
      FormulaError.productExceedsFeed,
      'oversizeMass',
    );
  }
  final undersize = sample.minus(oversize);
  final passing = undersize.dividedBy(sample, decimalShift: 2);
  final retained = oversize.dividedBy(sample, decimalShift: 2);
  final fines = undersize.toDouble();
  return FormulaResult(
    formulaId: 'single_sieve_fineness',
    formulaVersion: '1',
    resultLabel: '筛下细度',
    value: Measurement(passing, MiningUnit.percent, basis: basis),
    additionalValues: {
      '筛上产率': Measurement(retained, MiningUnit.percent, basis: basis),
      '筛下物质量': Measurement(fines, unit, basis: dryMassBasis),
    },
    steps: [
      '${sample.conversion(basis)}，${oversize.conversion('筛上物干重')}。',
      '筛下物质量 = ${sample.quantity} − ${oversize.quantity} = ${undersize.quantity}。',
      '筛下细度 = ${undersize.quantity} ÷ ${sample.quantity} × 100% = $passing %。',
      '筛上产率 = ${oversize.quantity} ÷ ${sample.quantity} × 100% = $retained %。',
    ],
  );
}

/// Returns the sieve aperture at which 80% of the sample mass passes.
/// A measured 80% plateau uses its smallest aperture. In other cases the
/// calculation interpolates on a logarithmic aperture axis within the data.
FormulaResult calculateD80({
  required List<({Measurement aperture, Measurement passing})> points,
}) => _calculateParticleSize(
  points,
  ExactAmount(Measurement(80, MiningUnit.percent), MiningUnit.percent),
  '80',
  legacy: true,
);

/// Returns the aperture for the requested cumulative mass passing percentage.
FormulaResult calculateParticleSizeDx({
  required List<({Measurement aperture, Measurement passing})> points,
  required Measurement targetPassing,
}) {
  if (targetPassing.unit.kind != QuantityKind.massFraction ||
      targetPassing.value == 0 ||
      targetPassing.value ==
          (targetPassing.unit == MiningUnit.percent ? 100 : 1)) {
    throw const FormulaException(
      FormulaError.invalidTargetPassing,
      'targetPassing',
    );
  }
  final target = ExactAmount(targetPassing, MiningUnit.percent);
  return _calculateParticleSize(points, target, target.decimalValue);
}

FormulaResult _calculateParticleSize(
  List<({Measurement aperture, Measurement passing})> points,
  ExactAmount target,
  String percent, {
  bool legacy = false,
}) {
  if (points.isEmpty) {
    throw const FormulaException(FormulaError.emptySieveData, 'points');
  }

  final List<_SievePoint> normalized = points.map((point) {
    final aperture = ExactAmount(point.aperture, MiningUnit.micrometre);
    final passing = ExactAmount(point.passing, MiningUnit.percent);
    if (point.aperture.value == 0) {
      throw const FormulaException(FormulaError.nonPositiveValue, 'aperture');
    }
    return (aperture: aperture, passing: passing);
  }).toList()..sort((a, b) => a.aperture.compareValues(b.aperture));

  for (var index = 1; index < normalized.length; index++) {
    final previous = normalized[index - 1];
    final current = normalized[index];
    if (current.aperture.compareValues(previous.aperture) == 0) {
      throw const FormulaException(FormulaError.duplicateAperture, 'points');
    }
    if (current.passing.compareValues(previous.passing) < 0) {
      throw const FormulaException(FormulaError.nonMonotonicPassing, 'points');
    }
  }

  final index = normalized.indexWhere(
    (point) => point.passing.compareValues(target) >= 0,
  );
  if (index >= 0) {
    final upper = normalized[index];
    if (upper.passing.compareValues(target) == 0) {
      final plateau =
          index + 1 < normalized.length &&
          normalized[index + 1].passing.compareValues(target) == 0;
      return _particleSizeResult(upper.aperture.toDouble(), percent, legacy, [
        '将筛孔统一换算为 μm，按筛孔从小到大排列，并检查累计筛下率。',
        if (plateau)
          '累计筛下率出现 $percent% 平台，取该平台上最小的实测筛孔 ${upper.aperture.quantity}。'
        else
          '实测筛孔 ${upper.aperture.quantity} 的累计筛下率恰为 $percent%。',
        'D$percent = ${upper.aperture.quantity}。',
      ]);
    }
    if (index > 0) {
      return _interpolate(
        normalized[index - 1],
        upper,
        target,
        percent,
        legacy,
      );
    }
  }
  throw FormulaException(
    legacy ? FormulaError.d80OutOfRange : FormulaError.targetPassingOutOfRange,
    'points',
  );
}

FormulaResult _interpolate(
  _SievePoint lower,
  _SievePoint upper,
  ExactAmount target,
  String percent,
  bool legacy,
) {
  final low = lower.aperture.toDouble();
  final high = upper.aperture.toDouble();
  final position = target
      .minus(lower.passing)
      .dividedBy(upper.passing.minus(lower.passing));
  final lowLog = math.log(low);
  final highLog = math.log(high);
  final result = math
      .exp(lowLog + position * (highLog - lowLog))
      .clamp(low, high);

  return _particleSizeResult(
    result,
    percent,
    legacy,
    [
      '将筛孔统一换算为 μm。$percent% 位于 ${lower.aperture.quantity} 的 ${lower.passing.quantity} '
          '和 ${upper.aperture.quantity} 的 ${upper.passing.quantity} 之间。',
      '插值比例 = ($percent% − ${lower.passing.quantity}) ÷ (${upper.passing.quantity} − ${lower.passing.quantity}) = $position。',
      '在筛孔的自然对数轴插值：D$percent = exp(ln(${lower.aperture.decimalValue}) + '
          '$position × (ln(${upper.aperture.decimalValue}) − '
          'ln(${lower.aperture.decimalValue}))) μm = $result μm。',
    ],
    stepQuantities: [(value: position, unit: '')],
  );
}

FormulaResult _particleSizeResult(
  double value,
  String percent,
  bool legacy,
  List<String> steps, {
  List<({double value, String unit})> stepQuantities = const [],
}) => FormulaResult(
  formulaId: 'particle_size_d80',
  formulaVersion: legacy ? '1' : '2',
  resultLabel: legacy ? 'value' : 'D$percent',
  value: Measurement(
    value,
    MiningUnit.micrometre,
    basis: '累计筛下质量百分比 $percent%',
  ),
  steps: [if (!legacy) '目标累计筛下率为 $percent%。', ...steps],
  stepQuantities: stepQuantities,
);
