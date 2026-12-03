import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/calculator_precision.dart';
import 'package:mining_assistant/application/custom_formula_snapshot.dart';
import 'package:mining_assistant/presentation/custom_formula_editor_page.dart';
import 'package:mining_assistant/presentation/custom_formula_runner_page.dart';
import 'package:mining_assistant/presentation/formula_editor_state.dart';
import 'package:mining_assistant/presentation/formula_math_canvas.dart';
import 'package:mining_core/mining_core.dart';

import 'support/memory_calculation_records.dart';
import 'support/memory_custom_formula_repository.dart';

void main() {
  testWidgets('窄屏从计算器创建动力学公式，试算、窄屏结果折叠和推导', (tester) async {
    final (formulas, records) = await _app(tester);
    await _createKinetics(tester);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.byType(EditableText), findsNothing);
    expect(find.text('三角函数默认弧度制，角度请用 rad() 转换'), findsOneWidget);

    await _tap(tester, 'formula-editor-preview');
    expect(_text(tester, 'formula-preview-result'), '86.283 %');
    expect(find.textContaining('86.283490071573'), findsNothing);
    await tester.tap(find.text('关闭').last);
    await tester.pumpAndSettle();
    await _tap(tester, 'formula-editor-save');
    expect(formulas.items.single.id, startsWith('cf_'));
    expect(_text(tester, 'custom-formula-result'), '86.283 %');
    expect(find.byType(CustomFormulaRunnerPage), findsOneWidget);
    expect(find.text('自定义数值公式 · 纯数值运算，单位仅作展示提示，不自动换算'), findsOneWidget);
    expect(records.rows, isEmpty);
    await _tap(tester, 'custom-formula-precision');
    await _tapFinder(
      tester,
      find.widgetWithText(CheckedPopupMenuItem<int>, '5 位小数'),
    );
    expect(_text(tester, 'custom-formula-result'), '86.28349 %');
    expect(records.places[customFormulaToolId(formulas.items.single.id)], 5);
    await _tap(tester, 'custom-formula-precision');
    await _tapFinder(
      tester,
      find.widgetWithText(CheckedPopupMenuItem<int>, '3 位小数'),
    );

    final field = _key('custom-input-v1');
    expect(tester.widget<TextField>(field).controller!.text, '92.5');
    await _tap(tester, 'custom-input-v1');
    tester.view.viewInsets = FakeViewPadding(
      bottom: 250 * tester.view.devicePixelRatio,
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSize(_key('dock-compact-bar')).height,
      lessThanOrEqualTo(56),
    );
    expect(_text(tester, 'custom-formula-result'), '86.283 %');
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(_key('dock-compact-bar'), findsNothing);
    await _tap(tester, 'show-steps-sheet');
    expect(find.text('计算推导过程'), findsWidgets);
    expect(find.textContaining('86.283490071573'), findsNothing);
    expect(find.textContaining('回收率 ≈ 86.283 %'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('深色 1080×1920 从分类创建 Rosin-Rammler，80 正常、100 除零', (tester) async {
    final (formulas, _) = await _app(tester, narrow: false);
    await _tap(tester, 'nav-categories');
    await _tap(tester, 'create-custom-formula-category');
    await _metadata(tester, 'Rosin-Rammler', '拟合值');
    await _variable(tester, '筛下率 R', '', '80');
    await _keys(tester, ['1', '0', '0', '分式', '(...)', '1', '0', '0', '−']);
    await _tap(tester, 'formula-variable-v1');
    final canvas = find.byType(FormulaEditCanvas);
    expect(
      parseMathRow(
        tester.widget<FormulaEditCanvas>(canvas).document,
        allowPlaceholders: true,
      ),
      isA<BinaryNode>(),
    );
    await _tap(tester, 'formula-key-move-out'); // 跳出分母括号
    await _tap(tester, 'formula-key-move-out'); // 跳出分式
    await _tap(tester, 'formula-key-函数');
    await _tap(tester, 'formula-key-ln');
    await _tap(tester, 'formula-key-move-out'); // 跳出第一层 ln
    await _tap(tester, 'formula-key-ln');
    await _tap(tester, 'formula-editor-save');
    expect(formulas.items.single.name, 'Rosin-Rammler');
    expect(_text(tester, 'custom-formula-result'), '0.476');
    expect(
      Theme.of(tester.element(find.byType(CustomFormulaRunnerPage))).brightness,
      Brightness.dark,
    );
    await tester.enterText(_key('custom-input-v1'), '100');
    await tester.pumpAndSettle();
    expect(_text(tester, 'custom-formula-result'), '除数/分母不能为零');
    expect(find.text('保存记录'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('修改和删除原公式后历史仍冻结原定义、输入与备注', (tester) async {
    final (formulas, records) = await _app(tester);
    String? clipboard;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final original = _kinetics();
    await formulas.upsert(original);
    await tester.pumpAndSettle();
    await _tap(tester, 'nav-categories');
    await _tap(tester, 'custom-tool-${customFormulaToolId(original.id)}');
    expect(_text(tester, 'custom-formula-result'), '86.283 %');
    await _tap(tester, 'save-memo-button');
    await _enter(tester, 'save-memo', '冻结备注');
    await _tapText(tester, '保存备注');
    await _tapText(tester, '保存记录');
    final savedId = records.rows.single.id;
    await _tap(tester, 'clear-memo-button');
    expect(records.rows.single.snapshot.memo, isNull);
    await _tap(tester, 'save-memo-button');
    await _enter(tester, 'save-memo', '冻结备注');
    await _tapText(tester, '保存备注');
    expect(records.rows.single.id, savedId);
    final snapshot = records.rows.single.snapshot;
    expect(snapshot.formulaId, 'custom_formula:cf_kinetics');
    expect(snapshot.formulaVersion, '1');
    expect(snapshot.results['value']!.value, closeTo(86.28349007157315, 1e-12));
    expect(snapshot.inputs['v2'], (raw: '0.45', unit: 'min⁻¹', basis: '速率 k'));
    expect(snapshot.memo, '冻结备注');
    expect(jsonDecode(snapshot.metadataJson!), {
      'type': 'custom_formula',
      'customFormulaId': original.id,
      'name': original.name,
      'description': original.description,
      'ast': original.ast.toJson(),
      'variables': original.variables.map((v) => v.toJson()).toList(),
      'resultLabel': original.resultLabel,
      'resultUnit': original.resultUnit,
      'defaultDecimalPlaces': 3,
      'exactDecimal': null,
    });

    await _tap(tester, 'custom-formula-edit');
    await _metadata(tester, '新版浮选动力学', '新版结果', unit: '%');
    await _tap(tester, 'formula-key-清空');
    await _tapText(tester, '清空');
    await _keys(tester, ['1']);
    await _tap(tester, 'formula-editor-save');
    expect(formulas.items.single.name, '新版浮选动力学');
    expect(_text(tester, 'custom-formula-result'), '1 %');
    await _assertFrozen(tester, original);
    expect(_key('custom-formula-edit'), findsOneWidget);

    await _tap(tester, 'nav-categories');
    await _tap(tester, 'custom-formula-menu-${original.id}');
    await _tapText(tester, '删除');
    await _tap(tester, 'custom-formula-confirm-delete');
    expect(formulas.items, isEmpty);
    await _assertFrozen(tester, original);
    expect(_key('custom-formula-edit'), findsNothing);
    expect(records.rows.single.snapshot.metadataJson, snapshot.metadataJson);
    expect(clipboard, contains('浮选一级动力学\n回收率\n86.283 %'));
    expect(clipboard, contains('备注：冻结备注'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('自定义公式搜索、收藏、复制副本、多选删除和切回 Ans', (tester) async {
    final (formulas, _) = await _app(tester, narrow: false);
    final formula = _kinetics();
    final toolId = customFormulaToolId(formula.id);
    await formulas.upsert(formula);
    await tester.pumpAndSettle();
    await _tap(tester, 'nav-calculator');
    for (final label in ['1', '0', '0', '÷', '3', '=']) {
      await _tap(tester, 'general-main-$label');
    }

    await _tap(tester, 'nav-home');
    await _enter(tester, 'home-tool-search', '浮选 min⁻¹ 回收率');
    await _tap(tester, 'home-search-favorite-$toolId');
    await _tap(tester, 'home-search-tool-$toolId');
    expect(_text(tester, 'custom-formula-result'), '86.283 %');
    await _tap(tester, 'switch-general-calculator');
    expect(_text(tester, 'general-expression'), '100 ÷ 3');
    for (final label in ['×', '3', '=']) {
      await _tap(tester, 'general-main-$label');
    }
    expect(_text(tester, 'general-result'), '100');

    await _tap(tester, 'nav-home');
    await _tapFinder(tester, find.byTooltip('清空搜索').hitTestable());
    expect(_key('favorites-tool-$toolId'), findsOneWidget);
    await _tap(tester, 'nav-categories');
    await _enter(tester, 'tool-search', '速率 回收率');
    expect(_key('search-tool-$toolId'), findsOneWidget);
    await _tapFinder(tester, find.byTooltip('清空搜索').hitTestable());
    await _tap(tester, 'custom-formula-menu-${formula.id}');
    await _tapText(tester, '复制副本');
    final copy = formulas.items.firstWhere((item) => item.id != formula.id);
    expect(copy.name, '浮选一级动力学（副本）');
    await _tap(tester, 'custom-formula-manage');
    await _tap(tester, 'custom-formula-select-${formula.id}');
    await _tap(tester, 'custom-formula-select-${copy.id}');
    await _tap(tester, 'custom-formula-delete-selected');
    await _tap(tester, 'custom-formula-confirm-delete');
    expect(formulas.items, isEmpty);
    await _tap(tester, 'nav-home');
    expect(_key('favorites-tool-$toolId'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('自定义公式跳转通用计算器支持往返并保留未保存输入，编辑器按键完整输入图4公式', (tester) async {
    final (formulas, _) = await _app(tester, narrow: false);
    final formula = _kinetics();
    await formulas.upsert(formula);
    await tester.pumpAndSettle();
    await _tap(tester, 'nav-categories');
    await _tap(tester, 'custom-tool-${customFormulaToolId(formula.id)}');
    await _enter(tester, 'custom-input-v1', '80');
    expect(_text(tester, 'custom-formula-result'), '74.624 %');

    await _tap(tester, 'switch-general-calculator');
    expect(_key('general-return-previous-tool'), findsOneWidget);
    expect(_text(tester, 'general-return-subtitle'), '返回：${formula.name}');
    await _tap(tester, 'general-return-previous-tool');
    expect(
      tester.widget<TextField>(_key('custom-input-v1')).controller!.text,
      '80',
    );
    expect(_text(tester, 'custom-formula-result'), '74.624 %');

    await _tap(tester, 'switch-general-calculator');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(_key('custom-input-v1')).controller!.text,
      '80',
    );

    await _tap(tester, 'nav-categories');
    await _tap(tester, 'create-custom-formula-category');
    await _keys(tester, [
      '分式',
      '1',
      '2',
      '3',
      '→',
      '4',
      '5',
      '6',
      '→',
      '×',
      '分式',
      '1',
      '2',
      '3',
      '→',
      '4',
      '5',
      '6',
      '→',
      '×',
      '1',
      '2',
      '3',
      '幂',
      '4',
      '5',
      '6',
      '→',
      '÷',
      '√x',
      '4',
    ]);
    await _tap(tester, 'formula-key-move-out');
    expect(_key('formula-cursor-caret'), findsOneWidget);
    final canvas = tester.widget<FormulaEditCanvas>(
      find.byType(FormulaEditCanvas),
    );
    final root = parseMathRow(canvas.document) as BinaryNode;
    expect(root.op, BinaryOp.div);
    expect(
      root.right.toJson(),
      FunctionCallNode(MathFunction.sqrt, const [
        NumberLiteralNode('4'),
      ]).toJson(),
    );

    // 清空后验证：分式前补充公式 + 给分式套 sin 后单独去壳保留分式
    await _tap(tester, 'formula-key-清空');
    await _tapText(tester, '清空');
    await _keys(tester, ['分式', '8', '5', '6', '→', '5', '8']);
    await _tap(tester, 'formula-tap-start');
    await _keys(tester, ['2', '+']);
    await _tap(tester, 'formula-tap-end');
    await _tap(tester, 'formula-key-函数');
    await _tap(tester, 'formula-key-sin');
    expect(find.text('去 sin'), findsOneWidget);
    await _tap(tester, 'formula-key-unwrap');
    expect(find.text('去 sin'), findsNothing);
    final afterUnwrap = parseMathRow(
      tester.widget<FormulaEditCanvas>(find.byType(FormulaEditCanvas)).document,
    );
    expect(evaluateExpression(afterUnwrap).value, closeTo(2 + 856 / 58, 1e-12));
    expect(tester.takeException(), isNull);
  });
}

Finder _key(String value) => find.byKey(ValueKey(value));
String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

Future<void> _tapFinder(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) =>
    _tapFinder(tester, _key(key));
Future<void> _tapText(WidgetTester tester, String label) =>
    _tapFinder(tester, find.text(label).last);

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.enterText(_key(key), text);
  await tester.pumpAndSettle();
}

Future<void> _keys(WidgetTester tester, List<String> keys) async {
  for (final key in keys) {
    await _tap(tester, 'formula-key-$key');
  }
}

Future<void> _metadata(
  WidgetTester tester,
  String name,
  String result, {
  String unit = '',
}) async {
  await _tap(tester, 'formula-editor-metadata');
  await _enter(tester, 'formula-field-name', name);
  await _enter(tester, 'formula-field-result-name', result);
  if (unit.isNotEmpty) await _enter(tester, 'formula-field-result-unit', unit);
  await _tap(tester, 'formula-editor-metadata');
}

Future<void> _variable(
  WidgetTester tester,
  String label,
  String unit,
  String value,
) async {
  await _tap(tester, 'formula-add-variable');
  await _enter(tester, 'formula-field-variable-label', label);
  if (unit.isNotEmpty) {
    await _enter(tester, 'formula-field-variable-unit', unit);
  }
  await _enter(tester, 'formula-field-variable-default', value);
  await _tap(tester, 'formula-variable-save');
}

Future<void> _createKinetics(WidgetTester tester) async {
  await _tap(tester, 'nav-calculator');
  await _tap(tester, 'create-custom-formula-calc');
  expect(find.byType(CustomFormulaEditorPage), findsOneWidget);
  await _metadata(tester, '浮选一级动力学', '回收率', unit: '%');
  await _variable(tester, '极限 ε∞', '%', '92.5');
  await _variable(tester, '速率 k', 'min⁻¹', '0.45');
  await _variable(tester, '时间 t', 'min', '6');
  await _tap(tester, 'formula-variable-v1');
  await _keys(tester, ['×', '(...)', '1', '−', '函数', 'exp', '+/-']);
  await _tap(tester, 'formula-variable-v2');
  await _keys(tester, ['×']);
  await _tap(tester, 'formula-variable-v3');
}

Future<void> _assertFrozen(
  WidgetTester tester,
  CustomFormulaSpec original,
) async {
  await _tap(tester, 'nav-history');
  await _tap(tester, 'nav-history');
  final tile = _key('history-detail-1');
  expect(
    find.descendant(of: tile, matching: find.text(original.name)),
    findsOneWidget,
  );
  expect(
    find.descendant(of: tile, matching: find.textContaining('速率 k = 0.45')),
    findsOneWidget,
  );
  expect(
    find.descendant(of: tile, matching: find.text('回收率：86.283 %')),
    findsOneWidget,
  );
  await _tap(tester, 'history-detail-1');
  expect(find.text('原公式已更新或已删除，当前展示历史快照版本'), findsOneWidget);
  final frozen = tester.widget<FormulaMathCanvas>(
    _key('history-frozen-formula'),
  );
  expect(frozen.root.toJson(), original.ast.toJson());
  expect(frozen.onSelect, isNull);
  expect(find.textContaining('cf_kinetics'), findsNothing);
  await _tapText(tester, '复制结果');
  await _tap(tester, 'history-detail-reuse');
  expect(_text(tester, 'custom-formula-result'), '86.283 %');
  expect(
    tester.widget<TextField>(_key('custom-input-v1')).controller!.text,
    '92.5',
  );
  expect(find.text('冻结备注'), findsOneWidget);
}

CustomFormulaSpec _kinetics() {
  final now = DateTime.now();
  return CustomFormulaSpec(
    id: 'cf_kinetics',
    name: '浮选一级动力学',
    description: '浮选试验模型',
    ast: BinaryNode(
      BinaryOp.mul,
      const VariableRefNode('v1'),
      GroupNode(
        BinaryNode(
          BinaryOp.sub,
          const NumberLiteralNode('1'),
          FunctionCallNode(MathFunction.exp, const [
            UnaryNode(
              UnaryOp.negate,
              BinaryNode(
                BinaryOp.mul,
                VariableRefNode('v2'),
                VariableRefNode('v3'),
              ),
            ),
          ]),
        ),
      ),
    ),
    variables: const [
      CustomFormulaVariable(
        varId: 'v1',
        label: '极限 ε∞',
        unit: '%',
        defaultValue: '92.5',
      ),
      CustomFormulaVariable(
        varId: 'v2',
        label: '速率 k',
        unit: 'min⁻¹',
        defaultValue: '0.45',
      ),
      CustomFormulaVariable(
        varId: 'v3',
        label: '时间 t',
        unit: 'min',
        defaultValue: '6',
      ),
    ],
    resultLabel: '回收率',
    resultUnit: '%',
    createdAt: now,
    updatedAt: now,
  );
}

Future<(MemoryCustomFormulaRepository, _PrecisionRecords)> _app(
  WidgetTester tester, {
  bool narrow = true,
}) async {
  if (narrow) {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  } else {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.5;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }
  addTearDown(tester.view.resetViewInsets);
  final formulas = MemoryCustomFormulaRepository();
  final records = _PrecisionRecords();
  final container = ProviderContainer(
    overrides: [
      recordRepositoryProvider.overrideWithValue(records),
      customFormulaRepositoryProvider.overrideWithValue(formulas),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await Future.wait([records.close(), formulas.close()]);
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MiningAssistant(),
    ),
  );
  await tester.pumpAndSettle();
  return (formulas, records);
}

class _PrecisionRecords extends MemoryCalculationRecords
    implements CalculatorPrecisionRepository {
  final places = <String, int>{};

  @override
  Future<Map<String, int>> readDecimalPlaces() async => Map.of(places);

  @override
  Future<void> writeDecimalPlaces(
    String calculatorId,
    int decimalPlaces,
  ) async {
    places[calculatorId] = decimalPlaces;
  }
}
