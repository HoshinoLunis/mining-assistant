import 'dart:convert';
import 'dart:math' as math;

import 'exact_amount.dart';
import 'units.dart';

part 'custom_formula.dart';
part 'expression_nodes.dart';
part 'general_expression_parser.dart';
part 'signed_exact_ratio.dart';

enum ExpressionError {
  invalidStructure,
  invalidSyntax,
  tooDeep,
  tooManyNodes,
  placeholder,
  unknownVariable,
  invalidNumber,
  divisionByZero,
  negativeSquareRoot,
  invalidRoot,
  invalidPower,
  invalidLogarithm,
  undefinedTangent,
  invalidRoundPlaces,
  outOfRange,
}

final class ExpressionException implements Exception {
  const ExpressionException(this.code, [this.detail]);

  final ExpressionError code;
  final String? detail;

  String get message => switch (code) {
    ExpressionError.invalidStructure => '表达式节点、运算符或函数参数无效。',
    ExpressionError.invalidSyntax => detail ?? '算式格式无效。',
    ExpressionError.tooDeep => '表达式嵌套深度不能超过 32 层。',
    ExpressionError.tooManyNodes => '表达式节点总数不能超过 256 个。',
    ExpressionError.placeholder => '请先填完公式中的占位框。',
    ExpressionError.unknownVariable => '未定义变量或未提供数值：$detail',
    ExpressionError.invalidNumber => '请输入有效的十进制数值。',
    ExpressionError.divisionByZero => '除数/分母不能为零',
    ExpressionError.negativeSquareRoot => '平方根被开方数不能为负数',
    ExpressionError.invalidRoot => '根指数不能为零；负数只能开奇整数次根。',
    ExpressionError.invalidPower => '零不能取负次幂；负数底数只支持整数次幂。',
    ExpressionError.invalidLogarithm => '对数的真数必须大于零。',
    ExpressionError.undefinedTangent => '此角度的正切值无定义。',
    ExpressionError.invalidRoundPlaces => '保留小数位数必须是 0 到 12 的整数。',
    ExpressionError.outOfRange => '数值超出可计算范围。',
  };

  @override
  String toString() => message;
}

/// A finite result. Keep this object to reuse the full precision for Ans.
final class ExpressionValue {
  const ExpressionValue._(this.exact, this._doubleValue);

  /// Restores a previously evaluated, approximate result.
  factory ExpressionValue.fromDouble(double value) =>
      ExpressionValue._finite(value);

  final SignedExactRatio? exact;
  final double? _doubleValue;

  double get value => _doubleValue ?? exact!.toDouble();
  String? get exactDecimal => exact?.exactDecimal;

  factory ExpressionValue._fromExact(SignedExactRatio ratio) =>
      ratio._withinBudget
      ? ExpressionValue._(ratio, null)
      : ExpressionValue._finite(ratio.toDouble());

  factory ExpressionValue._finite(num result) {
    if (!result.isFinite) {
      throw const ExpressionException(ExpressionError.outOfRange);
    }
    return ExpressionValue._(null, result.toDouble());
  }

  int get _sign => exact?.numerator.sign ?? value.sign.toInt();

  bool get _isInteger => switch (exact) {
    final ratio? => ratio.denominator == BigInt.one,
    null => value == value.truncateToDouble(),
  };

  bool get _isOdd => exact?.numerator.isOdd ?? value.abs() % 2 == 1;
}

const _maxExactBits = 4096;
const _maxExactPower = 1000;
final _decimalPattern = RegExp(
  r'^([+-]?)(?:(\d+)(?:\.(\d*))?|\.(\d+))(?:[eE]([+-]?\d+))?$',
);

RegExpMatch _decimalMatch(String raw) {
  final input = raw.trim();
  final match = input.length <= _maxExactBits
      ? _decimalPattern.firstMatch(input)
      : null;
  if (match == null) {
    throw const ExpressionException(ExpressionError.invalidNumber);
  }
  return match;
}

