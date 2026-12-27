import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/presentation/custom_formula_editor_page.dart';
import 'package:mining_assistant/presentation/general_calculator_page.dart';
import 'package:mining_core/mining_core.dart';

import 'support/memory_calculation_records.dart';

MemoryCalculationRecords _records() {
  final records = MemoryCalculationRecords();
  addTearDown(records.close);
  return records;
}

Finder _key(String s) => find.byKey(ValueKey(s));
void _desktop(WidgetTester t) {
  t.view.physicalSize = const Size(1600, 2200);
  t.view.devicePixelRatio = 1;
  addTearDown(() {
    t.view.resetPhysicalSize();
    t.view.resetDevicePixelRatio();
  });
}

void main() {
  testWidgets('desktop tape must replay its own Ans', (t) async {
    _desktop(t);
    final container = ProviderContainer(
      overrides: [recordRepositoryProvider.overrideWithValue(_records())],
    );
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: GeneralCalculatorPage()),
      ),
    );
    final store = container.read(generalCalculatorProvider.notifier);
    store.enter('2');
    store.confirm();
    store.enter('+');
    store.enter('3');
    store.confirm();
    await t.pumpAndSettle();
    final entry = container
        .read(generalCalculatorProvider)
        .sessionHistory
        .first;
    await t.tap(_key('general-tape-0'));
    await t.pumpAndSettle();
    final now = container.read(generalCalculatorProvider).calculation?.display;

    expect(now, entry.result);
    expect(now, '5');
    expect(t.widget<Text>(_key('general-last-equation')).data, '本式引用 2');
    store.reset();
    for (final key in ['1', '÷', '3']) {
      store.enter(key);
    }
    store.confirm();
    store.enter('×');
    store.enter('3');
    store.confirm();
    store.reset();
    await t.pumpAndSettle();
    await t.tap(_key('general-tape-0'));
    await t.pumpAndSettle();
    final recalled = container.read(generalCalculatorProvider).calculation!;
    expect(recalled.value.exactDecimal, '1');
    expect(recalled.referencedAns?.exact, isNotNull);
  });
  testWidgets('resizing 1200 to 800 retains unsaved form values in real app', (
    t,
  ) async {
    _desktop(t);
    t.view.physicalSize = const Size(1200, 1000);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          recordRepositoryProvider.overrideWithValue(_records()),
          customFormulasProvider.overrideWith((ref) => Stream.value(const [])),
        ],
        child: const MiningAssistant(),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(_key('home-tool-search'), '批次试验');
    await t.pumpAndSettle();
    await t.tap(_key('home-search-tool-batch_test_balance'));
    await t.pumpAndSettle();
    await t.enterText(_key('number-batchMass1'), '125.40');
    await t.pumpAndSettle();
    String raw() =>
        t.widget<TextField>(_key('number-batchMass1')).controller!.text;
    expect(raw(), '125.40');
    t.view.physicalSize = const Size(800, 1000);
    await t.pumpAndSettle();

    expect(raw(), '125.40');
    await t.enterText(_key('number-batchMass1'), '99.70');
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(1200, 1000);
    await t.pumpAndSettle();
    expect(raw(), '99.70');
    await t.tap(find.text('通用'));
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(839, 1000);
    await t.pumpAndSettle();
    await t.tap(_key('general-return-previous-tool'));
    await t.pumpAndSettle();
    expect(raw(), '99.70');
  });
  testWidgets('hardware keys inside preview inputs leave the AST alone', (
    t,
  ) async {
    _desktop(t);
    final formula = CustomFormulaSpec(
      id: 'cf_keyboard',
      name: '双倍',
      description: '',
      ast: const BinaryNode(
        BinaryOp.mul,
        VariableRefNode('a'),
        NumberLiteralNode('2'),
      ),
      variables: const [
        CustomFormulaVariable(
          varId: 'a',
          label: '质量',
          unit: 'kg',
          defaultValue: '4',
        ),
      ],
      resultLabel: '结果',
      resultUnit: 'kg',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [recordRepositoryProvider.overrideWithValue(_records())],
        child: MaterialApp(home: CustomFormulaEditorPage(formula: formula)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(_key('custom-input-a'));
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.digit7, character: '7');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    await t.enterText(_key('custom-input-a'), '17');
    await t.pumpAndSettle();
    expect(t.widget<Text>(_key('formula-preview-result')).data, '34 kg');
  });
  testWidgets('typing in editor name must not modify formula', (t) async {
    _desktop(t);
    await t.pumpWidget(
      ProviderScope(
        overrides: [recordRepositoryProvider.overrideWithValue(_records())],
        child: const MaterialApp(home: CustomFormulaEditorPage()),
      ),
    );
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.digit2);
    await t.pumpAndSettle();
    await t.tap(_key('formula-editor-metadata'));
    await t.pumpAndSettle();
    for (final field in ['name', 'description', 'result-name', 'result-unit']) {
      await t.tap(_key('formula-field-$field'));
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.digit7, character: '7');
      await t.pumpAndSettle();
      expect(t.widget<Text>(_key('formula-preview-result')).data, '2');
      await t.sendKeyEvent(LogicalKeyboardKey.backspace);
      await t.pumpAndSettle();
      expect(t.widget<Text>(_key('formula-preview-result')).data, '2');
    }
    await t.tap(_key('formula-canvas-area'));
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.numpad7);
    await t.pumpAndSettle();
    expect(t.widget<Text>(_key('formula-preview-result')).data, '27');
  });
}
