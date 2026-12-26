import 'exact_amount.dart';
import 'formula_result.dart';
import 'units.dart';

/// The required basis for dry mass inputs and outputs.
const dryMassBasis = '干基';

/// Returns the trimmed, nonempty component label carried by [amount].
///
/// Throws [FormulaException] with [FormulaError.invalidBasis] and the supplied
/// [parameter] when the label is blank.
String componentLabel(Measurement amount, String parameter) {
  final label = amount.basis.trim();
  if (label.isEmpty) {
    throw FormulaException(FormulaError.invalidBasis, parameter);
  }
  return label;
}

/// Returns the trimmed component label carried by [amount] (may be empty).
String optionalComponentLabel(Measurement amount) => amount.basis.trim();

/// Requires [amount] to carry the same trimmed component label as [expected].
/// Both may be empty for anonymous single-component calculations.
void requireMatchingComponentLabel(
  Measurement amount,
  String expected,
  String parameter,
) {
  if (amount.basis.trim() != expected) {
    throw FormulaException(FormulaError.invalidBasis, parameter);
  }
}

/// Requires [amount] to carry the same component label as [label].
void requireComponentLabel(Measurement amount, String label, String parameter) {
  if (componentLabel(amount, parameter) != label) {
    throw FormulaException(FormulaError.invalidBasis, parameter);
  }
}

/// Requires [amount] to use [dryMassBasis].
void requireDryMass(Measurement amount, String parameter) {
  if (amount.basis != dryMassBasis) {
    throw FormulaException(FormulaError.invalidBasis, parameter);
  }
}

/// Requires a nonzero value, reported as [FormulaError.nonPositiveValue].
void requirePositive(Measurement amount, String parameter) {
  if (amount.value == 0) {
    throw FormulaException(FormulaError.nonPositiveValue, parameter);
  }
}

/// Requires a nonzero denominator, reported as [FormulaError.zeroDenominator].
void requirePositiveDenominator(Measurement amount, String parameter) {
  if (amount.value == 0) {
    throw FormulaException(FormulaError.zeroDenominator, parameter);
  }
}

/// Requires a nonzero exact denominator without a double round trip.
void requirePositiveAmount(ExactAmount amount, String parameter) {
  if (amount.coefficient == BigInt.zero) {
    throw FormulaException(FormulaError.zeroDenominator, parameter);
  }
}
