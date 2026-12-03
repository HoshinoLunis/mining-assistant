import 'exact_amount.dart';
import 'formula_result.dart';
import 'units.dart';
import 'validation.dart';

/// Identifies sample mass measured before removal of moisture.
const wetMassBasis = '湿基';

/// Subtracts the empty container's mass from the loaded container's mass.
FormulaResult calculateNetMass({
  required Measurement grossMass,
  required Measurement tareMass,
}) {
  _requireMass(grossMass);
  final unit = grossMass.unit;
  final gross = ExactAmount(grossMass, unit);
  final tare = ExactAmount(tareMass, unit);
  if (tare.compareValues(gross) > 0) {
    throw const FormulaException(FormulaError.tareExceedsGross, 'tareMass');
  }
  final net = gross.minus(tare).toDouble();
  return FormulaResult(
    formulaId: 'net_mass',
    formulaVersion: '1',
    value: Measurement(net, unit, basis: '扣除皮重后的样品质量'),
    resultLabel: '样品净重',
    steps: [
      '${gross.conversion('毛重')}，${tare.conversion('皮重')}。',
      '样品净重 = 毛重 − 皮重 = ${gross.quantity} − ${tare.quantity} = $net ${unit.symbol}。',
    ],
  );
}

/// Calculates dry mass from a wet mass and water mass per unit of wet mass.
FormulaResult calculateDryMassFromMoisture({
  required Measurement wetMass,
  required Measurement moisture,
}) {
  _requireMass(wetMass);
  final unit = wetMass.unit;
  final wet = ExactAmount(wetMass, unit);
  final waterFraction = ExactAmount(moisture, MiningUnit.fraction);
  if (wetMass.basis != wetMassBasis) {
    throw const FormulaException(FormulaError.invalidBasis, 'wetMass');
  }
  final one = ExactAmount(
    Measurement(1, MiningUnit.fraction),
    MiningUnit.fraction,
  );
  final dry = wet.scaledByFraction(one.minus(waterFraction)).toDouble();
  return FormulaResult(
    formulaId: 'dry_mass_from_moisture',
    formulaVersion: '1',
    value: Measurement(dry, unit, basis: dryMassBasis),
    resultLabel: '干样质量',
    steps: [
      '湿基含水率以湿样总质量为分母。'
          '${wet.conversion('湿样质量')}，${waterFraction.conversion('湿基含水率')}。',
      '干样质量 = 湿样质量 × (1 − 湿基含水率) '
          '= ${wet.quantity} × (1 − ${waterFraction.quantity}) = $dry ${unit.symbol}。',
    ],
  );
}

/// Calculates wet-basis moisture content and evaporated water mass from wet
/// and dried sample masses.
FormulaResult calculateMoistureFromWetAndDry({
  required Measurement wetMass,
  required Measurement dryMass,
}) {
  _requireMass(wetMass);
  _requireMass(dryMass);
  if (wetMass.basis != wetMassBasis) {
    throw const FormulaException(FormulaError.invalidBasis, 'wetMass');
  }
  requireDryMass(dryMass, 'dryMass');
  final unit = wetMass.unit;
  final wet = ExactAmount(wetMass, unit);
  final dry = ExactAmount(dryMass, unit);
  if (wet.coefficient == BigInt.zero) {
    throw const FormulaException(FormulaError.zeroDenominator, 'wetMass');
  }
  if (dry.compareValues(wet) > 0) {
    throw const FormulaException(FormulaError.productExceedsFeed, 'dryMass');
  }
  final water = wet.minus(dry);
  final moisture = water.dividedBy(wet, decimalShift: 2);
  final waterMass = Measurement(water.toDouble(), unit, basis: '蒸去水分质量');
  return FormulaResult(
    formulaId: 'moisture_from_wet_dry',
    formulaVersion: '1',
    value: Measurement(moisture, MiningUnit.percent, basis: '湿样总质量'),
    resultLabel: '湿基含水率',
    additionalValues: {'水分质量': waterMass},
    steps: [
      '湿基含水率以湿样总质量为分母。'
          '${wet.conversion('湿样质量')}，${dry.conversion('干样质量')}。',
      '水分质量 = 湿样质量 − 干样质量 = ${wet.quantity} − ${dry.quantity} = ${water.quantity}。',
      '湿基含水率 = 水分质量 ÷ 湿样质量 × 100% '
          '= ${water.quantity} ÷ ${wet.quantity} × 100% = $moisture %。',
    ],
  );
}

void _requireMass(Measurement amount) {
  if (amount.unit.kind != QuantityKind.mass) {
    throw const UnitException(UnitError.incompatibleUnits);
  }
}
