import 'dart:math' as math;

import 'decimal_parts.dart';
import 'units.dart';

final _trailingDecimalZeros = RegExp(r'\.?0+$');
final _bigTen = BigInt.from(10);
final List<BigInt> _powersOfTen = List<BigInt>.generate(
  37,
  (exponent) => _bigTen.pow(exponent),
  growable: false,
);

BigInt _pow10(int exponent) => exponent < _powersOfTen.length
    ? _powersOfTen[exponent]
    : _bigTen.pow(exponent);

final class ExactAmount {
  /// Keep both inputs in decimal form so only the final result is rounded.
  factory ExactAmount(Measurement source, MiningUnit unit) {
    if (source.unit.kind != unit.kind) {
      throw const UnitException(UnitError.incompatibleUnits);
    }
    // The unit scales in these formulas differ by powers of ten.
    final unitShift = source.unit.scaleExponent - unit.scaleExponent;
    final (digits, exponent) = decimalParts(source.value);
    return ExactAmount._(
      source,
      unit,
      BigInt.parse(digits),
      exponent + unitShift,
    );
  }

  ExactAmount._(this.source, this.unit, this.coefficient, this.exponent);

  final Measurement? source;
  final MiningUnit unit;
  final BigInt coefficient;
  final int exponent;

  String get decimalValue {
    if (coefficient == BigInt.zero) return '0';
    final digits = coefficient.toString();
    final point = digits.length + exponent;
    if (point >= digits.length) return digits.padRight(point, '0');
    final value = point > 0
        ? '${digits.substring(0, point)}.${digits.substring(point)}'
        : '0.${''.padRight(-point, '0')}$digits';
    return value.replaceFirst(_trailingDecimalZeros, '');
  }

  String get quantity {
    final digits = coefficient.toString();
    final point = digits.length + exponent;
    // Format the exact converted quantity, including outside the double range.
    final String value;
    if (coefficient == BigInt.zero) {
      value = '0';
    } else if (point >= digits.length && point <= 12) {
      value = digits.padRight(point, '0');
    } else if (point > 0 && point <= 12) {
      value = '${digits.substring(0, point)}.${digits.substring(point)}';
    } else if (point <= 0 && point >= -3) {
      value = '0.${''.padRight(-point, '0')}$digits';
    } else {
      final fractionalDigits = digits.substring(1);
      final significand = fractionalDigits.isEmpty
          ? digits
          : '${digits[0]}.$fractionalDigits';
      value = '${significand}e${point - 1}';
    }
    return '$value ${unit.symbol}';
  }

  String conversion(String label) {
    final source = this.source;
    if (source == null || source.unit == unit) return '$label $quantity';
    return '$label ${source.value} ${source.unit.symbol} → $quantity';
  }

  ExactAmount plus(ExactAmount other) {
    assert(unit == other.unit);
    final sharedExponent = math.min(exponent, other.exponent);
    final sum =
        _coefficientAt(sharedExponent) + other._coefficientAt(sharedExponent);
    return ExactAmount._(null, unit, sum, sharedExponent);
  }

  ExactAmount minus(ExactAmount other) {
    assert(unit == other.unit);
    final sharedExponent = math.min(exponent, other.exponent);
    final difference =
        _coefficientAt(sharedExponent) - other._coefficientAt(sharedExponent);
    assert(!difference.isNegative);
    return ExactAmount._(null, unit, difference, sharedExponent);
  }

  /// Compares the amounts' numeric values at the same unit scale.
  /// Concentration and density use kg/m³ when checking the slurry limit.
  int compareValues(ExactAmount other) {
    final sharedExponent = math.min(exponent, other.exponent);
    return _coefficientAt(sharedExponent)
        .compareTo(other._coefficientAt(sharedExponent));
  }

  BigInt _coefficientAt(int sharedExponent) => exponent == sharedExponent
      ? coefficient
      : coefficient * _pow10(exponent - sharedExponent);

  double times(ExactAmount other) {
    final (digits, scale) = _productParts(other);
    return _checkedDecimal(digits, scale);
  }

  /// Applies a dimensionless fraction while retaining the exact result.
  ExactAmount scaledByFraction(ExactAmount fraction) {
    assert(fraction.unit == MiningUnit.fraction);
    return productInUnit(fraction, unit);
  }

  /// The caller supplies the product unit implied by the operands' units.
  ExactAmount productInUnit(ExactAmount other, MiningUnit productUnit) {
    final (digits, scale) = _productParts(other);
    return ExactAmount._(null, productUnit, digits, scale);
  }

  (BigInt, int) _productParts(ExactAmount other) =>
      (coefficient * other.coefficient, exponent + other.exponent);

  double toDouble() => _checkedDecimal(coefficient, exponent);