ExpressionValue _parseDecimal(String raw) {
  final match = _decimalMatch(raw);
  final fraction = match[3] ?? match[4] ?? '';
  var digits = '${match[2] ?? ''}$fraction'.replaceFirst(RegExp(r'^0+'), '');
  if (digits.isEmpty) return ExpressionValue._fromExact(SignedExactRatio.zero);

  final exponent = int.tryParse(match[5] ?? '0');
  if (exponent != null &&
      exponent >= -_maxExactBits * 2 &&
      exponent <= _maxExactBits * 2) {
    final trimmed = digits.replaceFirst(RegExp(r'0+$'), '');
    final shift = exponent - fraction.length + digits.length - trimmed.length;
    digits = trimmed;
    // This bound also keeps the temporary powers of ten reasonably small.
    if (shift.abs() <= _maxExactBits) {
      final coefficient = BigInt.parse('${match[1]}$digits');
      return ExpressionValue._fromExact(
        shift >= 0
            ? SignedExactRatio(coefficient * _ten.pow(shift), BigInt.one)
            : SignedExactRatio(coefficient, _ten.pow(-shift)),
      );
    }
  }
  final value = double.tryParse(match[0]!);
  if (value == null || value == 0) {
    throw const ExpressionException(ExpressionError.outOfRange);
  }
  return ExpressionValue._finite(value);
}

/// Evaluates an expression with raw decimal variables and an optional previous
/// result. An explicit variable named Ans takes precedence over [ans].
ExpressionValue evaluateExpression(
  ExprNode expression, {
  Map<String, String> variables = const {},
  ExpressionValue? ans,
}) => _evaluateExpression(expression, variables, ans);

ExpressionValue _evaluateExpression(
  ExprNode expression,
  Map<String, String> variables,
  ExpressionValue? ans, {
  Set<String>? declaredVariables,
  void Function(ExprNode, ExpressionValue)? onIntermediate,
}) {
  validateExpression(expression, variableIds: declaredVariables);
  final parsed = <String, ExpressionValue>{};

  ExpressionValue evaluate(ExprNode node) {
    final result = switch (node) {
      NumberLiteralNode(:final raw) => _parseDecimal(raw),
      VariableRefNode(:final varId) => parsed.putIfAbsent(varId, () {
        final raw = variables[varId];
        if (raw != null) return _parseDecimal(raw);
        if (varId == 'Ans' && ans != null) return ans;
        throw ExpressionException(ExpressionError.unknownVariable, varId);
      }),
      ConstantNode(:final constant) => ExpressionValue._finite(
        constant == MathConstant.pi ? math.pi : math.e,
      ),
      UnaryNode(:final op, :final operand) => _unary(op, evaluate(operand)),
      BinaryNode(:final op, :final left, :final right) => _binary(
        op,
        evaluate(left),
        evaluate(right),
      ),
      GroupNode(:final inner) => evaluate(inner),
      FunctionCallNode(:final fn, :final args) => _function(
        fn,
        args.map(evaluate).toList(),
      ),
      PlaceholderNode() => throw const ExpressionException(
        ExpressionError.placeholder,
      ),
    };
    if (onIntermediate != null &&
        !identical(node, expression) &&
        (node is UnaryNode || node is BinaryNode || node is FunctionCallNode)) {
      onIntermediate(node, result);
    }
    return result;
  }

  final result = evaluate(expression);
  // Validate the final range after exact reductions and cancellations.
  return ExpressionValue._(result.exact, result.value);
}

ExpressionValue _unary(UnaryOp op, ExpressionValue operand) {
  if (operand.exact case final exact?) {
    return ExpressionValue._fromExact(switch (op) {
      UnaryOp.negate => -exact,
      UnaryOp.percent => exact / SignedExactRatio.hundred,
    });
  }
  return ExpressionValue._finite(switch (op) {
    UnaryOp.negate => -operand.value,
    UnaryOp.percent => operand.value / 100,
  });
}

ExpressionValue _binary(BinaryOp op, ExpressionValue a, ExpressionValue b) {
  if (op == BinaryOp.pow) return _power(a, b);
  if ((op == BinaryOp.div || op == BinaryOp.fraction) && b._sign == 0) {
    throw const ExpressionException(ExpressionError.divisionByZero);
  }
  if ((a.exact, b.exact) case (final x?, final y?)) {
    return ExpressionValue._fromExact(switch (op) {
      BinaryOp.add => x + y,
      BinaryOp.sub => x - y,
      BinaryOp.mul => x * y,
      BinaryOp.div || BinaryOp.fraction => x / y,
      BinaryOp.pow => throw StateError('Handled above'),
    });
  }
  return ExpressionValue._finite(switch (op) {
    BinaryOp.add => a.value + b.value,
    BinaryOp.sub => a.value - b.value,
    BinaryOp.mul => a.value * b.value,
    BinaryOp.div || BinaryOp.fraction => a.value / b.value,
    BinaryOp.pow => throw StateError('Handled above'),
  });
}

