import 'package:flutter_test/flutter_test.dart';
import 'package:mining_assistant/presentation/formula_editor_state.dart';
import 'package:mining_core/mining_core.dart';

void main() {
  test('分式、幂、平方根和 n 次根提供独立槽位且可向前后双向进出', () {
    final editor = FormulaEditorState();
    editor.binary(BinaryOp.fraction);
    expect(editor.focusDescription, '分子');
    editor.digit('8');
    editor.function(MathFunction.nthRoot);
    expect(editor.focusDescription, '根指数');
    editor.digit('3');
    editor.move(forward: true); // 被开方数起点
    expect(editor.focusDescription, '被开方数');
    editor.move(forward: true); // 越过 '8' 到末尾
    editor.move(forward: true); // 跳出 nthRoot 到分子末尾
    expect(editor.focusDescription, '分子');
    editor.move(forward: true); // 进入分母
    expect(editor.focusDescription, '分母');
    editor.digit('4');
    editor.function(MathFunction.sqrt);
    expect(editor.focusDescription, '根号内');
    editor.move(forward: true); // 跳出 sqrt 到分母内 √4 后
    editor.binary(BinaryOp.pow);
    expect(editor.focusDescription, '指数');
    editor.digit('2');
    expect(evaluateExpression(editor.root).value, closeTo(.5, 1e-12));
  });

  test('可在分式前补充公式，并可在数字中间光标编辑', () {
    final editor = FormulaEditorState()
      ..binary(BinaryOp.fraction)
      ..digit('8')
      ..digit('5')
      ..digit('6')
      ..move(forward: true)
      ..digit('5')
      ..digit('8');
    // 在 5|8 中间插入 9 -> 598，再退格还原 58
    editor.move(forward: false);
    editor.digit('9');
    expect(evaluateExpression(editor.root).value, closeTo(856 / 598, 1e-12));
    editor.backspace();
    expect(evaluateExpression(editor.root).value, closeTo(856 / 58, 1e-12));

    // 连续按 ← 从分母一步步退回分子、再退到分式正前方
    editor.move(forward: false); // 5|8
    editor.move(forward: false); // |58 (分母最左)
    editor.move(forward: false); // 856| (分子末尾)
    editor.move(forward: false); // 85|6
    editor.move(forward: false); // 8|56
    editor.move(forward: false); // |856 (分子最左)
    editor.move(forward: false); // | (856/58) 分式正前方！
    expect(editor.cursor, const MathCursor([], 0));
    expect(editor.focusDescription, '分式前');

    editor
      ..digit('2')
      ..binary(BinaryOp.add);
    expect(evaluateExpression(editor.root).value, closeTo(2 + 856 / 58, 1e-12));
  });

  test('删除 sin、ln、√、n次根、括号等外壳时完整保留内部分式且可撤销', () {
    void checkUnwrap(
      String label,
      void Function(FormulaEditorState editor) wrap, {
      bool stepIntoLeftToBackspace = true,
    }) {
      FormulaEditorState makeWrapped() => FormulaEditorState()
        ..binary(BinaryOp.fraction)
        ..digit('7')
        ..digit('8')
        ..move(forward: true)
        ..digit('7')
        ..digit('4')
        ..moveOut();

      // 方式 1：点击「去壳」按钮（unwrap）直接剥壳
      final byButton = makeWrapped();
      wrap(byButton);
      expect(byButton.canUnwrap, isTrue, reason: label);
      byButton.unwrap();
      expect(
        evaluateExpression(byButton.root).value,
        closeTo(78 / 74, 1e-12),
        reason: '$label unwrap',
      );
      byButton.undo();
      final wrappedTree = byButton.root.toJson();
      expect(wrappedTree['type'], isNot('binary'), reason: '$label undo');

      // 方式 2：光标退到外层容器最左端（rowPath 长度为 1 且 offset == 0）按 ⌫ 剥壳保留分式
      if (stepIntoLeftToBackspace) {
        final byBackspace = makeWrapped();
        wrap(byBackspace);
        while (!(byBackspace.cursor.rowPath.length == 1 &&
            byBackspace.cursor.offset == 0)) {
          byBackspace.move(forward: false);
        }
        byBackspace.backspace();
        expect(
          evaluateExpression(byBackspace.root).value,
          closeTo(78 / 74, 1e-12),
          reason: '$label left backspace',
        );
      }
    }

    checkUnwrap('sqrt', (e) => e.function(MathFunction.sqrt));
    checkUnwrap('sin', (e) => e.function(MathFunction.sin));
    checkUnwrap('ln', (e) => e.function(MathFunction.ln));
    checkUnwrap('group', (e) => e.group());
    checkUnwrap('nthRoot', (e) {
      e.function(MathFunction.nthRoot);
      e.digit('3');
      e.move(forward: false); // 3|
    }, stepIntoLeftToBackspace: true);

    // 拆分数与去幂次
    final frac = FormulaEditorState()
      ..binary(BinaryOp.fraction)
      ..digit('7')
      ..digit('8')
      ..move(forward: true)
      ..digit('7')
      ..digit('4');
    expect(frac.unwrapLabel, '拆分数');
    frac.unwrap();
    expect(evaluateExpression(frac.root).value, closeTo(78 / 74, 1e-12));

    final pow = FormulaEditorState()
      ..digit('1')
      ..digit('2')
      ..digit('3')
      ..binary(BinaryOp.pow)
      ..digit('4')
      ..digit('5')
      ..digit('6');
    expect(pow.unwrapLabel, '去幂次');
    pow.unwrap();
    expect(evaluateExpression(pow.root).exactDecimal, '123');
  });

  test('变量删除安全更新光标，撤销恢复引用、变量和焦点', () {
    final editor = FormulaEditorState();
    const variable = CustomFormulaVariable(
      varId: 'x',
      label: '给矿',
      defaultValue: '2',
    );
    editor.saveVariable(variable);
    editor.insertVariable('x');
    editor.binary(BinaryOp.add);
    editor.insertVariable('x');
    final original = editor.root.toJson();
    expect(editor.references('x'), isTrue);
    editor.deleteVariable('x');
    expect((editor.document.items.single as SymbolItem).symbol, '+');
    expect(editor.cursor, const MathCursor([], 1));
    expect(editor.variables, isEmpty);
    editor.undo();
    expect(editor.root.toJson(), original);
    expect(editor.variables.single, variable);
    expect(editor.cursor, const MathCursor([], 3));
  });

  test('逐字退格、防双小数点与至少 50 次撤销', () {
    final editor = FormulaEditorState();
    editor.digit('2');
    editor.digit('.');
    editor.digit('.');
    editor.digit('5');
    expect((editor.root as NumberLiteralNode).raw, '2.5');
    editor.backspace();
    expect((editor.root as NumberLiteralNode).raw, '2.');
    editor.binary(BinaryOp.add);
    editor.backspace();
    expect((editor.root as NumberLiteralNode).raw, '2.');
    editor.backspace();
    editor.backspace();
    expect(editor.document.isEmpty, isTrue);
    editor.group();
    editor.backspace();
    expect(editor.document.isEmpty, isTrue);
    editor.function(MathFunction.ln);
    editor.backspace();
    expect(editor.document.isEmpty, isTrue);
    editor.function(MathFunction.max);
    editor.insertConstant(MathConstant.e);
    editor.move(forward: true);
    editor.backspace();
    expect(editor.root, isA<ConstantNode>());
    editor.backspace();
    expect(editor.document.isEmpty, isTrue);

    final boundedUndo = FormulaEditorState();
    for (var n = 0; n < 60; n++) {
      boundedUndo.digit('1');
    }
    for (var n = 0; n < 50; n++) {
      boundedUndo.undo();
    }
    expect((boundedUndo.root as NumberLiteralNode).raw, '1' * 10);
    expect(boundedUndo.canUndo, isFalse);
  });

  test('一元操作可切换，双参数函数与隐式乘法自然结合', () {
    final editor = FormulaEditorState()..digit('8');
    editor.unary(UnaryOp.negate);
    expect(evaluateExpression(editor.root).exactDecimal, '-8');
    editor.unary(UnaryOp.negate);
    editor.unary(UnaryOp.percent);
    expect(evaluateExpression(editor.root).exactDecimal, '0.08');
    editor.unary(UnaryOp.percent);
    editor.function(MathFunction.min);
    editor.digit('5');
    expect(evaluateExpression(editor.root).exactDecimal, '5');

    // 容器外隐式乘法
    final implicit = FormulaEditorState()
      ..saveVariable(const CustomFormulaVariable(varId: 'k', label: '系数'))
      ..binary(BinaryOp.fraction)
      ..digit('3')
      ..move(forward: true)
      ..digit('2')
      ..moveOut()
      ..insertVariable('k');
    expect(
      evaluateExpression(implicit.root, variables: {'k': '4'}).exactDecimal,
      '6',
    );
  });

  test('结构预算拒绝过深编辑且保留原树', () {
    final editor = FormulaEditorState();
    for (var i = 0; i < 31; i++) {
      editor.group();
    }
    final rootJson = editor.root.toJson();
    expect(
      editor.group,
      throwsA(
        isA<ExpressionException>().having(
          (e) => e.code,
          'code',
          ExpressionError.tooDeep,
        ),
      ),
    );
    expect(editor.root.toJson(), rootJson);
  });

  test('浮选一级动力学、Rosin-Rammler 及图 4 公式可构建并精确往返', () {
    final kinetics = FormulaEditorState()
      ..insertVariable('limit')
      ..binary(BinaryOp.mul)
      ..group()
      ..digit('1')
      ..binary(BinaryOp.sub)
      ..function(MathFunction.exp)
      ..unary(UnaryOp.negate)
      ..insertVariable('k')
      ..binary(BinaryOp.mul)
      ..insertVariable('t');
    expect(
      evaluateExpression(
        kinetics.root,
        variables: {'limit': '92.5', 'k': '0.45', 't': '6'},
      ).value,
      closeTo(86.28349007157315, 1e-12),
    );

    final rr = FormulaEditorState()
      ..digit('1')
      ..digit('0')
      ..digit('0')
      ..binary(BinaryOp.fraction)
      ..group()
      ..digit('1')
      ..digit('0')
      ..digit('0')
      ..binary(BinaryOp.sub)
      ..insertVariable('R')
      ..moveOut()
      ..moveOut()
      ..function(MathFunction.ln)
      ..moveOut()
      ..function(MathFunction.ln);
    expect(
      evaluateExpression(rr.root, variables: {'R': '80'}).value,
      closeTo(.47588499532711054, 1e-12),
    );
    expect(
      () => evaluateExpression(rr.root, variables: {'R': '100'}),
      throwsA(
        isA<ExpressionException>().having(
          (e) => e.code,
          'code',
          ExpressionError.divisionByZero,
        ),
      ),
    );

    // 图 4 公式 + ExprNode <-> MathRow 往返
    final fig4 = FormulaEditorState()
      ..binary(BinaryOp.fraction)
      ..digit('1')
      ..digit('2')
      ..digit('3')
      ..move(forward: true)
      ..digit('4')
      ..digit('5')
      ..digit('6')
      ..move(forward: true)
      ..binary(BinaryOp.mul)
      ..binary(BinaryOp.fraction)
      ..digit('1')
      ..digit('2')
      ..digit('3')
      ..move(forward: true)
      ..digit('4')
      ..digit('5')
      ..digit('6')
      ..move(forward: true)
      ..binary(BinaryOp.mul)
      ..digit('1')
      ..digit('2')
      ..digit('3')
      ..binary(BinaryOp.pow)
      ..digit('4')
      ..digit('5')
      ..digit('6')
      ..move(forward: true)
      ..binary(BinaryOp.div)
      ..function(MathFunction.sqrt)
      ..digit('4')
      ..move(forward: true);
    final ast = fig4.buildAst();
    final roundTrip = parseMathRow(exprNodeToMathRow(ast));
    expect(roundTrip.toJson(), ast.toJson());
  });
}
