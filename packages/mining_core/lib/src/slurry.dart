import 'exact_amount.dart';
import 'formula_result.dart';
import 'units.dart';
import 'validation.dart';

part 'slurry_properties.dart';

const _slurryMassBasis = '矿浆总质量';
const _slurryVolumeBasis = '矿浆总体积';

/// Returns dry-solids mass as a percentage of the combined solids and liquid
/// mass. The solids must explicitly use [dryMassBasis].
FormulaResult calculateSlurrySolidsFraction({
  required Measurement drySolidsMass,
  required Measurement liquidMass,
}) {
  final solids = ExactAmount(drySolidsMass, MiningUnit.kilogram);
  final liquid = ExactAmount(liquidMass, MiningUnit.kilogram);
  requireDryMass(drySolidsMass, 'drySolidsMass');
  if (drySolidsMass.value == 0 && liquidMass.value == 0) {
    throw const FormulaException(FormulaError.zeroDenominator, 'slurryMass');
  }
  final total = solids.plus(liquid);
  final percent = solids.dividedBy(total, decimalShift: 2);
  return FormulaResult(
    formulaId: 'slurry_solids_fraction',
    formulaVersion: '1',
    value: Measurement(percent, MiningUnit.percent, basis: _slurryMassBasis),
    steps: [
      '${solids.conversion('干固体质量')}，${liquid.conversion('液体质量')}。',
      '矿浆总质量 = ${solids.quantity} + ${liquid.quantity} = ${total.quantity}。',
      '固体质量分数 = (${solids.quantity} ÷ ${total.quantity}) × 100% = $percent%。',
    ],
  );
}

/// Calculates target water mass and how much water must be added or removed.
/// The target solids fraction is dry solids divided by total slurry mass.
FormulaResult calculateSlurryWaterAdjustment({
  required Measurement drySolidsMass,
  required Measurement currentWaterMass,
  required Measurement targetSolidsFraction,
}) {
  const unit = MiningUnit.kilogram;
  final solids = ExactAmount(drySolidsMass, unit);
  final currentWater = ExactAmount(currentWaterMass, unit);
  final target = ExactAmount(targetSolidsFraction, MiningUnit.fraction);
  requireDryMass(drySolidsMass, 'drySolidsMass');
  requirePositive(drySolidsMass, 'drySolidsMass');
  if (targetSolidsFraction.value == 0) {
    throw const FormulaException(
      FormulaError.zeroDenominator,
      'targetSolidsFraction',
    );
  }

  final one = ExactAmount(
    Measurement(1, MiningUnit.fraction),
    MiningUnit.fraction,
  );
  final targetNumerator = solids.scaledByFraction(one.minus(target));
  final currentNumerator = currentWater.scaledByFraction(target);
  final direction = targetNumerator.compareValues(currentNumerator);
  final targetWater = targetNumerator.dividedBy(target);
  final adjustment =
      (direction >= 0
              ? targetNumerator.minus(currentNumerator)
              : currentNumerator.minus(targetNumerator))
          .dividedBy(target);
  final adjustmentLabel = switch (direction) {
    > 0 => '需加水量',
    < 0 => '需减水量',
    _ => '需调整水量',
  };
  return FormulaResult(
    formulaId: 'slurry_water_adjustment',
    formulaVersion: '1',
    value: Measurement(targetWater, unit, basis: '目标固体质量分数'),
    resultLabel: '目标总水量',
    additionalValues: {
      adjustmentLabel: Measurement(adjustment, unit, basis: '与当前水量之差'),
    },
    steps: [
      '目标固体质量分数以含水的矿浆总质量为分母。'
          '${solids.conversion('干固体质量')}，${currentWater.conversion('当前水量')}，'
          '${target.conversion('目标固体质量分数')}。',
      '目标总水量 = 干固体质量 × (1 − 目标固体质量分数) ÷ 目标固体质量分数 '
          '= ${solids.quantity} × (1 − ${target.quantity}) ÷ ${target.quantity} '
          '= $targetWater kg。',
      '$adjustmentLabel = |目标总水量 − 当前水量| '
          '= |${targetNumerator.quantity} − ${currentNumerator.quantity}| ÷ ${target.quantity} '
          '= $adjustment kg。',
    ],
  );
}

