import 'dart:convert';

import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

final _stamp = DateTime.utc(2026, 12, 2, 6, 7, 8, 9, 123);

CustomFormulaSpec _spec({
  String id = 'kinetics',
  ExprNode ast = const VariableRefNode('k'),
  List<CustomFormulaVariable> variables = const [
    CustomFormulaVariable(
      varId: 'k',
      label: '速率常数',
      unit: 'min⁻¹',
      defaultValue: ' +0.00250 ',
    ),
  ],
}) => CustomFormulaSpec(
  id: id,
  name: '选矿公式',
  description: '保留字符串中的 {"引号"} 与 \\ 建模说明',
  ast: ast,
  variables: variables,
  resultLabel: '回收率',
  resultUnit: '%',
  defaultDecimalPlaces: 6,
  createdAt: _stamp,
  updatedAt: _stamp.add(const Duration(hours: 1)),
);

Map<String, Object?> _envelope(List<Object?> formulas) => {
  'schema': CustomFormulaCodec.schema,
  'schemaVersion': 1,
  'exportedAt': _stamp.toIso8601String(),
  'appVersion': '0.7.0',
  'formulas': formulas,
};

CustomFormulaBundle _decode(Object? json) =>
    CustomFormulaCodec.decode(utf8.encode(jsonEncode(json)));

Matcher _expressionError(ExpressionError code) =>
    isA<ExpressionException>().having((e) => e.code, 'code', code);