  double dividedBy(ExactAmount other, {int decimalShift = 0}) {
    if (coefficient == BigInt.zero) return 0;
    final shift = exponent - other.exponent + decimalShift;
    final dividend = shift > 0 ? coefficient * _pow10(shift) : coefficient;
    final divisor = shift < 0
        ? other.coefficient * _pow10(-shift)
        : other.coefficient;
    return _checkRange(_roundQuotient(dividend, divisor), coefficient);
  }
}

/// An exact rational intermediate for calculations with multiple quotients.
final class ExactRatio implements Comparable<ExactRatio> {
  factory ExactRatio(BigInt numerator, BigInt denominator) {
    if (denominator <= BigInt.zero) {
      throw ArgumentError.value(denominator, 'denominator');
    }
    final divisor = numerator.gcd(denominator);
    return ExactRatio._(numerator ~/ divisor, denominator ~/ divisor);
  }

  factory ExactRatio.amount(ExactAmount amount) =>
      ExactRatio._decimal(amount.coefficient, amount.exponent);

  factory ExactRatio.scalar(double value) {
    if (!value.isFinite) throw const UnitException(UnitError.invalidNumber);
    if (value < 0) throw const UnitException(UnitError.negativeValue);
    final (digits, exponent) = decimalParts(value);
    return ExactRatio._decimal(BigInt.parse(digits), exponent);
  }

  factory ExactRatio._decimal(BigInt coefficient, int exponent) {
    if (exponent == 0) return ExactRatio._(coefficient, BigInt.one);
    return exponent > 0
        ? ExactRatio._(coefficient * _pow10(exponent), BigInt.one)
        : ExactRatio(coefficient, _pow10(-exponent));
  }

  ExactRatio._(this._numerator, this._denominator);

  final BigInt _numerator;
  final BigInt _denominator;
  static final zero = ExactRatio._(BigInt.zero, BigInt.one);
  static final one = ExactRatio._(BigInt.one, BigInt.one);
  static final hundred = ExactRatio._(BigInt.from(100), BigInt.one);

  bool get isZero => _numerator == BigInt.zero;

  ExactRatio operator +(ExactRatio other) => ExactRatio(
    _numerator * other._denominator + other._numerator * _denominator,
    _denominator * other._denominator,
  );

  ExactRatio operator -(ExactRatio other) => ExactRatio(
    _numerator * other._denominator - other._numerator * _denominator,
    _denominator * other._denominator,
  );

  ExactRatio operator *(ExactRatio other) => ExactRatio(
    _numerator * other._numerator,
    _denominator * other._denominator,
  );

  ExactRatio operator /(ExactRatio other) => ExactRatio(
    _numerator * other._denominator,
    _denominator * other._numerator,
  );

  @override
  int compareTo(ExactRatio other) => (_numerator * other._denominator)
      .compareTo(other._numerator * _denominator);

  double toDouble() {
    if (isZero) return 0;
    final magnitude = _roundQuotient(_numerator.abs(), _denominator);
    return _checkRange(
      _numerator.isNegative ? -magnitude : magnitude,
      _numerator,
    );
  }
}

/// Rounds the exact positive quotient to the nearest double, with ties to even.
double _roundQuotient(BigInt dividend, BigInt divisor) {
  var binaryExponent = dividend.bitLength - divisor.bitLength;
  final belowPowerOfTwo = binaryExponent >= 0
      ? dividend < (divisor << binaryExponent)
      : (dividend << -binaryExponent) < divisor;
  if (belowPowerOfTwo) binaryExponent--;
  if (binaryExponent < -1075 || binaryExponent > 1023) {
    throw const UnitException(UnitError.outOfRange);
  }

  // Normal doubles have 53 significand bits. Subnormal spacing is 2^-1074.
  final shift = math.max(binaryExponent - 52, -1074);
  final scaledDividend = dividend << math.max(-shift, 0);
  final scaledDivisor = divisor << math.max(shift, 0);
  var significand = scaledDividend ~/ scaledDivisor;
  final remainder = scaledDividend - significand * scaledDivisor;
  final twiceRemainder = remainder << 1;
  if (twiceRemainder > scaledDivisor ||
      (twiceRemainder == scaledDivisor && significand.isOdd)) {
    significand += BigInt.one;
  }
  return significand.toDouble() * math.pow(2.0, shift);
}

double _checkRange(double value, BigInt coefficient) {
  if (!value.isFinite || (value == 0 && coefficient != BigInt.zero)) {
    throw const UnitException(UnitError.outOfRange);
  }
  return value;
}

double _checkedDecimal(BigInt coefficient, int exponent) =>
    _checkRange(double.parse('${coefficient}e$exponent'), coefficient);
