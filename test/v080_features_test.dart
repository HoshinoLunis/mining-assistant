import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/batch_balance_snapshot.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/presentation/batch_comparison_page.dart';
import 'package:mining_assistant/presentation/calculator_catalog.dart';
import 'package:mining_assistant/presentation/calculator_form_input.dart';
import 'package:mining_assistant/presentation/calculator_page.dart';
import 'package:mining_assistant/presentation/custom_formula_editor_page.dart';
import 'package:mining_assistant/presentation/custom_formula_runner_page.dart';
import 'package:mining_assistant/presentation/formula_editor_state.dart';
import 'package:mining_assistant/presentation/general_calculator_page.dart';
import 'package:mining_assistant/presentation/history_page.dart';
import 'package:mining_core/mining_core.dart';

class _MemoryRecordRepo implements RecordRepository {
  _MemoryRecordRepo([List<SavedCalculation> initial = const []])
    : _items = List.of(initial);

  final List<SavedCalculation> _items;

  @override
  Future<int> append(CalculationSnapshot snapshot) async {
    final id = _items.length + 1;
    _items.insert(0, (id: id, snapshot: snapshot));
    return id;
  }

  @override
  Future<void> deleteById(int id) async =>
      _items.removeWhere((item) => item.id == id);

  @override
  Future<List<SavedCalculation>> readAll() async => List.of(_items);

  @override
  Future<void> updateMemo(int id, String? memo) async {}

  @override
  Stream<List<SavedCalculation>> watchAll() => Stream.value(List.of(_items));

  @override
  Stream<int> watchCount() => Stream.value(_items.length);
}

Widget _wrap(Widget home, {RecordRepository? records}) => ProviderScope(
  overrides: [
    // Layout and keyboard tests must not open the user's application database.
    recordRepositoryProvider.overrideWithValue(records ?? _MemoryRecordRepo()),
  ],
  child: MaterialApp(home: home),
);

