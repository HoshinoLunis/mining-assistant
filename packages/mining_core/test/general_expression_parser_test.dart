import 'dart:math' as math;

import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

Matcher _error(ExpressionError code) =>
    throwsA(isA<ExpressionException>().having((e) => e.code, 'code', code));

ExpressionValue _evaluate(String input, {ExpressionValue? ans}) =>
    evaluateExpression(parseGeneralExpression(input), ans: ans);

void main() {
  group('精确四则、幂、百分号和隐式乘法', () {
    const examples = {
      '2 + 3 × 4 − 8 ÷ 2': '10',
      '20 / 5 / 2': '2',
      '2^3^2': '512',
      '-2^2': '-4',
      '(-2)^2': '4',
      '2^-2': '0.25',
      '+2*-3': '-6',
      '50%': '0.5',
      '200 × 10%': '20',
      '2^200%': '4',
      '50%(2)': '1',
      '2(3+4)': '14',
      '(1+2)(3+4)': '21',
      '0.1 + 0.2': '0.3',
      '100 / 3 * 3': '100',
      '.5 + 1. + 2e-2': '1.52',
    };
    for (final entry in examples.entries) {
      test('${entry.key} = ${entry.value}', () {
        expect(_evaluate(entry.key).exactDecimal, entry.value);
      });
    }

    test('Ans 保留前一步非终止有理数', () {
      final ans = _evaluate('100 ÷ 3');
      expect(ans.exactDecimal, isNull);
      expect(_evaluate('Ans × 3', ans: ans).exactDecimal, '100');
      expect(_evaluate('2Ans × 3', ans: ans).exactDecimal, '200');
      expect(() => _evaluate('2Ans'), _error(ExpressionError.unknownVariable));
    });
  });

  test('支持常量、隐式函数系数和全部科学函数', () {
    final examples = {
      '2π': 2 * math.pi,
      '2pi': 2 * math.pi,
      '2e': 2 * math.e,
      '2 e + 3': 2 * math.e + 3,
      '3sin(rad(30))': 1.5,
      'sin(rad(90))': 1.0,
      'cos(0)': 1.0,
      'tan(rad(45))': 1.0,
      'rad(180)': math.pi,
      'ln(e)': 1.0,
      'lg(1000)': 3.0,
      'exp(0)': 1.0,
      '√(9)': 3.0,
      'sqrt(16)': 4.0,
      'abs(-2)': 2.0,
    };
    for (final entry in examples.entries) {
      expect(
        _evaluate(entry.key).value,
        closeTo(entry.value, 1e-12),
        reason: entry.key,
      );
    }
    expect(
      (parseGeneralExpression('lg(1000)') as FunctionCallNode).fn,
      MathFunction.log10,
    );
  });

  test('仅在 EOF 自动补全右括号，并维持原 AST', () {
    const unfinished = 'sin(rad(90';
    expect(
      () => parseGeneralExpression(unfinished),
      _error(ExpressionError.invalidSyntax),
    );
    expect(
      parseGeneralExpression(unfinished, autoCloseParens: true).toJson(),
      parseGeneralExpression('sin(rad(90))').toJson(),
    );
    expect(tokenizeGeneralExpression('√(9) + 2 Ans / 1.5e-3'), [
      '√(',
      '9',
      ')',
      '+',
      '2',
      'Ans',
      '/',
      '1.5e-3',
    ]);
  });

  test('拒绝非法字符、未知函数、相邻数字和各种不完整算式', () {
    for (final input in [
      '',
      ' ',
      '.',
      '1..2',
      '1 2',
      '1 +',
      '*2',
      '2^^2',
      '()',
      '(2+',
      'sin',
      'sin 2',
      'sin()',
      'sin(1,2)',
      'foo(2)',
      'log10(2)',
      '3!',
      '1+2)',
      ')1',
      '2//3',
      '%2',
      '2 = 2',
      '1_000',
    ]) {
      expect(
        () => parseGeneralExpression(input, autoCloseParens: true),
        _error(ExpressionError.invalidSyntax),
        reason: input,
      );
    }
  });

  test('保留求值域错误', () {
    const invalid = {
      '1 / 0': ExpressionError.divisionByZero,
      'sqrt(-1)': ExpressionError.negativeSquareRoot,
      'ln(0)': ExpressionError.invalidLogarithm,
      'lg(-10)': ExpressionError.invalidLogarithm,
      'tan(rad(90))': ExpressionError.undefinedTangent,
      '(-2)^.5': ExpressionError.invalidPower,
      '0^-1': ExpressionError.invalidPower,
      'exp(1000)': ExpressionError.outOfRange,
    };
    for (final entry in invalid.entries) {
      expect(
        () => _evaluate(entry.key),
        _error(entry.value),
        reason: entry.key,
      );
    }
  });

  test('限制 32 层、256 节点和数字原文长度', () {
    String balanced(int depth) {
      if (depth == 1) return '1';
      final child = balanced(depth - 1);
      return '($child+$child)';
    }

    final deep = '${'(' * 31}1';
    expect(
      evaluateExpression(parseGeneralExpression(deep, autoCloseParens: true))
          .exactDecimal,
      '1',
    );
    expect(
      () => parseGeneralExpression('($deep', autoCloseParens: true),
      _error(ExpressionError.tooDeep),
    );
    for (final expression in [
      '${'−' * 32}1',
      '${'1^' * 32}1',
      '${'1+' * 32}1',
    ]) {
      expect(
        () => parseGeneralExpression(expression),
        _error(ExpressionError.tooDeep),
      );
    }
    final full = '(${[7, 5, 3, 2, 1].map(balanced).join('+')})';
    expect(_evaluate(full).exactDecimal, '87');
    expect(
      () => parseGeneralExpression('($full)'),
      _error(ExpressionError.tooManyNodes),
    );
    expect(
      () => parseGeneralExpression('1' * 4097),
      _error(ExpressionError.invalidNumber),
    );
  });
}
