import 'exact_amount.dart';
import 'formula_result.dart';
import 'units.dart';
import 'validation.dart';

/// Calculates the mass of the component specified by [concentration].
FormulaResult calculateReagentMassFromVolume({
  required Measurement concentration,
  required Measurement finalVolume,
}) {
  final strength = ExactAmount(concentration, MiningUnit.concentrationGL);
  final volume = ExactAmount(finalVolume, MiningUnit.litre);
  final grams = strength.times(volume);
  return FormulaResult(
    formulaId: 'reagent_mass_from_volume',
    formulaVersion: '1',
    value: Measurement(grams, MiningUnit.gram, basis: '质量浓度定义的药剂成分'),
    steps: [
      '以配成溶液的总体积为基准。${strength.conversion('药剂质量浓度')}，'
          '${volume.conversion('溶液总体积')}。',
      '药剂质量 = ${strength.quantity} × ${volume.quantity} = $grams g。',
    ],
  );
}

/// Calculates the total volume of solution at the specified [concentration].
FormulaResult calculateFinalVolumeFromMass({
  required Measurement concentration,
  required Measurement reagentMass,
}) {
  final strength = ExactAmount(concentration, MiningUnit.concentrationGL);
  final mass = ExactAmount(reagentMass, MiningUnit.gram);
  requirePositiveDenominator(concentration, 'concentration');
  final millilitres = mass.dividedBy(strength, decimalShift: 3);
  return FormulaResult(
    formulaId: 'final_volume_from_mass',
    formulaVersion: '1',
    value: Measurement(millilitres, MiningUnit.millilitre, basis: '配成溶液总体积'),
    steps: [
      '以配成溶液的总体积为基准。${mass.conversion('药剂质量')}，'
          '${strength.conversion('药剂质量浓度')}。',
      '溶液总体积 = (${mass.quantity} ÷ ${strength.quantity}) × 1000 mL/L '
          '= $millilitres mL。',
    ],
  );
}

/// Calculates grams of reagent per 100 mL of final solution, in % (m/V).
FormulaResult calculateMassVolumePercent({
  required Measurement reagentMass,
  required Measurement finalVolume,
}) {
  final mass = ExactAmount(reagentMass, MiningUnit.gram);
  final volume = ExactAmount(finalVolume, MiningUnit.millilitre);
  requirePositiveDenominator(finalVolume, 'finalVolume');
  final percent = mass.dividedBy(volume, decimalShift: 2);
  return FormulaResult(
    formulaId: 'mass_volume_percent',
    formulaVersion: '1',
    value: Measurement(percent, MiningUnit.percentMassVolume, basis: '配成溶液总体积'),
    steps: [
      '以每 100 mL 配成溶液中的药剂克数表示质量体积百分浓度。'
          '${mass.conversion('药剂质量')}，${volume.conversion('溶液总体积')}。',
      '每 100 mL 溶液中的药剂质量 = (${mass.quantity} ÷ ${volume.quantity}) '
          '× 100 mL = $percent g，按定义记为 $percent ${MiningUnit.percentMassVolume.symbol}。',
    ],
  );
}

/// Calculates the mass of the component specified by [massFraction].
FormulaResult calculateReagentMassFromFraction({
  required Measurement massFraction,
  required Measurement solutionMass,
}) {
  final fraction = ExactAmount(massFraction, MiningUnit.fraction);
  final solution = ExactAmount(solutionMass, MiningUnit.gram);
  final grams = fraction.times(solution);
  return FormulaResult(
    formulaId: 'reagent_mass_from_fraction',
    formulaVersion: '1',
    value: Measurement(grams, MiningUnit.gram, basis: '质量分数定义的药剂成分'),
    steps: [
      '以溶液总质量为基准。${fraction.conversion('药剂质量分数')}，'
          '${solution.conversion('溶液总质量')}。',
      '药剂质量 = ${fraction.quantity} × ${solution.quantity} = $grams g。',
    ],
  );
}

/// Calculates reagent consumption using ore mass on the dry basis.
FormulaResult calculateReagentConsumption({
  required Measurement dosage,
  required Measurement dryOreMass,
}) {
  final rate = ExactAmount(dosage, MiningUnit.gramsPerDryTonne);
  final ore = ExactAmount(dryOreMass, MiningUnit.tonne);
  requireDryMass(dryOreMass, 'dryOreMass');
  final grams = rate.times(ore);
  return FormulaResult(
    formulaId: 'reagent_consumption',
    formulaVersion: '1',
    value: Measurement(grams, MiningUnit.gram, basis: '药剂质量（按干矿单耗）'),
    steps: [
      '以干矿质量为基准，药剂计量口径与单耗一致。'
          '${rate.conversion('干矿药剂单耗')}，${ore.conversion('干矿质量')}。',
      '药剂消耗量 = ${rate.quantity} × ${ore.quantity} = $grams g。',
    ],
  );
}