/// Returns total slurry mass per unit of measured total slurry volume.
FormulaResult calculateSlurryDensity({
  required Measurement slurryMass,
  required Measurement slurryVolume,
}) {
  final mass = ExactAmount(slurryMass, MiningUnit.kilogram);
  final volume = ExactAmount(slurryVolume, MiningUnit.cubicMetre);
  if (slurryVolume.value == 0) {
    throw const FormulaException(FormulaError.zeroDenominator, 'slurryVolume');
  }
  requirePositive(slurryMass, 'slurryMass');
  const unit = MiningUnit.densityKgM3;
  final density = mass.dividedBy(volume);
  return FormulaResult(
    formulaId: 'slurry_density',
    formulaVersion: '1',
    value: Measurement(density, unit, basis: _slurryVolumeBasis),
    steps: [
      '以实测矿浆总体积为分母。'
          '${mass.conversion(_slurryMassBasis)}，${volume.conversion('实测矿浆总体积')}。',
      '矿浆密度 = ${mass.quantity} ÷ ${volume.quantity} = $density ${unit.symbol}。',
    ],
  );
}

/// Returns dry-solids mass per unit of total slurry volume from the slurry
/// density and the fraction of total slurry mass contributed by dry solids.
FormulaResult calculateSolidsMassConcentration({
  required Measurement solidsFraction,
  required Measurement slurryDensity,
}) {
  final fraction = ExactAmount(solidsFraction, MiningUnit.fraction);
  final density = ExactAmount(slurryDensity, MiningUnit.densityKgM3);
  requirePositive(slurryDensity, 'slurryDensity');
  const unit = MiningUnit.concentrationKgM3;
  final concentration = fraction.times(density);
  return FormulaResult(
    formulaId: 'solids_mass_concentration',
    formulaVersion: '1',
    value: Measurement(concentration, unit, basis: _slurryVolumeBasis),
    steps: [
      '固体质量分数以矿浆总质量为分母，固体质量浓度以矿浆总体积为分母。'
          '${fraction.conversion('固体质量分数')}，${density.conversion('矿浆密度')}。',
      '固体质量浓度 = ${fraction.quantity} × ${density.quantity} '
          '= $concentration ${unit.symbol}。',
    ],
  );
}

/// Returns dry-solids mass as a percentage of total slurry mass. Both the
/// concentration and density are measured per unit of total slurry volume.
FormulaResult calculateSolidsFractionFromConcentration({
  required Measurement solidsConcentration,
  required Measurement slurryDensity,
}) {
  final concentration = ExactAmount(
    solidsConcentration,
    MiningUnit.concentrationKgM3,
  );
  final density = ExactAmount(slurryDensity, MiningUnit.densityKgM3);
  requirePositive(slurryDensity, 'slurryDensity');
  if (concentration.compareValues(density) > 0) {
    throw const FormulaException(
      FormulaError.solidsExceedSlurry,
      'solidsConcentration',
    );
  }
  final percent = concentration.dividedBy(density, decimalShift: 2);
  return FormulaResult(
    formulaId: 'solids_fraction_from_concentration',
    formulaVersion: '1',
    value: Measurement(percent, MiningUnit.percent, basis: _slurryMassBasis),
    steps: [
      '固体质量浓度和矿浆密度均以矿浆总体积为分母，相除后按矿浆总质量计。'
          '${concentration.conversion('固体质量浓度')}，${density.conversion('矿浆密度')}。',
      '固体质量分数 = (${concentration.quantity} ÷ ${density.quantity}) '
          '× 100% = $percent%。',
    ],
  );
}

/// Uses the net slurry mass and the flask volume without rounding the density
/// before calculating the solids content.
FormulaResult calculateSlurryDensityFlask({
  required Measurement solidDensity,
  required Measurement flaskVolume,
  required Measurement emptyFlaskMass,
  required Measurement filledFlaskMass,
  Measurement? liquidDensity,
}) {
  final volume = ExactAmount(flaskVolume, MiningUnit.cubicMetre);
  final empty = ExactAmount(emptyFlaskMass, MiningUnit.kilogram);
  final filled = ExactAmount(filledFlaskMass, MiningUnit.kilogram);
  if (flaskVolume.value == 0) {
    throw const FormulaException(FormulaError.zeroDenominator, 'flaskVolume');
  }
  final ordering = empty.compareValues(filled);
  if (ordering > 0) {
    throw const FormulaException(
      FormulaError.tareExceedsGross,
      'emptyFlaskMass',
    );
  }
  if (ordering == 0) {
    throw const FormulaException(
      FormulaError.nonPositiveValue,
      'filledFlaskMass',
    );
  }
  final net = filled.minus(empty);
  return _flaskResult(
    solidDensity,
    liquidDensity,
    net,
    volume: volume,
    slurrySteps: [
      '${volume.conversion('浓度壶容积')}，${empty.conversion('空壶质量')}，'
          '${filled.conversion('满壶矿浆总质量')}。',
      '矿浆净重 = ${filled.quantity} − ${empty.quantity} = ${net.quantity}。',
    ],
  );
}