void main() {
  test('UTF-8 批量及单条往返保留节点种类、数值原文、变量和微秒时间', () {
    final ast = GroupNode(
      FunctionCallNode(MathFunction.min, [
        const BinaryNode(
          BinaryOp.fraction,
          UnaryNode(UnaryOp.percent, NumberLiteralNode(' +12.3400 ')),
          ConstantNode(MathConstant.pi),
        ),
        const VariableRefNode('k'),
      ]),
    );
    final formulas = [_spec(ast: ast), _spec(id: 'second')];
    for (final batch in [
      [formulas.first],
      formulas,
    ]) {
      final bytes = CustomFormulaCodec.encode(
        batch,
        appVersion: '0.7.0',
        exportedAt: _stamp,
      );
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      expect(
        json.keys,
        unorderedEquals([
          'schema',
          'schemaVersion',
          'exportedAt',
          'appVersion',
          'formulas',
        ]),
      );
      expect(json['schema'], 'mining_assistant.custom_formula');
      expect(json['schemaVersion'], 1);
      expect(json['exportedAt'], '2026-12-02T06:07:08.009123Z');
      final decoded = CustomFormulaCodec.decode(bytes);
      expect(decoded.exportedAt, _stamp);
      expect(decoded.appVersion, '0.7.0');
      expect(
        decoded.formulas.first.variables.single.defaultValue,
        ' +0.00250 ',
      );
      expect(
        decoded.formulas.map((f) => f.toJson()),
        batch.map((f) => f.toJson()),
      );
      expect(decoded.formulas, isA<List<CustomFormulaSpec>>());
      expect(() => decoded.formulas.clear(), throwsUnsupportedError);
      expect(
        () => decoded.formulas.first.variables.clear(),
        throwsUnsupportedError,
      );
      expect(
        () => (ast.inner as FunctionCallNode).args.clear(),
        throwsUnsupportedError,
      );
    }
  });

  test('兼容旧变量字段，拒绝非字符串默认值', () {
    final json = _spec().toJson();
    final variable = _spec().variables.single.toJson()..remove('defaultValue');
    json['variables'] = [variable];
    expect(
      _decode(_envelope([json])).formulas.single.variables.single.defaultValue,
      '',
    );
    for (final invalid in [null, 1, true, []]) {
      variable['defaultValue'] = invalid;
      expect(() => _decode(_envelope([json])), throwsFormatException);
    }
  });

  test('导入拒绝空白变量显示名和非法默认值', () {
    for (final (variable, error) in [
      (
        const CustomFormulaVariable(varId: 'k', label: '  '),
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          '变量显示名不能为空。',
        ),
      ),
      (
        const CustomFormulaVariable(
          varId: 'k',
          label: '速率',
          defaultValue: '1.2.3',
        ),
        _expressionError(ExpressionError.invalidNumber),
      ),
    ]) {
      final formula = _spec(variables: [variable]);
      expect(() => _decode(_envelope([formula.toJson()])), throwsA(error));
    }
  });

  test('编辑态节点可编解码，公式的导入、导出和求值都拦截占位', () {
    const ast = GroupNode(PlaceholderNode());
    expect(ExprNode.fromJson(ast.toJson()).toJson(), ast.toJson());
    final formula = _spec(ast: ast);
    final matcher = throwsA(_expressionError(ExpressionError.placeholder));
    expect(() => _decode(_envelope([formula.toJson()])), matcher);
    expect(
      () => CustomFormulaCodec.encode(
        [formula],
        appVersion: '0.7.0',
        exportedAt: _stamp,
      ),
      matcher,
    );
    expect(() => evaluateCustomFormula(formula, variables: {}), matcher);
  });

  test('限制 AST 深度 32 层和总节点 256 个，边界合法', () {
    ExprNode deep(int depth) {
      ExprNode ast = const NumberLiteralNode('1');
      for (var i = 1; i < depth; i++) {
        ast = GroupNode(ast);
      }
      return ast;
    }

    ExprNode balanced(int depth) {
      if (depth == 1) return const NumberLiteralNode('1');
      final child = balanced(depth - 1);
      return BinaryNode(BinaryOp.add, child, child);
    }

    final cases = [
      (deep(32), deep(33), ExpressionError.tooDeep),
      (
        GroupNode(balanced(8)),
        GroupNode(GroupNode(balanced(8))),
        ExpressionError.tooManyNodes,
      ),
    ];
    for (final (valid, invalid, code) in cases) {
      expect(
        _decode(_envelope([_spec(ast: valid).toJson()])).formulas,
        hasLength(1),
      );
      expect(
        () => _decode(_envelope([_spec(ast: invalid).toJson()])),
        throwsA(_expressionError(code)),
      );
      expect(
        () => evaluateExpression(invalid),
        throwsA(_expressionError(code)),
      );
    }
  });

  test('拒绝未知节点、运算符、函数、常量、参数数量和非原文数值', () {
    const one = {'type': 'number', 'raw': '1'};
    for (final ast in [
      {'type': 'eval', 'raw': 'system()'},
      {'type': 'binary', 'op': 'mod', 'left': one, 'right': one},
      {'type': 'unary', 'op': 'factorial', 'operand': one},
      {
        'type': 'function',
        'fn': 'custom',
        'args': [one],
      },
      {
        'type': 'function',
        'fn': 'min',
        'args': [one],
      },
      {'type': 'constant', 'constant': 'tau'},
      {'type': 'number', 'raw': 1},
    ]) {
      expect(
        () => _decode(
          _envelope([
            {..._spec().toJson(), 'ast': ast},
          ]),
        ),
        throwsA(_expressionError(ExpressionError.invalidStructure)),
      );
    }
    expect(
      () => _decode(
        _envelope([_spec(ast: const NumberLiteralNode('Infinity')).toJson()]),
      ),
      throwsA(_expressionError(ExpressionError.invalidNumber)),
    );
  });

  test('拒绝不存在的变量、非法变量列表、空名称与越界或非整数位数', () {
    final json = _spec().toJson();
    const varJson = {'varId': 'k', 'label': 'k', 'unit': ''};
    final invalid = [
      {
        'variables': [varJson, varJson],
      },
      {
        'variables': [
          {...varJson, 'varId': ' '},
        ],
      },
      {
        'variables': [
          for (var i = 0; i < 13; i++) {...varJson, 'varId': '$i'},
        ],
      },
      {'name': ' '},
      {'resultLabel': ''},
      {'defaultDecimalPlaces': -1},
      {'defaultDecimalPlaces': 7},
      {'defaultDecimalPlaces': 3.0},
      {'defaultDecimalPlaces': '3'},
    ];
    for (final change in invalid) {
      expect(
        () => _decode(
          _envelope([
            {...json, ...change},
          ]),
        ),
        throwsFormatException,
        reason: change.toString(),
      );
    }
    expect(
      () => _decode(
        _envelope([
          {...json, 'variables': []},
        ]),
      ),
      throwsA(_expressionError(ExpressionError.unknownVariable)),
    );
    expect(
      () => evaluateCustomFormula(_spec(), variables: {}),
      throwsA(_expressionError(ExpressionError.unknownVariable)),
    );
  });

  test('仅接受 v1、UTC 文件日期及 1 到 100 条公式，拦截异常编码和 JSON 深度', () {
    final json = _envelope([_spec().toJson()]);
    for (final change in [
      {'schema': 'other'},
      {'schemaVersion': 2},
      {'schemaVersion': 1.0},
      {'exportedAt': '2026-12-02T10:11:12+08:00'},
      {'exportedAt': '2026-12-02T10:11:12'},
      {'exportedAt': '2026-02-31T10:11:12Z'},
      {'appVersion': ''},
      {'formulas': []},
      {'formulas': List.filled(101, _spec().toJson())},
    ]) {
      expect(() => _decode({...json, ...change}), throwsFormatException);
    }
    expect(
      _decode({...json, 'formulas': List.filled(100, _spec().toJson())})
          .formulas,
      hasLength(100),
    );
    expect(() => CustomFormulaCodec.decode([0xff]), throwsFormatException);
    expect(
      () => CustomFormulaCodec.decode(utf8.encode('{oops')),
      throwsFormatException,
    );
    expect(
      () => CustomFormulaCodec.decode(utf8.encode('${'[' * 500}0${']' * 500}')),
      throwsFormatException,
    );
  });
}