/// Returns the dry-ore dosage represented by the applied solution volume.
FormulaResult calculateDosageFromVolume({
  required Measurement dryOreMass,
  required Measurement concentration,
  required Measurement solutionVolume,
}) {
  final ore = ExactAmount(dryOreMass, MiningUnit.tonne);
  final strength = ExactAmount(concentration, MiningUnit.concentrationGL);
  final volume = ExactAmount(solutionVolume, MiningUnit.litre);
  requireDryMass(dryOreMass, 'dryOreMass');
  requirePositiveDenominator(dryOreMass, 'dryOreMass');
  final mass = strength.productInUnit(volume, MiningUnit.gram);
  final dosage = mass.dividedBy(ore);
  return FormulaResult(
    formulaId: 'dosage_from_volume',
    formulaVersion: '1',
    value: Measurement(dosage, MiningUnit.gramsPerDryTonne, basis: '干矿质量'),
    resultLabel: '干矿药剂单耗',
    steps: [
      '${ore.conversion('干矿质量')}，${strength.conversion('药剂质量浓度')}，'
          '${volume.conversion('加药溶液体积')}。',
      '药剂质量 = ${strength.quantity} × ${volume.quantity} = ${mass.quantity}。',
      '干矿药剂单耗 = ${mass.quantity} ÷ ${ore.quantity} = $dosage g/t。',
    ],
  );
}

/// One reagent addition point with an optional stage label and volume.
typedef ReagentAdditionStage = ({String name, Measurement volume});

/// Returns the total dry-ore dosage across one or more reagent addition stages.
FormulaResult calculateDosageFromVolumes({
  required Measurement dryOreMass,
  required Measurement concentration,
  required List<ReagentAdditionStage> stages,
}) {
  if (stages.isEmpty) {
    throw const FormulaException(FormulaError.emptyProducts, 'stages');
  }
  final ore = ExactAmount(dryOreMass, MiningUnit.tonne);
  final strength = ExactAmount(concentration, MiningUnit.concentrationGL);
  requireDryMass(dryOreMass, 'dryOreMass');
  requirePositiveDenominator(dryOreMass, 'dryOreMass');
  var totalLitres = ExactAmount(
    Measurement(0, MiningUnit.litre),
    MiningUnit.litre,
  );
  var totalMl = ExactAmount(
    Measurement(0, MiningUnit.millilitre),
    MiningUnit.millilitre,
  );
  final stageSteps = <String>[];
  for (final (index, stage) in stages.indexed) {
    final litres = ExactAmount(stage.volume, MiningUnit.litre);
    final ml = ExactAmount(stage.volume, MiningUnit.millilitre);
    final label = stage.name.trim().isEmpty
        ? '第 ${index + 1} 段'
        : stage.name.trim();
    totalLitres = totalLitres.plus(litres);
    totalMl = totalMl.plus(ml);
    stageSteps.add('${ml.conversion('$label 加药体积')}。');
  }
  final totalMlValue = totalMl.toDouble();
  final mass = strength.productInUnit(totalLitres, MiningUnit.gram);
  final massValue = mass.toDouble();
  final dosage = mass.dividedBy(ore);
  return FormulaResult(
    formulaId: 'dosage_from_volume',
    formulaVersion: '2',
    value: Measurement(dosage, MiningUnit.gramsPerDryTonne, basis: '干矿质量'),
    resultLabel: '干矿药剂单耗',
    additionalValues: {
      '合计溶液体积': Measurement(
        totalMlValue,
        MiningUnit.millilitre,
        basis: '各段加药体积合计',
      ),
      '药剂总质量': Measurement(massValue, MiningUnit.gram, basis: '质量浓度定义的药剂成分'),
    },
    steps: [
      '${ore.conversion('干矿质量')}，${strength.conversion('药剂质量浓度')}。',
      ...stageSteps,
      '合计溶液体积 = $totalMlValue mL。',
      '药剂总质量 = ${strength.quantity} × ${totalLitres.quantity} = $massValue g。',
      '干矿药剂单耗 = $massValue g ÷ ${ore.quantity} = $dosage g/t。',
    ],
  );
}

/// Returns the volume of reagent solution needed to achieve the dry-ore dosage.
FormulaResult calculateVolumeFromDosage({
  required Measurement dryOreMass,
  required Measurement concentration,
  required Measurement dosage,
}) {
  final ore = ExactAmount(dryOreMass, MiningUnit.tonne);
  final strength = ExactAmount(concentration, MiningUnit.concentrationGL);
  final rate = ExactAmount(dosage, MiningUnit.gramsPerDryTonne);
  requireDryMass(dryOreMass, 'dryOreMass');
  requirePositiveDenominator(concentration, 'concentration');
  final mass = rate.productInUnit(ore, MiningUnit.gram);
  final millilitres = mass.dividedBy(strength, decimalShift: 3);
  return FormulaResult(
    formulaId: 'volume_from_dosage',
    formulaVersion: '1',
    value: Measurement(millilitres, MiningUnit.millilitre, basis: '加药溶液体积'),
    resultLabel: '加药溶液体积',
    steps: [
      '${ore.conversion('干矿质量')}，${strength.conversion('药剂质量浓度')}，'
          '${rate.conversion('干矿药剂单耗')}。',
      '药剂质量 = ${rate.quantity} × ${ore.quantity} = ${mass.quantity}。',
      '加药溶液体积 = (${mass.quantity} ÷ ${strength.quantity}) × 1000 mL/L '
          '= $millilitres mL。',
    ],
  );
}
