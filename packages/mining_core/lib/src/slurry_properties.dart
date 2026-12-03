part of 'slurry.dart';

const _ratioBasis = '液体质量与干固体质量之比';

/// Calculates solids content from the dry mass of a weighed slurry sample.
FormulaResult calculateSlurrySolidsFromTotal({
  required Measurement drySolidsMass,
  required Measurement slurryMass,
}) {
  final solids = _slurryDryMass(
    drySolidsMass,
    'drySolidsMass',
    slurryMass.unit,
  );
  final total = ExactAmount(slurryMass, solids.unit);
  requirePositiveAmount(total, 'slurryMass');
  if (solids.compareValues(total) > 0) {
    throw const FormulaException(
      FormulaError.productExceedsFeed,
      'drySolidsMass',
    );
  }
  final water = total.minus(solids);
  final percent = solids.dividedBy(total, decimalShift: 2);
  final ratio = solids.coefficient == BigInt.zero
      ? null
      : water.dividedBy(solids);
  return FormulaResult(
    formulaId: 'slurry_solids_fraction',
    formulaVersion: '2',
    resultLabel: '固体质量分数',
    value: Measurement(percent, MiningUnit.percent, basis: _slurryMassBasis),
    additionalValues: {'含水量': Measurement(water.toDouble(), total.unit)},
    additionalScalars: {if (ratio != null) '液固比': _liquidSolidScalar(ratio)},
    notes: [if (ratio == null) '矿浆固体质量分数为零，液固比无定义。'],
    steps: [
      '${solids.conversion('干固体质量')}，${total.conversion('矿浆总质量')}。',
      '固体质量分数 = ${solids.quantity} ÷ ${total.quantity} × 100% = $percent %。',
      '含水量 = ${total.quantity} − ${solids.quantity} = ${water.quantity}。',
      if (ratio != null)
        '液固比 = ${water.quantity} ÷ ${solids.quantity} = $ratio。',
    ],
  );
}

/// Calculates a water adjustment using measured and desired solids fractions.
FormulaResult calculateSlurryWaterAdjustmentByFraction({
  required Measurement drySolidsMass,
  required Measurement currentSolidsFraction,
  required Measurement targetSolidsFraction,
}) {
  const unit = MiningUnit.kilogram;
  final solids = _slurryDryMass(drySolidsMass, 'drySolidsMass', unit);
  requirePositive(drySolidsMass, 'drySolidsMass');
  final current = _solidsFraction(
    currentSolidsFraction,
    'currentSolidsFraction',
  );
  final target = _solidsFraction(targetSolidsFraction, 'targetSolidsFraction');
  final dry = ExactRatio.amount(solids);
  final currentWater = _waterFromFraction(dry, ExactRatio.amount(current));
  final targetWater = _waterFromFraction(dry, ExactRatio.amount(target));
  final direction = targetWater.compareTo(currentWater);
  final difference = direction < 0
      ? currentWater - targetWater
      : targetWater - currentWater;
  final currentKg = currentWater.toDouble();
  final targetKg = targetWater.toDouble();
  final differenceKg = difference.toDouble();
  final adjustment = switch (direction) {
    > 0 => '需加水量',
    < 0 => '需减水量',
    _ => '需调整水量',
  };
  return FormulaResult(
    formulaId: 'slurry_water_adjustment',
    formulaVersion: '2',
    resultLabel: '目标总水量',
    value: Measurement(targetKg, unit, basis: '目标固体质量分数'),
    additionalValues: {
      '当前水量': Measurement(currentKg, unit, basis: '当前固体质量分数'),
      adjustment: Measurement(differenceKg, unit, basis: '与当前水量之差'),
    },
    steps: [
      '${solids.conversion('干固体质量')}，${current.conversion('当前固体质量分数')}，'
          '${target.conversion('目标固体质量分数')}。',
      '当前水量 = ${solids.quantity} × (1 − ${current.quantity}) ÷ ${current.quantity} = $currentKg kg。',
      '目标总水量 = ${solids.quantity} × (1 − ${target.quantity}) ÷ ${target.quantity} = $targetKg kg。',
      '$adjustment = |目标总水量 − 当前水量| = $differenceKg kg。',
    ],
  );
}

