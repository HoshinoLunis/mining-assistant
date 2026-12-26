import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/presentation/formula_editor_state.dart';
import 'package:mining_assistant/presentation/formula_math_canvas.dart';
import 'package:mining_core/mining_core.dart';

void main() {
  testWidgets('long imported numbers stay editable with bounded hit targets', (
    tester,
  ) async {
    final literal = '0.${'1' * 598}';
    final editor = FormulaEditorState(root: NumberLiteralNode(literal));
    expect(editor.document.exceedsEditBudget, isTrue);
    expect(() => editor.digit('5'), throwsA(isA<ExpressionException>()));
    editor.backspace();
    expect(
      (editor.buildAst() as NumberLiteralNode).raw,
      literal.substring(0, 599),
    );
    editor.undo();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FormulaEditCanvas(
            document: editor.document,
            cursor: editor.cursor,
            onCursorChanged: editor.setCursor,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(FormulaEditCanvas),
        matching: find.byType(GestureDetector),
      ),
      findsNWidgets(4), // canvas-area + tap-start + merged number + tap-end
    );
    final caret = tester.getCenter(
      find.byKey(const ValueKey('formula-cursor-caret')),
    );
    await tester.tapAt(caret - const Offset(52, 0));
    expect(editor.cursor.offset, inInclusiveRange(590, 599));
    for (var i = 0; i < 89; i++) {
      editor.backspace();
    }
    editor.digit('7');
    expect(editor.document.items.length, 512);
    expect(() => editor.digit('5'), throwsA(isA<ExpressionException>()));
    final scientific = FormulaEditorState(
      root: NumberLiteralNode('${literal}e-10'),
    );
    expect((scientific.buildAst() as NumberLiteralNode).raw, '${literal}e-10');
  });

  testWidgets('分式、幂与 n 次根分别暴露可点选的槽位', (tester) async {
    final ast = BinaryNode(
      BinaryOp.fraction,
      FunctionCallNode(MathFunction.nthRoot, const [
        NumberLiteralNode('3'),
        BinaryNode(BinaryOp.pow, VariableRefNode('x'), NumberLiteralNode('2')),
      ]),
      FunctionCallNode(MathFunction.sqrt, const [PlaceholderNode()]),
    );
    List<int>? selection;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Center(
            child: FormulaMathCanvas(
              root: ast,
              variables: const [CustomFormulaVariable(varId: 'x', label: '样品')],
              onSelect: (path) => selection = path,
            ),
          ),
        ),
      ),
    );
    expect(find.text('样品'), findsOneWidget);
    expect(find.text('□'), findsOneWidget);
    for (final path in [
      [0, 0],
      [0, 1, 1],
      [1, 0],
    ]) {
      await tester.tap(find.byKey(ValueKey('formula-node-${path.join('.')}')));
      expect(selection, path);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('只读画布的深层长公式可以在两个方向滚动', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ExprNode ast = NumberLiteralNode('2' * 120);
    for (var depth = 0; depth < 16; depth++) {
      ast = BinaryNode(BinaryOp.fraction, ast, const NumberLiteralNode('2'));
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FormulaMathCanvas(root: ast, maxHeight: 120)),
      ),
    );
    final scrollables = find.byType(Scrollable);
    expect(scrollables, findsNWidgets(2));
    final vertical = tester.state<ScrollableState>(scrollables.at(0)).position;
    final horizontal = tester
        .state<ScrollableState>(scrollables.at(1))
        .position;
    expect(vertical.maxScrollExtent, greaterThan(0));
    expect(horizontal.maxScrollExtent, greaterThan(0));
    expect(find.byKey(const ValueKey('formula-node-')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('选中外层容器时显示竖线光标且不插入多余括号', (tester) async {
    final figure4Ast = BinaryNode(
      BinaryOp.div,
      const BinaryNode(
        BinaryOp.mul,
        BinaryNode(
          BinaryOp.mul,
          BinaryNode(
            BinaryOp.fraction,
            NumberLiteralNode('123'),
            NumberLiteralNode('456'),
          ),
          BinaryNode(
            BinaryOp.fraction,
            NumberLiteralNode('123'),
            NumberLiteralNode('456'),
          ),
        ),
        BinaryNode(
          BinaryOp.pow,
          NumberLiteralNode('123'),
          NumberLiteralNode('456'),
        ),
      ),
      FunctionCallNode(MathFunction.sqrt, const [NumberLiteralNode('4')]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FormulaMathCanvas(
            root: figure4Ast,
            selectedPath: const [],
            onSelect: (_) {},
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('formula-cursor-caret')), findsOneWidget);
    expect(find.textContaining('('), findsNothing);
    expect(find.textContaining(')'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FormulaEditCanvas 显示竖线光标并可点击首尾定位且零多余括号', (tester) async {
    final editor = FormulaEditorState()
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
      ..digit('2')
      ..binary(BinaryOp.pow)
      ..digit('3')
      ..move(forward: true)
      ..binary(BinaryOp.div)
      ..function(MathFunction.sqrt)
      ..digit('4')
      ..moveOut();
    late MathCursor updatedCursor;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FormulaEditCanvas(
            document: editor.document,
            cursor: editor.cursor,
            resultLabel: '结果',
            onCursorChanged: (next) {
              updatedCursor = next;
              editor.setCursor(next);
            },
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('formula-cursor-caret')), findsOneWidget);
    expect(find.textContaining('('), findsNothing);
    await tester.tap(find.byKey(const ValueKey('formula-tap-start')));
    expect(updatedCursor, const MathCursor([], 0));
    await tester.tap(find.byKey(const ValueKey('formula-tap-end')));
    expect(updatedCursor, MathCursor(const [], editor.document.items.length));
    expect(tester.takeException(), isNull);
  });
}
