import 'decimal_parts.dart';
import 'formula_result.dart';
import 'units.dart';
import 'validation.dart';

export 'formula_result.dart';
export 'validation.dart' show dryMassBasis;

/// Returns the percentage of dry feed mass present in a single dry product.
/// Both masses must explicitly use [dryMassBasis]. The feed must be positive.
/// Mixed-unit limits compare the decimal representations of the input values.
FormulaResult calculateDryYield({
  required Measurement feed,
  required Measurement product,
}) {
  if (feed.unit.kind != QuantityKind.mass ||
      product.unit.kind != QuantityKind.mass) {
    throw const UnitException(UnitError.incompatibleUnits);
  }
  requireDryMass(feed, 'feed');
  requireDryMass(product, 'product');
  if (feed.value == 0) {
    throw const FormulaException(FormulaError.zeroFeed, 'feed');
  }

  final (feedMass, productMass, unit, productOrder) = _commonMasses(
    feed,
    product,
  );
  if (productOrder > 0) {
    throw const FormulaException(FormulaError.productExceedsFeed, 'product');
  }

  final fraction = productMass / feedMass;
  // At very small fractions, apply the percentage factor before dividing to
  // retain a result that can still be represented as a double percentage.
  const smallestNormal = 2.2250738585072014e-308;
  final double percent;
  if (productOrder == 0) {
    percent = 100;
  } else if (fraction < smallestNormal) {
    percent = (productMass * 100) / feedMass;
  } else {
    percent = fraction * 100;
  }
  if (product.value > 0 && percent == 0) {
    throw const UnitException(UnitError.outOfRange);
  }

  return FormulaResult(
    formulaId: 'dry_mass_yield',
    formulaVersion: '1',
    value: Measurement(percent, MiningUnit.percent, basis: '干给矿质量'),
    steps: [
      '统一质量单位为 ${unit.symbol}：干给矿 ${feed.value} ${feed.unit.symbol} → '
          '$feedMass ${unit.symbol}，干产品 ${product.value} ${product.unit.symbol} → '
          '$productMass ${unit.symbol}。',
      '干基产率 = ($productMass ${unit.symbol} ÷ $feedMass ${unit.symbol}) '
          '× 100% = $percent%。',
    ],
  );
}

(double, double, MiningUnit, int) _commonMasses(
  Measurement feed,
  Measurement product,
) {
  if (feed.unit == product.unit) {
    return (
      feed.value,
      product.value,
      feed.unit,
      product.value.compareTo(feed.value),
    );
  }
  final feedToProduct = Measurement(1, feed.unit).inUnit(product.unit).value;
  final feedUsesLargerUnit = feedToProduct > 1;
  final larger = feedUsesLargerUnit ? feed : product;
  final smaller = feedUsesLargerUnit ? product : feed;
  // The supported mass units differ by powers of ten. Shift the decimal
  // exponent so 1.001 kg converts to exactly 1001 g for the displayed steps.
  final factor = (feedUsesLargerUnit ? feedToProduct : 1 / feedToProduct)
      .round();
  final unitShift = factor.toString().length - 1;
  final (largerDigits, largerExponent) = decimalParts(larger.value);
  final (smallerDigits, smallerExponent) = decimalParts(smaller.value);
  final shiftedExponent = largerExponent + unitShift;
  final largerInSmaller = double.parse('${largerDigits}e$shiftedExponent');
  final useSmallerUnit = largerInSmaller.isFinite;
  final unit = useSmallerUnit ? smaller.unit : larger.unit;
  final largerMass = useSmallerUnit ? largerInSmaller : larger.value;
  final smallerMass = useSmallerUnit
      ? smaller.value
      : double.parse('${smallerDigits}e${smallerExponent - unitShift}');

  // Converting back to doubles can round distinct amounts to the same value.
  // Compare the coefficients at the same decimal exponent for the limit check.
  final sharedExponent = shiftedExponent < smallerExponent
      ? shiftedExponent
      : smallerExponent;
  final ten = BigInt.from(10);
  final largerExact =
      BigInt.parse(largerDigits) * ten.pow(shiftedExponent - sharedExponent);
  final smallerExact =
      BigInt.parse(smallerDigits) * ten.pow(smallerExponent - sharedExponent);
  final order = largerExact.compareTo(smallerExact);
  return feedUsesLargerUnit
      ? (largerMass, smallerMass, unit, -order)
      : (smallerMass, largerMass, unit, order);
}