/// Calculates pulp quantities from one solids fraction or one liquid/solids ratio.
FormulaResult calculateSlurryPulpProperties({
  required Measurement drySolidsMass,
  Measurement? solidsFraction,
  double? liquidSolidRatio,
  Measurement? solidDensity,
  Measurement? liquidDensity,
}) {
  if ((solidsFraction == null) == (liquidSolidRatio == null)) {
    throw ArgumentError(
      'Supply exactly one solids fraction or liquid/solids ratio.',
    );
  }
  final solids = _slurryDryMass(
    drySolidsMass,
    'drySolidsMass',
    MiningUnit.kilogram,
  );
  requirePositive(drySolidsMass, 'drySolidsMass');
  final dry = ExactRatio.amount(solids);
  final fraction = solidsFraction == null
      ? null
      : _solidsFraction(solidsFraction, 'solidsFraction');
  final water = fraction == null
      ? dry * ExactRatio.scalar(liquidSolidRatio!)
      : _waterFromFraction(dry, ExactRatio.amount(fraction));
  final total = dry + water;
  final unit = drySolidsMass.unit;
  final scale = ExactRatio.amount(
    ExactAmount(Measurement(1, MiningUnit.kilogram), unit),
  );
  final totalValue = (total * scale).toDouble();
  final waterValue = (water * scale).toDouble();
  final ratio = fraction == null ? null : (water / dry).toDouble();
  final percent = fraction == null
      ? (dry / total * ExactRatio.hundred).toDouble()
      : null;
  final properties = _slurryPhaseProperties(
    dry,
    water,
    solidDensity,
    liquidDensity,
  );
  return FormulaResult(
    formulaId: 'slurry_pulp_properties',
    formulaVersion: '1',
    resultLabel: '矿浆总质量',
    value: Measurement(totalValue, unit, basis: '干固体与液体合计'),
    additionalValues: {
      '含水量': Measurement(waterValue, unit),
      if (percent != null)
        '固体质量分数': Measurement(
          percent,
          MiningUnit.percent,
          basis: _slurryMassBasis,
        ),
      if (properties != null) ...{
        '矿浆总体积': properties.volume,
        '理论矿浆密度': properties.density,
      },
    },
    additionalScalars: {if (ratio != null) '液固比': _liquidSolidScalar(ratio)},
    notes: [if (properties != null) _phaseNote],
    steps: [
      '${solids.conversion('干固体质量')}。',
      if (fraction != null)
        '含水量 = ${solids.quantity} × (1 − ${fraction.quantity}) ÷ ${fraction.quantity} = $waterValue ${unit.symbol}。'
      else
        '含水量 = ${solids.quantity} × $liquidSolidRatio = $waterValue ${unit.symbol}。',
      '矿浆总质量 = 干固体质量 + 含水量 = $totalValue ${unit.symbol}。',
      if (ratio != null) '液固比 = 含水量 ÷ 干固体质量 = $ratio。',
      if (percent != null) '固体质量分数 = 干固体质量 ÷ 矿浆总质量 × 100% = $percent %。',
      if (properties != null) ...properties.steps,
    ],
  );
}

