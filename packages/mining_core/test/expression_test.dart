import 'dart:math' as math;

import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

ExprNode n(String raw) => NumberLiteralNode(raw);
ExprNode b(BinaryOp op, ExprNode left, ExprNode right) =>
    BinaryNode(op, left, right);
ExprNode f(MathFunction fn, List<ExprNode> args) => FunctionCallNode(fn, args);

Matcher error(ExpressionError code) => isA<ExpressionException>()
    .having((error) => error.code, 'code', code)
    .having(
      (error) => error.message,
      '中文提示',
      matches(RegExp(r'[\u4e00-\u9fff]')),
    );

void main() {
  group('精确十进制与有理数', () {
    test('0.1 + 0.2 与 100 / 3 * 3 保持精确，Ans 保留未终止有理数', () {
      final sum = evaluateExpression(b(BinaryOp.add, n('0.1'), n('0.2')));
      expect(sum.exactDecimal, '0.3');
      expect(sum.value, 0.3);
      final quotient = evaluateExpression(
        b(BinaryOp.fraction, n('100'), n('3')),
      );
      expect(quotient.exactDecimal, isNull);
      expect(quotient.exact!.numerator, BigInt.from(100));
      expect(quotient.exact!.denominator, BigInt.from(3));
      final product = evaluateExpression(
        b(BinaryOp.mul, const VariableRefNode('Ans'), n('3')),
        ans: quotient,
      );
      expect(product.exactDecimal, '100');
      expect(product.value, 100.0);
    });

    test('变量从原始文本解析，保留超出 double 精度的差值', () {
      final difference = evaluateExpression(
        b(BinaryOp.sub, const VariableRefNode('x'), n('9007199254740992')),
        variables: {'x': ' 9007199254740993.000 '},
      );
      expect(difference.exactDecimal, '1');
      expect(evaluateExpression(n('-.1250e+1')).exactDecimal, '-1.25');
      expect(evaluateExpression(n('-0e99999999')).exactDecimal, '0');
    });

    test('有符号约分、括号、负号和百分号', () {
      final ratio = SignedExactRatio(BigInt.from(6), BigInt.from(-8));
      expect(ratio.numerator, BigInt.from(-3));
      expect(ratio.denominator, BigInt.from(4));
      expect(ratio.exactDecimal, '-0.75');
      expect(ratio.toDouble(), -0.75);
      final value = evaluateExpression(
        const GroupNode(
          UnaryNode(
            UnaryOp.negate,
            UnaryNode(UnaryOp.percent, NumberLiteralNode('25')),
          ),
        ),
      );
      expect(value.exactDecimal, '-0.25');
    });

    test('四则、正负整数次幂及小数次幂', () {
      expect(
        evaluateExpression(b(BinaryOp.div, n('-3'), n('6'))).exactDecimal,
        '-0.5',
      );
      expect(
        evaluateExpression(b(BinaryOp.pow, n('-2'), n('3'))).exactDecimal,
        '-8',
      );
      expect(
        evaluateExpression(b(BinaryOp.pow, n('-2'), n('-3'))).exactDecimal,
        '-0.125',
      );
      expect(
        evaluateExpression(b(BinaryOp.pow, n('0'), n('0'))).exactDecimal,
        '1',
      );
      final root = evaluateExpression(b(BinaryOp.pow, n('16'), n('.5')));
      expect(root.value, 4);
      expect(root.exact, isNull);
      expect(
        evaluateExpression(b(BinaryOp.pow, n('-1'), n('1001'))).exact,
        isNull,
      );
    });

    test('超过位长范围时转浮点且精确式可在测量范围前约分', () {
      final quotient = b(BinaryOp.fraction, n('10001'), n('10000'));
      final power = b(BinaryOp.pow, quotient, n('1000'));
      final value = evaluateExpression(power);
      expect(value.exact, isNull);
      expect(value.value, closeTo(math.pow(1.0001, 1000), 1e-12));
      expect(
        evaluateExpression(b(BinaryOp.div, n('1e500'), n('1e500')))
            .exactDecimal,
        '1',
      );
      expect(
        evaluateExpression(b(BinaryOp.mul, n('1e-324'), n('10'))).exactDecimal,
        '0.${'0' * 322}1',
      );
      expect(
        evaluateExpression(b(BinaryOp.add, n('1e-323'), n('1e-323'))).value,
        2e-323,
      );
    });

    test('abs、min、max 和 round 保持精确，负数半值远离零', () {
      expect(
        evaluateExpression(f(MathFunction.abs, [n('-0.01')])).exactDecimal,
        '0.01',
      );
      final operands = [n('9007199254740993'), n('9007199254740992')];
      expect(
        evaluateExpression(f(MathFunction.min, operands)).exactDecimal,
        '9007199254740992',
      );
      expect(
        evaluateExpression(f(MathFunction.max, operands)).exactDecimal,
        '9007199254740993',
      );
      expect(
        evaluateExpression(f(MathFunction.round, [n('1.005'), n('2')]))
            .exactDecimal,
        '1.01',
      );
      expect(
        evaluateExpression(f(MathFunction.round, [n('-1.005'), n('2')]))
            .exactDecimal,
        '-1.01',
      );
      expect(
        evaluateExpression(
          f(MathFunction.round, [n('.1234567890125'), n('12')]),
        ).exactDecimal,
        '0.123456789013',
      );
    });
  });

  group('科学函数与固定验算', () {
    test('常量、开方、对数、指数及弧度三角函数', () {
      final pi = evaluateExpression(const ConstantNode(MathConstant.pi));
      expect(pi.value, math.pi);
      expect(pi.exact, isNull);
      expect(
        evaluateExpression(const ConstantNode(MathConstant.e)).value,
        math.e,
      );
      final examples = <(MathFunction, List<ExprNode>, double)>[
        (MathFunction.sqrt, [n('9')], 3),
        (MathFunction.ln, [const ConstantNode(MathConstant.e)], 1),
        (MathFunction.log10, [n('1000')], 3),
        (MathFunction.exp, [n('1')], math.e),
        (
          MathFunction.sin,
          [
            f(MathFunction.rad, [n('90')]),
          ],
          1,
        ),
        (MathFunction.cos, [const ConstantNode(MathConstant.pi)], -1),
        (
          MathFunction.tan,
          [
            f(MathFunction.rad, [n('45')]),
          ],
          1,
        ),
        (MathFunction.rad, [n('180')], math.pi),
        (MathFunction.nthRoot, [n('3'), n('-8')], -2),
        (MathFunction.nthRoot, [n('-3'), n('-8')], -.5),
        (MathFunction.nthRoot, [n('2.5'), n('32')], 4),
      ];
      for (final (fn, args, expected) in examples) {
        final actual = evaluateExpression(f(fn, args));
        expect(actual.value, closeTo(expected, 1e-12), reason: fn.name);
        expect(actual.exactDecimal, isNull);
      }
    });

    test('浮选一级动力学按原始变量值代入，无单位换算', () {
      final ast = b(
        BinaryOp.mul,
        const VariableRefNode('limit'),
        b(
          BinaryOp.sub,
          n('1'),
          f(MathFunction.exp, [
            const UnaryNode(
              UnaryOp.negate,
              BinaryNode(
                BinaryOp.mul,
                VariableRefNode('k'),
                VariableRefNode('t'),
              ),
            ),
          ]),
        ),
      );
      final time = DateTime.utc(2026, 12, 2);
      final formula = CustomFormulaSpec(
        id: 'kinetics',
        name: '浮选一级动力学',
        ast: ast,
        variables: const [
          CustomFormulaVariable(varId: 'limit', label: '极限回收率', unit: '%'),
          CustomFormulaVariable(varId: 'k', label: '速率常数', unit: 'min⁻¹'),
          CustomFormulaVariable(varId: 't', label: '时间', unit: 'min'),
        ],
        resultLabel: '回收率',
        resultUnit: '%',
        createdAt: time,
        updatedAt: time,
      );
      final result = evaluateCustomFormula(
        formula,
        variables: {'limit': '92.500', 'k': '0.45', 't': '6'},
      );
      expect(result.value, closeTo(86.28349007157315, 1e-12));
      expect(result.value.toStringAsFixed(3), '86.283');
      expect(result.exactDecimal, isNull);
      expect(result.steps.first, contains('极限回收率'));
      expect(result.steps[1], startsWith('代入：'));
      expect(result.steps[1], contains('92.500'));
      expect(result.steps, contains(contains('= -2.7')));
      expect(result.steps.last, startsWith('回收率 ≈ '));
      expect(result.stepQuantities, contains((value: -2.7, unit: '')));
      expect(result.stepQuantities.last, (value: result.value, unit: '%'));
    });

    test('自定义公式求值也拦截空白变量显示名和非法默认值', () {
      final time = DateTime.utc(2026, 12, 2);
      for (final (variable, matcher) in [
        (
          const CustomFormulaVariable(varId: 'x', label: ' '),
          isA<FormatException>().having(
            (exception) => exception.message,
            'message',
            '变量显示名不能为空。',
          ),
        ),
        (
          const CustomFormulaVariable(
            varId: 'x',
            label: '样品',
            defaultValue: 'NaN',
          ),
          error(ExpressionError.invalidNumber),
        ),
      ]) {
        final formula = CustomFormulaSpec(
          id: 'sample',
          name: '样品',
          ast: const VariableRefNode('x'),
          variables: [variable],
          resultLabel: '结果',
          createdAt: time,
          updatedAt: time,
        );
        expect(
          () => evaluateCustomFormula(formula, variables: {'x': '1'}),
          throwsA(matcher),
        );
      }
    });

    test('Rosin-Rammler 拟合与 R=100 除零', () {
      final ast = f(MathFunction.ln, [
        f(MathFunction.ln, [
          b(
            BinaryOp.fraction,
            n('100'),
            b(BinaryOp.sub, n('100'), const VariableRefNode('R')),
          ),
        ]),
      ]);
      final result = evaluateExpression(ast, variables: {'R': '80'});
      expect(result.value, closeTo(0.47588499532711054, 1e-13));
      expect(result.value.toStringAsFixed(3), '0.476');
      expect(
        () => evaluateExpression(ast, variables: {'R': '100'}),
        throwsA(error(ExpressionError.divisionByZero).alsoMessage('除数/分母不能为零')),
      );
    });
  });

  group('领域边界与溢出', () {
    final cases = <(String, ExprNode, ExpressionError)>[
      ('除零', b(BinaryOp.div, n('1'), n('0')), ExpressionError.divisionByZero),
      (
        '负数开平方',
        f(MathFunction.sqrt, [n('-1')]),
        ExpressionError.negativeSquareRoot,
      ),
      (
        '零次根',
        f(MathFunction.nthRoot, [n('0'), n('1')]),
        ExpressionError.invalidRoot,
      ),
      (
        '负数偶次根',
        f(MathFunction.nthRoot, [n('2'), n('-8')]),
        ExpressionError.invalidRoot,
      ),
      (
        '负数小数次根',
        f(MathFunction.nthRoot, [n('2.1'), n('-8')]),
        ExpressionError.invalidRoot,
      ),
      (
        '零的负次根',
        f(MathFunction.nthRoot, [n('-3'), n('0')]),
        ExpressionError.invalidRoot,
      ),
      ('零的负次幂', b(BinaryOp.pow, n('0'), n('-2')), ExpressionError.invalidPower),
      (
        '负数小数次幂',
        b(BinaryOp.pow, n('-2'), n('.5')),
        ExpressionError.invalidPower,
      ),
      ('ln(0)', f(MathFunction.ln, [n('0')]), ExpressionError.invalidLogarithm),
      (
        'lg(-2)',
        f(MathFunction.log10, [n('-2')]),
        ExpressionError.invalidLogarithm,
      ),
      (
        '奇倍 π/2 正切',
        f(MathFunction.tan, [
          f(MathFunction.rad, [n('270')]),
        ]),
        ExpressionError.undefinedTangent,
      ),
      for (final places in ['.5', '-1', '13', '1e500'])
        (
          '非法舍入位数 $places',
          f(MathFunction.round, [n('1'), n(places)]),
          ExpressionError.invalidRoundPlaces,
        ),
      ('空占位', const PlaceholderNode(), ExpressionError.placeholder),
      ('参数数量', f(MathFunction.sqrt, []), ExpressionError.invalidStructure),
      ('缺失 Ans', const VariableRefNode('Ans'), ExpressionError.unknownVariable),
      for (final literal in ['NaN', 'Infinity', '0x10', ''])
        ('非法字面量 $literal', n(literal), ExpressionError.invalidNumber),
      for (final literal in [
        '1e500',
        '1e90000000000000',
        '1e-9223372036854775808',
      ])
        ('超范围字面量 $literal', n(literal), ExpressionError.outOfRange),
      ('指数溢出', f(MathFunction.exp, [n('1000')]), ExpressionError.outOfRange),
      (
        '浮点相乘溢出',
        b(BinaryOp.mul, n('1e308'), const ConstantNode(MathConstant.pi)),
        ExpressionError.outOfRange,
      ),
      (
        '超范围整数幂',
        b(BinaryOp.pow, n('10'), n('1001')),
        ExpressionError.outOfRange,
      ),
    ];
    for (final (name, ast, code) in cases) {
      test(
        name,
        () => expect(() => evaluateExpression(ast), throwsA(error(code))),
      );
    }
  });
}

extension on Matcher {
  Matcher alsoMessage(String message) => allOf(
    this,
    isA<ExpressionException>().having(
      (error) => error.message,
      'message',
      message,
    ),
  );
}