ExpressionValue _power(ExpressionValue base, ExpressionValue exponent) {
  if ((base._sign == 0 && exponent._sign < 0) ||
      (base._sign < 0 && !exponent._isInteger)) {
    throw const ExpressionException(ExpressionError.invalidPower);
  }
  if ((base.exact, exponent.exact) case (final x?, final y?)
      when y.denominator == BigInt.one &&
          y.numerator.abs() <= BigInt.from(_maxExactPower)) {
    final power = x._boundedPower(y.numerator.toInt());
    if (power != null) return ExpressionValue._fromExact(power);
  }
  final magnitude = math.pow(base.value.abs(), exponent.value);
  return ExpressionValue._finite(
    base._sign < 0 && exponent._isOdd ? -magnitude : magnitude,
  );
}

ExpressionValue _function(MathFunction fn, List<ExpressionValue> args) {
  final x = args[0];
  switch (fn) {
    case MathFunction.abs:
      return x._sign < 0 ? _unary(UnaryOp.negate, x) : x;
    case MathFunction.min:
    case MathFunction.max:
      final y = args[1];
      if ((x.exact, y.exact) case (final a?, final b?)) {
        final order = a.compareTo(b);
        return (fn == MathFunction.min ? order <= 0 : order >= 0) ? x : y;
      }
      return ExpressionValue._finite(
        fn == MathFunction.min
            ? math.min(x.value, y.value)
            : math.max(x.value, y.value),
      );
    case MathFunction.round:
      final places = args[1];
      final aboveLimit = switch (places.exact) {
        final ratio? => ratio.numerator > BigInt.from(12) * ratio.denominator,
        null => places.value > 12,
      };
      if (!places._isInteger || places._sign < 0 || aboveLimit) {
        throw const ExpressionException(ExpressionError.invalidRoundPlaces);
      }
      final count = places.value.toInt();
      if (x.exact case final ratio?) {
        return ExpressionValue._fromExact(ratio._rounded(count));
      }
      final value = x.value;
      if (value.abs() >= 1e21) return x;
      final scale = math.pow(10, count);
      return ExpressionValue._finite((value * scale).roundToDouble() / scale);
    case MathFunction.nthRoot:
      final radicand = args[1];
      if (x._sign == 0 ||
          (radicand._sign == 0 && x._sign < 0) ||
          (radicand._sign < 0 && (!x._isInteger || !x._isOdd))) {
        throw const ExpressionException(ExpressionError.invalidRoot);
      }
      final root = math.pow(radicand.value.abs(), 1 / x.value);
      return ExpressionValue._finite(radicand._sign < 0 ? -root : root);
    case MathFunction.sqrt:
      if (x._sign < 0) {
        throw const ExpressionException(ExpressionError.negativeSquareRoot);
      }
      return ExpressionValue._finite(math.sqrt(x.value));
    case MathFunction.ln:
    case MathFunction.log10:
      if (x._sign <= 0) {
        throw const ExpressionException(ExpressionError.invalidLogarithm);
      }
      final natural = math.log(x.value);
      return ExpressionValue._finite(
        fn == MathFunction.ln ? natural : natural / math.ln10,
      );
    case MathFunction.tan:
      final value = x.value;
      if (math.cos(value).abs() < 1e-12) {
        throw const ExpressionException(ExpressionError.undefinedTangent);
      }
      return ExpressionValue._finite(math.tan(value));
    case MathFunction.exp:
      return ExpressionValue._finite(math.exp(x.value));
    case MathFunction.sin:
      return ExpressionValue._finite(math.sin(x.value));
    case MathFunction.cos:
      return ExpressionValue._finite(math.cos(x.value));
    case MathFunction.rad:
      return ExpressionValue._finite(x.value * (math.pi / 180));
  }
}