/// Mixes slurry streams by summing dry mass and exact inferred water masses.
FormulaResult calculateSlurryMixing({
  required List<({Measurement drySolidsMass, Measurement solidsFraction})>
  streams,
  Measurement? solidDensity,
  Measurement? liquidDensity,
}) {
  if (streams.isEmpty) {
    throw const FormulaException(FormulaError.emptyProducts, 'streams');
  }
  const unit = MiningUnit.kilogram;
  var dry = ExactRatio.zero;
  var water = ExactRatio.zero;
  final steps = <String>[];
  final stepQuantities = <({double value, String unit})>[];
  for (final (index, stream) in streams.indexed) {
    final solids = _slurryDryMass(
      stream.drySolidsMass,
      'streams.$index.drySolidsMass',
      unit,
    );
    final concentration = _solidsFraction(
      stream.solidsFraction,
      'streams.$index.solidsFraction',
    );
    final dryMass = ExactRatio.amount(solids);
    final waterMass = _waterFromFraction(
      dryMass,
      ExactRatio.amount(concentration),
    );
    dry = dry + dryMass;
    water = water + waterMass;
    final streamWater = waterMass.toDouble();
    stepQuantities.add((value: streamWater, unit: unit.symbol));
    steps.add(
      '第 ${index + 1} 股含水量 = ${solids.quantity} × '
      '(1 − ${concentration.quantity}) ÷ ${concentration.quantity} = $streamWater ${unit.symbol}。',
    );
  }
  if (dry.isZero) {
    throw const FormulaException(
      FormulaError.zeroDenominator,
      'totalDrySolidsMass',
    );
  }
  final total = dry + water;
  final dryValue = dry.toDouble();
  final waterValue = water.toDouble();
  final totalValue = total.toDouble();
  final percent = (dry / total * ExactRatio.hundred).toDouble();
  final ratio = (water / dry).toDouble();
  final properties = _slurryPhaseProperties(
    dry,
    water,
    solidDensity,
    liquidDensity,
  );
  return FormulaResult(
    formulaId: 'slurry_mixing',
    formulaVersion: '1',
    resultLabel: '混合固体质量分数',
    value: Measurement(percent, MiningUnit.percent, basis: '合流矿浆总质量'),
    additionalValues: {
      '总干固体质量': Measurement(dryValue, unit, basis: dryMassBasis),
      '总水量': Measurement(waterValue, unit),
      '矿浆总质量': Measurement(totalValue, unit, basis: '干固体与液体合计'),
      if (properties != null) ...{
        '合流矿浆总体积': properties.volume,
        '合流矿浆密度': properties.density,
      },
    },
    additionalScalars: {'混合液固比': _liquidSolidScalar(ratio)},
    notes: [if (properties != null) _phaseNote],
    steps: [
      ...steps,
      '各股干固体合计 = $dryValue kg，各股水量合计 = $waterValue kg。',
      '矿浆总质量 = $dryValue kg + $waterValue kg = $totalValue kg。',
      '混合固体质量分数 = $dryValue kg ÷ $totalValue kg × 100% = $percent %。',
      '混合液固比 = $waterValue kg ÷ $dryValue kg = $ratio。',
      if (properties != null) ...properties.steps,
    ],
    stepQuantities: stepQuantities,
  );
}

ExactAmount _slurryDryMass(
  Measurement mass,
  String parameter,
  MiningUnit unit,
) {
  final amount = ExactAmount(mass, MiningUnit.kilogram);
  requireDryMass(mass, parameter);
  return unit == MiningUnit.kilogram ? amount : ExactAmount(mass, unit);
}

ExactAmount _solidsFraction(Measurement fraction, String parameter) {
  final amount = ExactAmount(fraction, MiningUnit.fraction);
  requirePositiveAmount(amount, parameter);
  return amount;
}

ExactRatio _waterFromFraction(ExactRatio dry, ExactRatio fraction) =>
    dry * (ExactRatio.one - fraction) / fraction;

({double value, String unit, String basis}) _liquidSolidScalar(double value) =>
    (value: value, unit: '', basis: _ratioBasis);

const _phaseNote = '矿浆体积与理论密度按固液两相体积加和（无夹气）计算。';

({Measurement volume, Measurement density, List<String> steps})?
_slurryPhaseProperties(
  ExactRatio dryKg,
  ExactRatio waterKg,
  Measurement? solidDensity,
  Measurement? liquidDensity,
) {
  if (solidDensity == null) return null;
  const unit = MiningUnit.densityKgM3;
  final solid = ExactAmount(solidDensity, unit);
  final liquidInput = liquidDensity ?? Measurement(1000, unit);
  final liquid = ExactAmount(liquidInput, unit);
  requirePositive(solidDensity, 'solidDensity');
  requirePositive(liquidInput, 'liquidDensity');
  final volume =
      dryKg / ExactRatio.amount(solid) + waterKg / ExactRatio.amount(liquid);
  final cubicMetres = volume.toDouble();
  final density = ((dryKg + waterKg) / volume).toDouble();
  return (
    volume: Measurement(cubicMetres, MiningUnit.cubicMetre),
    density: Measurement(density, unit, basis: _slurryVolumeBasis),
    steps: [
      '${solid.conversion('矿石真密度')}，${liquid.conversion(liquidDensity == null ? '纯水密度' : '液体密度')}。',
      '矿浆总体积 = 干固体质量 ÷ 矿石真密度 + 水量 ÷ 液体密度 = $cubicMetres m³。',
      '矿浆密度 = 矿浆总质量 ÷ 矿浆总体积 = $density kg/m³。',
    ],
  );
}
