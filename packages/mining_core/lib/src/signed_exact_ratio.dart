part of 'expression.dart';

final _ten = BigInt.from(10);

/// A reduced rational number with a signed numerator and positive denominator.
final class SignedExactRatio implements Comparable<SignedExactRatio> {
  factory SignedExactRatio(BigInt numerator, BigInt denominator) {
    if (denominator == BigInt.zero) {
      throw const ExpressionException(ExpressionError.divisionByZero);
    }
    final divisor = numerator.gcd(denominator) * BigInt.from(denominator.sign);
    return SignedExactRatio._(numerator ~/ divisor, denominator ~/ divisor);
  }

  const SignedExactRatio._(this.numerator, this.denominator);

  static final zero = SignedExactRatio._(BigInt.zero, BigInt.one);
  static final hundred = SignedExactRatio._(BigInt.from(100), BigInt.one);

  final BigInt numerator;
  final BigInt denominator;

  bool get _withinBudget =>
      numerator.abs().bitLength <= _maxExactBits &&
      denominator.bitLength <= _maxExactBits;

  SignedExactRatio operator -() => SignedExactRatio._(-numerator, denominator);
  SignedExactRatio operator +(SignedExactRatio other) => SignedExactRatio(
    numerator * other.denominator + other.numerator * denominator,
    denominator * other.denominator,
  );
  SignedExactRatio operator -(SignedExactRatio other) => this + (-other);
  SignedExactRatio operator *(SignedExactRatio other) => SignedExactRatio(
    numerator * other.numerator,
    denominator * other.denominator,
  );
  SignedExactRatio operator /(SignedExactRatio other) => SignedExactRatio(
    numerator * other.denominator,
    denominator * other.numerator,
  );

  @override
  int compareTo(SignedExactRatio other) =>
      (numerator * other.denominator).compareTo(other.numerator * denominator);

  @override
  bool operator ==(Object other) =>
      other is SignedExactRatio &&
      numerator == other.numerator &&
      denominator == other.denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);

  double toDouble() {
    try {
      final magnitude = ExactRatio(numerator.abs(), denominator).toDouble();
      return numerator.isNegative ? -magnitude : magnitude;
    } on UnitException {
      throw const ExpressionException(ExpressionError.outOfRange);
    }
  }

  /// Returns the complete decimal expansion when it terminates.
  String? get exactDecimal {
    var rest = denominator;
    var twos = 0;
    var fives = 0;
    final five = BigInt.from(5);
    while (rest.isEven) {
      rest >>= 1;
      twos++;
    }
    while (rest % five == BigInt.zero) {
      rest ~/= five;
      fives++;
    }
    if (rest != BigInt.one) return null;
    final places = math.max(twos, fives);
    if (places == 0) return numerator.toString();
    final scaled =
        (numerator.abs() << (places - twos)) * five.pow(places - fives);
    final digits = scaled.toString().padLeft(places + 1, '0');
    final split = digits.length - places;
    final sign = numerator.isNegative ? '-' : '';
    return '$sign${digits.substring(0, split)}.${digits.substring(split)}';
  }

  SignedExactRatio? _boundedPower(int exponent) {
    final count = exponent.abs();
    final left = exponent < 0 ? denominator : numerator;
    final right = exponent < 0 ? numerator : denominator;
    final bits = math.max(left.abs().bitLength, right.abs().bitLength);
    // The lower bound avoids allocating a large power that cannot fit.
    if ((bits - 1) * count >= _maxExactBits) return null;
    final power = SignedExactRatio(left.pow(count), right.pow(count));
    return power._withinBudget ? power : null;
  }

  SignedExactRatio _rounded(int places) {
    final scale = _ten.pow(places);
    final scaled = numerator.abs() * scale;
    var rounded = scaled ~/ denominator;
    if (((scaled - rounded * denominator) << 1) >= denominator) {
      rounded += BigInt.one;
    }
    return SignedExactRatio(numerator.isNegative ? -rounded : rounded, scale);
  }
}