void main() {
  test(
    'g/t whitelist restricts grade unit away from non-grade massFraction',
    () {
      expect(
        calculatorUnits(QuantityKind.massFraction),
        isNot(contains(MiningUnit.gradeGramsPerTonne)),
      );
      expect(
        calculatorUnits(
          QuantityKind.massFraction,
          includeGradeGramsPerTonne: true,
        ),
        contains(MiningUnit.gradeGramsPerTonne),
      );
    },
  );

  testWidgets(
    'batch calculator supports narrow dual view and wide split view',
    (tester) async {
      final calc = calculatorForId('batch_test_balance')!;
      // Narrow viewport -> segmented toggle.
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_wrap(CalculatorPage(calc)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('batch-view-toggle')), findsOneWidget);

      await tester.tap(find.text('汇总表'));
      await tester.pumpAndSettle();
      expect(find.textContaining('录入产品干重和品位后'), findsOneWidget);

      // Wide viewport -> side-by-side form + live table without toggle.
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('batch-view-toggle')), findsNothing);
      expect(find.text('添加组分'), findsOneWidget);
    },
  );

  testWidgets(
    'contained_component_mass allows blank optional component label',
    (tester) async {
      final calc = calculatorForId('contained_component_mass')!;
      await tester.pumpWidget(_wrap(CalculatorPage(calc)));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('number-drySampleMass')),
        '100',
      );
      await tester.enterText(find.byKey(const ValueKey('number-grade')), '2');
      await tester.pumpAndSettle();
      expect(find.text('2 kg'), findsWidgets);
    },
  );

  test('decodeBatchBalanceReport reconstructs legacy v1 snapshots', () {
    final v1Snapshot = CalculationSnapshot(
      formulaId: 'batch_test_balance',
      formulaVersion: '1',
      calculatedAt: DateTime(2026, 12, 1),
      inputs: const {
        'mainComponent': (raw: 'S', unit: '', basis: ''),
        'subComponent': (raw: 'Zn', unit: '', basis: ''),
        'batchName1': (raw: '粗Ⅰk', unit: '', basis: ''),
        'batchMass1': (raw: '150', unit: 'g', basis: '干基'),
        'batchMainGrade1': (raw: '44', unit: '%', basis: 'S'),
        'batchSubGrade1': (raw: '0.12', unit: '%', basis: 'Zn'),
        'batchSelected1': (raw: '是', unit: '', basis: ''),
        'batchName2': (raw: '尾矿', unit: '', basis: ''),
        'batchMass2': (raw: '250', unit: 'g', basis: '干基'),
        'batchMainGrade2': (raw: '13.6', unit: '%', basis: 'S'),
        'batchSubGrade2': (raw: '0.304', unit: '%', basis: 'Zn'),
        'batchSelected2': (raw: '否', unit: '', basis: ''),
      },
      results: const {'精矿产率': (value: 37.5, unit: '%', basis: '全部产品合计干重')},
    );
    final decoded = decodeBatchBalanceReport(v1Snapshot);
    expect(decoded, isNotNull);
    expect(decoded!.components, hasLength(2));
    expect(decoded.productRows, hasLength(2));
    expect(decoded.concentrateRow!.yieldPercent, 37.5);
  });

  testWidgets(
    'history separates regular and batch tabs with cross-tab search hint',
    (tester) async {
      final batchReport = calculateBatchTestBalanceV2(
        components: const [BatchComponentSpec(id: 'c1', name: 'Au')],
        products: [
          (
            name: '精矿',
            role: BatchProductRole.concentrate,
            mass: Measurement(50, MiningUnit.gram, basis: dryMassBasis),
            grades: {'c1': Measurement(100, MiningUnit.gradeGramsPerTonne)},
          ),
          (
            name: '尾矿',
            role: BatchProductRole.tailings,
            mass: Measurement(50, MiningUnit.gram, basis: dryMassBasis),
            grades: {'c1': Measurement(20, MiningUnit.gradeGramsPerTonne)},
          ),
        ],
      );
      final repo = _MemoryRecordRepo([
        (
          id: 1,
          snapshot: CalculationSnapshot(
            formulaId: 'dry_mass_yield',
            formulaVersion: '1',
            calculatedAt: DateTime(2026, 12, 26, 9, 0),
            inputs: const {
              'feed': (raw: '100', unit: 'kg', basis: '干基'),
              'product': (raw: '25', unit: 'kg', basis: '干基'),
            },
            results: const {'value': (value: 25, unit: '%', basis: '干给矿质量')},
            memo: '常规关键词X',
          ),
        ),
        (
          id: 2,
          snapshot: CalculationSnapshot(
            formulaId: 'batch_test_balance',
            formulaVersion: '2',
            calculatedAt: DateTime(2026, 12, 26, 10, 0),
            inputs: const {'batchCompCount': (raw: '1', unit: '', basis: '')},
            results: const {'精矿产率': (value: 50, unit: '%', basis: '全部产品合计干重')},
            memo: '批次金矿关键词X',
            metadataJson: encodeBatchBalanceMetadata(batchReport),
          ),
        ),
      ]);

      await tester.pumpWidget(_wrap(const HistoryPage(), records: repo));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('history-tab-selector')),
        findsOneWidget,
      );
      // Regular tab only shows dry_mass_yield.
      expect(find.text('常规关键词X'), findsOneWidget);
      expect(find.text('批次金矿关键词X'), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('history-search')),
        '关键词X',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('history-cross-tab-hint')),
        findsOneWidget,
      );
      expect(find.textContaining('批次试验'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('history-cross-tab-hint')));
      await tester.pumpAndSettle();
      expect(find.text('批次金矿关键词X'), findsOneWidget);
    },
  );

  testWidgets('BatchComparisonPage computes measured feed grade errors live', (
    tester,
  ) async {
    SavedCalculation makeBatch(int id, double concAu, double tailAu) {
      final report = calculateBatchTestBalanceV2(
        components: const [BatchComponentSpec(id: 'c1', name: 'Au')],
        products: [
          (
            name: '精矿',
            role: BatchProductRole.concentrate,
            mass: Measurement(50, MiningUnit.gram, basis: dryMassBasis),
            grades: {'c1': Measurement(concAu, MiningUnit.gradeGramsPerTonne)},
          ),
          (
            name: '尾矿',
            role: BatchProductRole.tailings,
            mass: Measurement(50, MiningUnit.gram, basis: dryMassBasis),
            grades: {'c1': Measurement(tailAu, MiningUnit.gradeGramsPerTonne)},
          ),
        ],
      );
      return (
        id: id,
        snapshot: CalculationSnapshot(
          formulaId: 'batch_test_balance',
          formulaVersion: '2',
          calculatedAt: DateTime(2026, 12, 26, id),
          inputs: const {'batchCompCount': (raw: '1', unit: '', basis: '')},
          results: const {'精矿产率': (value: 50, unit: '%', basis: '全部产品合计干重')},
          memo: '批次$id',
          metadataJson: encodeBatchBalanceMetadata(report),
        ),
      );
    }

    await tester.pumpWidget(
      _wrap(
        BatchComparisonPage(
          records: [makeBatch(1, 100, 20), makeBatch(2, 120, 40)],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('compare-measured-au')),
      '50',
    );
    await tester.pumpAndSettle();
    // Batch 1 feed = 60 g/t -> abs +10, rel +20%; Batch 2 feed = 80 -> abs +30, rel +60%.
    expect(find.text('+10'), findsOneWidget);
    expect(find.text('+20 %'), findsOneWidget);
    expect(find.text('+30'), findsOneWidget);
    expect(find.text('+60 %'), findsOneWidget);
  });

  test(
    'FormulaEditorState supports redo, deleteForward, vertical move and tab',
    () {
      final state = FormulaEditorState();
      state.digit('2');
      state.binary(BinaryOp.fraction);
      state.digit('3');
      // Cursor is at end of denominator.
      expect(state.cursor.rowPath.single.slotIndex, 1);

      // Up moves to numerator.
      state.moveVertical(up: true);
      expect(state.cursor.rowPath.single.slotIndex, 0);

      // Undo/Redo round-trip.
      state.digit('5');
      expect(state.canUndo, isTrue);
      state.undo();
      expect(state.canRedo, isTrue);
      expect(
        (state.document.items.single as FractionItem).numerator.items,
        hasLength(1),
      );
      state.redo();
      expect(
        (state.document.items.single as FractionItem).numerator.items,
        hasLength(2),
      );

      // Delete forward at start removes first digit.
      state.moveToBoundary(end: false);
      state.deleteForward();
      expect(
        (state.document.items.single as FractionItem).numerator.items,
        hasLength(1),
      );

      // Tab switches numerator -> denominator.
      state.moveTab(reverse: false);
      expect(state.cursor.rowPath.single.slotIndex, 1);
    },
  );

  testWidgets(
    'formula editor wide layout shows top toolbar, live preview and slash fraction',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_wrap(const CustomFormulaEditorPage()));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('formula-desktop-toolbar')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('formula-desktop-preview-pane')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('formula-editor-redo')), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
      await tester.pumpAndSettle();
      // 2 / 4 = 0.5 live preview!
      expect(
        find.byKey(const ValueKey('formula-preview-result')),
        findsOneWidget,
      );
      expect(find.text('0.5'), findsOneWidget);
    },
  );

  testWidgets('general calculator accepts physical keyboard input', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const GeneralCalculatorPage()));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
    await tester.sendKeyEvent(LogicalKeyboardKey.minus);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('5'), findsWidgets);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('general-expression')), findsOneWidget);
  });

  testWidgets(
    'MiningAssistant switches between NavigationBar and NavigationRail',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recordRepositoryProvider.overrideWithValue(_MemoryRecordRepo()),
            customFormulasProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: const MiningAssistant(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('desktop-nav-rail')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('start-desktop-dashboard')),
        findsOneWidget,
      );

      // Ctrl+2 switches to general calculator wide split with permanent science keys.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('general-desktop-split')),
        findsOneWidget,
      );
      // Directly type numpad/science shortcuts without clicking inside calculator.
      await tester.sendKeyEvent(LogicalKeyboardKey.numpad3);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpad4);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('general-tape-0')), findsOneWidget);
      expect(find.text('= 7'), findsOneWidget);

      // F9 toggles sign on Ans, s inserts sin(.
      await tester.sendKeyEvent(LogicalKeyboardKey.f9);
      await tester.pumpAndSettle();
      expect(find.text('− Ans'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pumpAndSettle();
      expect(find.text('sin('), findsOneWidget);

      // Ctrl+3 switches to category Master-Detail split and switches category without pushing.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('category-desktop-split')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('category-auxiliary')));
      await tester.pumpAndSettle();
      expect(find.text('通用科学计算、物理量单位换算与定义手册。'), findsOneWidget);
    },
  );

  testWidgets(
    'formula editor retains keyboard focus after toolbar and canvas clicks',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_wrap(const CustomFormulaEditorPage()));
      await tester.pumpAndSettle();

      // Click toolbar fraction button, then immediately type digits via hardware keys.
      await tester.tap(find.byKey(const ValueKey('formula-key-分式')));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit6);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpad2);
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);

      // Click canvas area and keep typing with Ctrl+Z / Ctrl+Y.
      await tester.tap(find.byKey(const ValueKey('formula-canvas-area')));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('补全公式占位框后，在此实时试算。'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
    },
  );

  testWidgets('standard calculator and custom formula runner split wide view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final calc = calculatorForId('contained_component_mass')!;
    await tester.pumpWidget(_wrap(CalculatorPage(calc)));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('calculator-desktop-split')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('number-drySampleMass')),
      '100',
    );
    await tester.enterText(find.byKey(const ValueKey('number-grade')), '2');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('desktop-live-steps')), findsOneWidget);
    expect(find.text('2 kg'), findsOneWidget);

    final formula = CustomFormulaSpec(
      id: 'cf_wide_test',
      name: '宽屏测试公式',
      description: '用于验证左右分栏',
      ast: const BinaryNode(
        BinaryOp.mul,
        VariableRefNode('a'),
        NumberLiteralNode('2'),
      ),
      variables: const [
        CustomFormulaVariable(
          varId: 'a',
          label: '系数',
          unit: 'kg',
          defaultValue: '5',
        ),
      ],
      resultLabel: '结果值',
      resultUnit: 'kg',
      createdAt: DateTime.utc(2026, 12, 26),
      updatedAt: DateTime.utc(2026, 12, 26),
    );
    await tester.pumpWidget(_wrap(CustomFormulaRunnerPage(formula)));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('custom-formula-desktop-split')),
      findsOneWidget,
    );
    expect(find.text('10 kg'), findsOneWidget);
    expect(find.text('实时计算推导'), findsOneWidget);
  });

  testWidgets('history page wide layout shows permanent detail pane', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final records = _MemoryRecordRepo([
      (
        id: 1,
        snapshot: CalculationSnapshot(
          formulaId: 'dry_mass_yield',
          formulaVersion: '1',
          calculatedAt: DateTime.utc(2026, 12, 26, 10),
          inputs: {
            'feedMass': (raw: '100', unit: 'kg', basis: '干基'),
            'productMass': (raw: '25', unit: 'kg', basis: '干基'),
          },
          results: {'yield': (value: 25, unit: '%', basis: '')},
          memo: '第一条记录备注',
        ),
      ),
      (
        id: 2,
        snapshot: CalculationSnapshot(
          formulaId: 'dry_mass_yield',
          formulaVersion: '1',
          calculatedAt: DateTime.utc(2026, 12, 26, 11),
          inputs: {
            'feedMass': (raw: '200', unit: 'kg', basis: '干基'),
            'productMass': (raw: '60', unit: 'kg', basis: '干基'),
          },
          results: {'yield': (value: 30, unit: '%', basis: '')},
          memo: '第二条记录备注',
        ),
      ),
    ]);

    await tester.pumpWidget(_wrap(const HistoryPage(), records: records));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('history-desktop-split')), findsOneWidget);
    expect(find.text('试验备注：第一条记录备注'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('history-detail-2')));
    await tester.pumpAndSettle();
    expect(find.text('试验备注：第二条记录备注'), findsOneWidget);
  });

  test(
    'general calculator store pasteExpression normalizes fullwidth text',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final store = container.read(generalCalculatorProvider.notifier);
      expect(store.pasteExpression('（1,000＋200）÷ 4。0'), isTrue);
      expect(
        container.read(generalCalculatorProvider).calculation?.display,
        '300',
      );
    },
  );

  testWidgets(
    'desktop general calculator aligns 5 keypad rows and scales keys with window size',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_wrap(const GeneralCalculatorPage()));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('general-desktop-split')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('general-tools-Ans')), findsOneWidget);
      expect(find.byKey(const ValueKey('general-science-Ans')), findsNothing);
      expect(find.byKey(const ValueKey('general-science-(')), findsNothing);
      expect(find.byKey(const ValueKey('general-science-)')), findsNothing);

      void expectRowAligned(String leftKey, String rightKey) {
        final left = tester.getRect(find.byKey(ValueKey(leftKey)));
        final right = tester.getRect(find.byKey(ValueKey(rightKey)));
        expect((left.top - right.top).abs(), lessThan(0.5));
        expect((left.bottom - right.bottom).abs(), lessThan(0.5));
      }

      expectRowAligned('general-tools-AC', 'general-main-C');
      expectRowAligned('general-science-sin', 'general-main-7');
      expectRowAligned('general-science-abs', 'general-main-=');

      final smallMain = tester.getSize(
        find.byKey(const ValueKey('general-main-7')),
      );
      final smallScience = tester.getSize(
        find.byKey(const ValueKey('general-science-sin')),
      );

      tester.view.physicalSize = const Size(1600, 1000);
      await tester.pumpAndSettle();

      expectRowAligned('general-tools-AC', 'general-main-C');
      expectRowAligned('general-science-sin', 'general-main-7');
      expectRowAligned('general-science-abs', 'general-main-=');

      final largeMain = tester.getSize(
        find.byKey(const ValueKey('general-main-7')),
      );
      final largeScience = tester.getSize(
        find.byKey(const ValueKey('general-science-sin')),
      );

      expect(largeMain.width, greaterThan(smallMain.width));
      expect(largeMain.height, greaterThan(smallMain.height));
      expect(largeScience.width, greaterThan(smallScience.width));
      expect(largeScience.height, greaterThan(smallScience.height));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'desktop start dashboard renders wide quick category tiles without truncating reagent title',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recordRepositoryProvider.overrideWithValue(_MemoryRecordRepo()),
            customFormulasProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: const MiningAssistant(),
        ),
      );
      await tester.pumpAndSettle();

      final metrics = tester.getRect(
        find.byKey(const ValueKey('home-category-metrics')),
      );
      final reagents = tester.getRect(
        find.byKey(const ValueKey('home-category-reagents')),
      );
      final slurry = tester.getRect(
        find.byKey(const ValueKey('home-category-slurry')),
      );
      final particleSize = tester.getRect(
        find.byKey(const ValueKey('home-category-particle')),
      );

      expect((metrics.top - reagents.top).abs(), lessThan(0.5));
      expect((slurry.top - particleSize.top).abs(), lessThan(0.5));
      expect(slurry.top, greaterThan(metrics.bottom));
      expect(metrics.width, greaterThan(260));
      expect(reagents.width, greaterThan(260));
      expect(slurry.width, greaterThan(260));
      expect(particleSize.width, greaterThan(260));

      final reagentTitle = find.descendant(
        of: find.byKey(const ValueKey('home-category-reagents')),
        matching: find.text('药剂配制与用量'),
      );
      expect(reagentTitle, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(reagentTitle);
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