/// Uses measured slurry density and the same two-phase volume model.
FormulaResult calculateFlaskSolidsFromDensity({
  required Measurement solidDensity,
  required Measurement slurryDensity,
  Measurement? liquidDensity,
}) {
  final slurry = ExactAmount(slurryDensity, MiningUnit.densityKgM3);
  requirePositive(slurryDensity, 'slurryDensity');
  return _flaskResult(
    solidDensity,
    liquidDensity,
    slurry,
    slurrySteps: ['${slurry.conversion('实测矿浆密度')}。'],
  );
}

FormulaResult _flaskResult(
  Measurement solidDensity,
  Measurement? liquidDensity,
  ExactAmount slurry, {
  required List<String> slurrySteps,
  ExactAmount? volume,
}) {
  const densityUnit = MiningUnit.densityKgM3;
  const concentrationUnit = MiningUnit.concentrationKgM3;
  final liquidInput = liquidDensity ?? Measurement(1000, densityUnit);
  final solid = ExactAmount(solidDensity, densityUnit);
  final liquid = ExactAmount(liquidInput, densityUnit);
  requirePositive(solidDensity, 'solidDensity');
  requirePositive(liquidInput, 'liquidDensity');
  if (solid.compareValues(liquid) <= 0) {
    throw const FormulaException(
      FormulaError.solidNotDenserThanLiquid,
      'solidDensity',
    );
  }

  // In weighing mode compare masses at the flask volume. In density mode
  // compare densities directly. Neither comparison rounds a quotient.
  final solidLimit = volume == null
      ? solid
      : solid.productInUnit(volume, MiningUnit.kilogram);
  final liquidLimit = volume == null
      ? liquid
      : liquid.productInUnit(volume, MiningUnit.kilogram);
  if (slurry.compareValues(liquidLimit) < 0 ||
      slurry.compareValues(solidLimit) > 0) {
    throw const FormulaException(
      FormulaError.slurryDensityOutOfRange,
      'slurryDensity',
    );
  }
  final excess = slurry.minus(liquidLimit);
  final gap = solid.minus(liquid);
  // Product units here are only tags for exact numerator/denominator terms.
  final numerator = solid.productInUnit(excess, densityUnit);
  final fractionDenominator = slurry.productInUnit(gap, densityUnit);
  final concentrationDenominator = volume == null
      ? gap
      : volume.productInUnit(gap, MiningUnit.kilogram);
  final percent = numerator.dividedBy(fractionDenominator, decimalShift: 2);
  final concentration = numerator.dividedBy(concentrationDenominator);
  final density = volume == null ? null : slurry.dividedBy(volume);
  final ratio = excess.coefficient == BigInt.zero
      ? null
      : liquid
            .productInUnit(solidLimit.minus(slurry), densityUnit)
            .dividedBy(numerator);
  return FormulaResult(
    formulaId: 'slurry_density_flask',
    formulaVersion: '1',
    resultLabel: '固体质量分数',
    value: Measurement(percent, MiningUnit.percent, basis: _slurryMassBasis),
    additionalValues: {
      if (density != null)
        '矿浆密度': Measurement(density, densityUnit, basis: _slurryVolumeBasis),
      '固体质量浓度': Measurement(
        concentration,
        concentrationUnit,
        basis: _slurryVolumeBasis,
      ),
    },
    additionalScalars: {
      if (ratio != null) '液固比': (value: ratio, unit: '', basis: '液体质量与干固体质量之比'),
    },
    notes: ['按固液两相体积加和（无夹气）计算。', if (ratio == null) '矿浆固体质量分数为零，液固比无定义。'],
    steps: [
      '${solid.conversion('矿石真密度')}，'
          '${liquid.conversion(liquidDensity == null ? '纯水密度' : '液体密度')}。',
      ...slurrySteps,
      if (density != null)
        '矿浆密度 = ${slurry.quantity} ÷ ${volume!.quantity} = $density kg/m³。',
      '固体质量分数 = [${solid.quantity} × ${excess.quantity}] ÷ '
          '[${slurry.quantity} × ${gap.quantity}] × 100% = $percent %。',
      '固体质量浓度 = [${solid.quantity} × ${excess.quantity}] ÷ '
          '${volume == null ? gap.quantity : '[${volume.quantity} × ${gap.quantity}]'}'
          ' = $concentration kg/m³。',
      if (ratio != null)
        '液固比 = [${liquid.quantity} × ${solidLimit.minus(slurry).quantity}] ÷ '
            '[${solid.quantity} × ${excess.quantity}] = $ratio。',
    ],
  );
}
