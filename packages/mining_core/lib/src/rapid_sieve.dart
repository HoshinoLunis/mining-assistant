import 'exact_amount.dart';
import 'formula_result.dart';
import 'units.dart';
import 'validation.dart';

/// Estimates dry mass fractions from three weighings in the same flask.
FormulaResult calculateRapidSieveFineness({
  required Measurement waterFilledMass,
  required Measurement beforeScreeningMass,
  required Measurement retainedFilledMass,
}) {
  final water = ExactAmount(waterFilledMass, MiningUnit.gram);
  requirePositive(waterFilledMass, 'waterFilledMass');
  return _calculate(
    water,
    beforeScreeningMass,
    retainedFilledMass,
    water.conversion('实测满水壶重'),
  );
}

/// Derives the water-filled reference using 1 g/mL for clean water.
FormulaResult calculateRapidSieveFinenessFromVolume({
  required Measurement flaskVolume,
  required Measurement emptyFlaskMass,
  required Measurement beforeScreeningMass,
  required Measurement retainedFilledMass,
}) {
  final volume = ExactAmount(flaskVolume, MiningUnit.millilitre);
  final empty = ExactAmount(emptyFlaskMass, MiningUnit.gram);
  requirePositive(flaskVolume, 'flaskVolume');
  final density = ExactAmount(
    Measurement(1, MiningUnit.densityGcm3),
    MiningUnit.densityGcm3,
  );
  final water = empty.plus(volume.productInUnit(density, MiningUnit.gram));
  return _calculate(
    water,
    beforeScreeningMass,
    retainedFilledMass,
    '满水壶重 = ${empty.quantity} + ${volume.quantity} × 1 g/mL = ${water.quantity}',
  );
}

FormulaResult _calculate(
  ExactAmount water,
  Measurement beforeScreeningMass,
  Measurement retainedFilledMass,
  String referenceStep,
) {
  const basis = '筛前试样干固体质量（估算）';
  final before = ExactAmount(beforeScreeningMass, MiningUnit.gram);
  final retained = ExactAmount(retainedFilledMass, MiningUnit.gram);
  if (before.compareValues(water) <= 0) {
    throw const FormulaException(
      FormulaError.belowWaterReference,
      'beforeScreeningMass',
    );
  }
  if (retained.compareValues(water) < 0) {
    throw const FormulaException(
      FormulaError.belowWaterReference,
      'retainedFilledMass',
    );
  }
  if (retained.compareValues(before) > 0) {
    throw const FormulaException(
      FormulaError.productExceedsFeed,
      'retainedFilledMass',
    );
  }
  final difference = before.minus(water);
  final passing = before.minus(retained).dividedBy(difference, decimalShift: 2);
  final oversize = retained.minus(water).dividedBy(difference, decimalShift: 2);
  return FormulaResult(
    formulaId: 'rapid_sieve_fineness',
    formulaVersion: '1',
    resultLabel: '筛下细度',
    value: Measurement(passing, MiningUnit.percent, basis: basis),
    additionalValues: {
      '筛上产率': Measurement(oversize, MiningUnit.percent, basis: basis),
    },
    steps: [
      '$referenceStep。',
      '${before.conversion('筛前矿浆＋壶总重')}，'
          '${retained.conversion('筛上补水＋壶总重')}。',
      '筛下细度 = (${before.quantity} − ${retained.quantity}) ÷ '
          '(${before.quantity} − ${water.quantity}) × 100% = $passing %。',
      '筛上产率 = (${retained.quantity} − ${water.quantity}) ÷ '
          '(${before.quantity} − ${water.quantity}) × 100% = $oversize %。',
    ],
    notes: const ['适用于同壶、同水、同体积，且筛上物与原样固体真密度近似相同的估算。'],
  );
}
