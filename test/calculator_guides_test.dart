import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/presentation/calculator_catalog.dart';
import 'package:mining_assistant/presentation/calculator_guides.dart';
import 'package:mining_assistant/presentation/calculator_page.dart';
import 'package:mining_core/mining_core.dart';

const _exampleResults = <String, List<String>>{
  'dry_mass_yield': ['25 %'],
  'component_grade': ['2 %'],
  'contained_component_mass': ['2 kg'],
  'metal_recovery': ['62.5 %'],
  'product_recovery': ['62.5 %'],
  'weighted_grade': ['6 %', '10 kg', '0.6 kg'],
  'batch_test_balance': [
    '50 %',
    '400 g',
    '200 g',
    '200 g',
    '43 %',
    '25 %',
    '7 %',
    '86 g',
    '100 g',
    '86 %',
    '0.13 %',
    '0.235 %',
    '0.34 %',
    '27.66 %',
    '44.681 %',
    '1.72',
  ],
  'three_grade': ['25 %', '62.5 %', '2.5'],
  'yield_grade_recovery': ['36 %', '2.167'],
  'net_mass': ['28.3 g'],
  'moisture_from_wet_dry': ['8 %', '8 g'],
  'dry_mass_from_moisture': ['92 kg'],
  'reagent_mass_from_volume': ['1.5 g'],
  'final_volume_from_mass': ['50 mL'],
  'mass_volume_percent': ['3 % (m/V)'],
  'reagent_mass_from_fraction': ['1000 g'],
  'reagent_consumption': ['1000 g'],
  'dosage_from_volume': ['100 g/t'],
  'volume_from_dosage': ['4000 mL'],
  'slurry_solids_fraction': ['60 %'],
  'slurry_density': ['2000 kg/m³'],
  'slurry_density_flask': ['50 %', '1500 kg/m³', '750 kg/m³', '1'],
  'solids_mass_concentration': ['1200 kg/m³'],
  'solids_fraction_from_concentration': ['60 %'],
  'slurry_water_adjustment': ['40 kg', '20 kg'],
  'slurry_pulp_properties': ['1125 g', '675 g', '1.5'],
  'slurry_mixing': ['50 %', '100 kg', '100 kg', '200 kg', '1'],
  'single_sieve_fineness': ['76 %', '24 %', '152 g'],
  'rapid_sieve_fineness': ['75 %', '25 %'],
  'particle_size_d80': ['74 μm', '200 目'],
  'unit_conversion': ['100 μm'],
};

void main() {
  test('each catalog tool has usage, inputs and expected results', () {
    final ids = [
      for (final calculators in calculatorGroups.values)
        for (final calculator in calculators) calculator.id,
      conversionCalculator.id,
      'general_calculator',
      'unit_handbook',
    ];
    expect(calculatorGuides.keys, unorderedEquals(ids));
    expect(
      _exampleResults.keys,
      unorderedEquals(
        ids.where((id) => id != 'unit_handbook' && id != 'general_calculator'),
      ),
    );
    expect(calculatorGuides['general_calculator']!.example, isNull);
    expect(calculatorGuides['unit_handbook']!.example, isNull);
    for (final guide in calculatorGuides.values) {
      expect(guide.description, isNotEmpty);
      expect(guide.inputs, isNotEmpty);
      expect(guide.result, isNotEmpty);
    }
  });

  for (final MapEntry(key: id, value: expectedResults)
      in _exampleResults.entries) {
    testWidgets(
      '$id example fills, collapses and live-calculates expected results',
      (tester) async {
        final (container, records) = await _open(tester, id);
        if (id == 'batch_test_balance') {
          await tester.scrollUntilVisible(
            find.text('算例／用法'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
        }
        await _tap(tester, '算例／用法');
        if (id == 'batch_test_balance') {
          final scrollView = find.byType(CustomScrollView).first;
          for (var i = 0; i < 6; i++) {
            final fill = find.text('带入算例');
            if (fill.evaluate().isNotEmpty &&
                tester.getCenter(fill.last).dy < 580) {
              break;
            }
            await tester.drag(scrollView, const Offset(0, -300));
            await tester.pumpAndSettle();
          }
        }
        await _tapFinder(tester, find.text('带入算例').last);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('预期结果'), findsNothing);
        expect(find.text('已带入算例并实时算出结果'), findsOneWidget);
        if (id == 'batch_test_balance') {
          await _tap(tester, '汇总表');
          expect(find.text('精矿合计'), findsOneWidget);
          expect(find.textContaining('44.681'), findsWidgets);
          await _tap(tester, '录入');
        } else {
          for (final expected in expectedResults.toSet()) {
            expect(
              _result(expected),
              findsNWidgets(
                expectedResults.where((value) => value == expected).length,
              ),
            );
          }
        }
        expect(container.read(toolActivityProvider).ranked, [
          (id: id, count: 1),
        ]);

        if (id == 'batch_test_balance') {
          await tester.scrollUntilVisible(
            find.text('算例／用法'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
        }
        await _tap(tester, '算例／用法');
        if (id == 'batch_test_balance') {
          final scrollView = find.byType(CustomScrollView).first;
          for (var i = 0; i < 6; i++) {
            final fill = find.text('带入算例');
            if (fill.evaluate().isNotEmpty &&
                tester.getCenter(fill.last).dy < 580) {
              break;
            }
            await tester.drag(scrollView, const Offset(0, -300));
            await tester.pumpAndSettle();
          }
        }
        await _tapFinder(tester, find.text('带入算例').last);
        expect(find.byType(AlertDialog), findsOneWidget);
        await _tap(tester, '保留当前输入');
        expect(find.text('预期结果'), findsOneWidget);
        await _tapFinder(tester, find.text('带入算例').last);
        await _tap(tester, '覆盖并带入');
        expect(find.text('预期结果'), findsNothing);
        await _tap(tester, '保存记录');
        expect(
          records.rows.single.snapshot.results.length,
          expectedResults.length,
        );
        final example = calculatorGuides[id]!.example!;
        final saved = records.rows.single.snapshot.inputs;
        for (final entry in example.entries) {
          expect(saved[entry.key], entry.value, reason: entry.key);
        }
        expect(container.read(toolActivityProvider).ranked, [
          (id: id, count: 1),
        ]);
      },
    );
  }

  testWidgets(
    'grade example live-calculates, shows steps sheet and confirms overwrite',
    (tester) async {
      final (container, records) = await _open(tester, 'component_grade');
      expect(container.read(toolActivityProvider).ranked, isEmpty);
      expect(find.text('输入参数后实时显示计算结果'), findsOneWidget);
      await _tap(tester, '算例／用法');
      expect(find.text('填写示例'), findsOneWidget);
      expect(find.text('干基品位 2%'), findsOneWidget);
      await _write(tester, 'number-componentMass', '3');
      await _tapFinder(tester, find.text('带入算例').last);
      expect(find.text('带入算例将覆盖当前输入。'), findsOneWidget);
      await _tap(tester, '保留当前输入');
      expect(_fieldText(tester, 'number-componentMass'), '3');
      await _tapFinder(tester, find.text('带入算例').last);
      await _tap(tester, '覆盖并带入');
      expect(_fieldText(tester, 'number-drySampleMass'), '100');
      expect(_fieldText(tester, 'number-componentMass'), '2');
      expect(_result('2 %'), findsOneWidget);
      expect(find.text('分母为干样总质量'), findsOneWidget);
      expect(records.rows, isEmpty);

      await _tapFinder(tester, find.byKey(const ValueKey('show-steps-sheet')));
      expect(find.text('计算推导过程'), findsOneWidget);
      expect(find.textContaining('干基品位 ='), findsOneWidget);
      await _tap(tester, '关闭');
      expect(find.text('计算推导过程'), findsNothing);

      final precision = find.byTooltip('显示小数位数');
      await tester.ensureVisible(precision);
      await tester.tap(precision);
      await tester.pumpAndSettle();
      expect(find.text('0 位小数'), findsOneWidget);
      expect(find.text('6 位小数'), findsOneWidget);
      await _tap(tester, '6 位小数');
      await _tap(tester, '保存记录');
      expect(records.rows.single.snapshot.results['value'], _value(2, '%'));

      await _tap(tester, '添加组分名称');
      await _write(tester, 'basis-componentMass', 'Cu');
      expect(find.text('Cu 干基品位'), findsOneWidget);
      expect(_result('2 %'), findsOneWidget);
      await _write(tester, 'number-componentMass', ' 2.000 ');
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('结果基准：Cu'), findsOneWidget);
      expect(container.read(toolActivityProvider).ranked, [
        (id: 'component_grade', count: 1),
      ]);
      await _write(tester, 'number-componentMass', '4');
      await tester.pump(const Duration(milliseconds: 600));
      await _write(tester, 'number-componentMass', '2');
      await tester.pump(const Duration(milliseconds: 600));
      expect(container.read(toolActivityProvider).ranked, [
        (id: 'component_grade', count: 3),
      ]);
    },
  );

  testWidgets('D80 example fills both mesh rows and live-calculates', (
    tester,
  ) async {
    final (container, records) = await _open(tester, d80Calculator.id);
    await _tap(tester, '算例／用法');
    await _write(tester, 'number-passing1', '40');
    await _tapFinder(tester, find.text('带入算例').last);
    expect(find.text('带入算例将覆盖当前目标筛下率和筛分行。'), findsOneWidget);
    await _tap(tester, '保留当前输入');
    expect(_fieldText(tester, 'number-passing1'), '40');
    await _tapFinder(tester, find.text('带入算例').last);
    await _tap(tester, '覆盖并带入');
    expect(_sieveField(tester, '累计筛下率 1').controller!.text, '80');
    expect(_sieveField(tester, '累计筛下率 2').controller!.text, '92');
    expect(_result('74 μm'), findsOneWidget);
    expect(_result('200 目'), findsOneWidget);
    expect(container.read(toolActivityProvider).ranked, [
      (id: d80Calculator.id, count: 1),
    ]);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.inputs['mesh1']?.raw, '200');
    expect(records.rows.single.snapshot.inputs['mesh2']?.raw, '100');
  });

  testWidgets(
    'decimal keyboard, live update and fixed-form clear work without wet-mass buttons',
    (tester) async {
      final (container, _) = await _open(tester, 'component_grade');
      TextField field(String id) => tester.widget(find.byKey(ValueKey(id)));
      const numeric = TextInputType.numberWithOptions(decimal: true);
      expect(field('number-drySampleMass').keyboardType, numeric);
      expect(
        field('number-drySampleMass').textInputAction,
        TextInputAction.next,
      );
      expect(field('number-componentMass').keyboardType, numeric);
      expect(
        field('number-componentMass').textInputAction,
        TextInputAction.done,
      );
      expect(
        find.byKey(const ValueKey('convert-wet-drySampleMass')),
        findsNothing,
      );
      expect(find.text('由湿重折算干重'), findsNothing);

      await _write(tester, 'number-drySampleMass', '100');
      await _write(tester, 'number-componentMass', '2');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(_result('2 %'), findsOneWidget);

      await _tap(tester, '添加组分名称');
      expect(
        field('number-componentMass').textInputAction,
        TextInputAction.next,
      );
      expect(field('basis-componentMass').keyboardType, TextInputType.text);
      expect(
        field('basis-componentMass').textInputAction,
        TextInputAction.done,
      );
      await _write(tester, 'basis-componentMass', 'Cu');
      expect(_result('2 %'), findsOneWidget);
      expect(find.text('Cu 干基品位'), findsOneWidget);

      final unit = find.byKey(
        const ValueKey(('unit-componentMass', MiningUnit.kilogram)),
      );
      await tester.ensureVisible(unit);
      await tester.tap(unit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('g').last);
      await tester.pumpAndSettle();
      expect(_result('0.002 %'), findsOneWidget);

      await _tapFinder(tester, find.byKey(const ValueKey('calc-clear-inputs')));
      expect(find.text('输入参数后实时显示计算结果'), findsOneWidget);
      expect(unit, findsOneWidget);
      expect(_fieldText(tester, 'number-drySampleMass'), isEmpty);
      expect(_fieldText(tester, 'number-componentMass'), isEmpty);
      expect(find.byKey(const ValueKey('basis-componentMass')), findsNothing);
      await _tap(tester, '添加组分名称');
      expect(_fieldText(tester, 'basis-componentMass'), isEmpty);
      expect(container.read(toolActivityProvider).ranked, [
        (id: 'component_grade', count: 2),
      ]);
    },
  );

  testWidgets('contained component mass allows optional component label', (
    tester,
  ) async {
    await _open(tester, 'contained_component_mass');
    await _write(tester, 'number-drySampleMass', '100');
    await _write(tester, 'number-grade', '2');
    expect(_result('2 kg'), findsOneWidget);
  });

  testWidgets('copy all formatted result values at the current precision', (
    tester,
  ) async {
    final clipboard = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await _open(tester, 'three_grade');
    await _tap(tester, '添加组分名称');
    await _write(tester, 'shared-component', 'Cu');
    await _write(tester, 'number-feedGrade', '4');
    await _write(tester, 'number-concentrateGrade', '10');
    await _write(tester, 'number-tailingsGrade', '1');
    await _tapFinder(tester, find.byKey(const ValueKey('copy-result-button')));
    expect(clipboard.single, contains('精矿产率\n33.333 %'));
    expect(clipboard.single, contains('精矿回收率\n83.333 %'));
    expect(find.text('已复制结果'), findsOneWidget);

    final precision = find.byTooltip('显示小数位数');
    await tester.ensureVisible(precision);
    await tester.tap(precision);
    await tester.pumpAndSettle();
    await _tap(tester, '1 位小数');
    await _tapFinder(tester, find.byKey(const ValueKey('copy-result-button')));
    expect(clipboard, hasLength(2));
    expect(clipboard.last, contains('精矿产率\n33.3 %'));
    expect(clipboard.last, contains('精矿回收率\n83.3 %'));
    expect(clipboard.last, isNot(contains('33.333')));
    await _tapFinder(tester, find.byKey(const ValueKey('calc-clear-inputs')));
    expect(find.byKey(const ValueKey('copy-result-button')), findsNothing);
    expect(find.byKey(const ValueKey('shared-component')), findsNothing);
    await _tap(tester, '添加组分名称');
    expect(_fieldText(tester, 'shared-component'), isEmpty);
  });

  testWidgets('D80 treats a third blank row as input and clears to two rows', (
    tester,
  ) async {
    await _open(tester, d80Calculator.id);
    expect(find.text('筛分点 1'), findsOneWidget);
    expect(find.text('筛分点 2'), findsOneWidget);
    expect(find.text('筛分点 3'), findsNothing);
    TextInputAction? action(int index) =>
        _sieveField(tester, '累计筛下率 $index').textInputAction;
    expect(action(1), TextInputAction.next);
    expect(action(2), TextInputAction.done);
    await _tap(tester, '添加筛分行');
    expect(action(2), TextInputAction.next);
    expect(action(3), TextInputAction.done);
    await _tap(tester, '算例／用法');
    await _tapFinder(tester, find.text('带入算例').last);
    expect(find.text('带入算例将覆盖当前目标筛下率和筛分行。'), findsOneWidget);
    await _tap(tester, '覆盖并带入');
    expect(_result('74 μm'), findsOneWidget);
    await _tapFinder(tester, find.byKey(const ValueKey('calc-clear-inputs')));
    expect(_result('74 μm'), findsNothing);
    expect(find.text('筛分点 3'), findsNothing);
    for (final index in [1, 2]) {
      expect(_sieveField(tester, '筛孔尺寸 $index').controller!.text, isEmpty);
      expect(_sieveField(tester, '累计筛下率 $index').controller!.text, isEmpty);
    }
    expect(action(1), TextInputAction.next);
    expect(action(2), TextInputAction.done);
    await _tap(tester, '算例／用法');
    await _tapFinder(tester, find.text('带入算例').last);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('预期结果'), findsNothing);
    expect(_sieveField(tester, '累计筛下率 2').controller!.text, '92');
  });

  testWidgets(
    'product selection alone requires confirmation and clear restores defaults',
    (tester) async {
      await _open(tester, 'product_recovery');
      Finder product(int id) => find.byKey(ValueKey('select-product-$id'));
      bool? selected(int id) =>
          tester.widget<CheckboxListTile>(product(id)).value;
      await tester.ensureVisible(product(1));
      await tester.tap(product(1));
      await tester.pumpAndSettle();
      expect(selected(1), isFalse);
      await _tap(tester, '算例／用法');
      await _tapFinder(tester, find.text('带入算例').last);
      expect(find.byType(AlertDialog), findsOneWidget);
      await _tap(tester, '覆盖并带入');
      await _tap(tester, '添加产品');
      expect(product(3), findsOneWidget);
      await _tapFinder(tester, find.byKey(const ValueKey('calc-clear-inputs')));
      expect(product(3), findsNothing);
      expect(selected(1), isTrue);
      expect(selected(2), isFalse);
      expect(_fieldText(tester, 'number-productMass1'), isEmpty);
      expect(_fieldText(tester, 'number-productGrade2'), isEmpty);
      await _tap(tester, '添加组分名称');
      expect(_fieldText(tester, 'shared-component'), isEmpty);
    },
  );

  testWidgets(
    'clear discards pending conversion recovery and restores mass units',
    (tester) async {
      final initial = _snapshot('unit_conversion', {
        'source': _input('2000', 'kg/m³', '矿浆'),
        'targetUnit': _input('kg/m³'),
      });
      await _open(tester, initial.formulaId, initial: initial);
      expect(find.textContaining('无法从历史记录确定换算类别'), findsOneWidget);
      expect(find.text('请先选择换算类别。'), findsOneWidget);
      await _tapFinder(tester, find.byKey(const ValueKey('calc-clear-inputs')));
      expect(find.textContaining('无法从历史记录确定换算类别'), findsNothing);
      expect(find.text('请先选择换算类别。'), findsNothing);
      expect(find.text('质量'), findsOneWidget);
      expect(find.text('kg'), findsOneWidget);
      expect(find.text('g'), findsOneWidget);
      expect(_fieldText(tester, 'number-source'), isEmpty);
      expect(_fieldText(tester, 'basis-source'), isEmpty);
      await _tap(tester, '算例／用法');
      await _tapFinder(tester, find.text('带入算例').last);
      expect(find.byType(AlertDialog), findsNothing);
      expect(_fieldText(tester, 'number-source'), '0.1');
    },
  );

  testWidgets('history restores original ore, units and live result', (
    tester,
  ) async {
    final original = _snapshot(
      'metal_recovery',
      {
        'recoveryBasis': _input('原矿'),
        'originalOreMass': _input(' 100.00 ', 'kg', dryMassBasis),
        'originalOreGrade': _input('0.02', 'kg/kg', ' Cu '),
        'productMass': _input('25000', 'g', dryMassBasis),
        'productGrade': _input('5', '%', 'Cu'),
      },
      results: {'value': _value(62.5, '%', '原矿中 Cu 的质量')},
    );
    final (container, records) = await _open(
      tester,
      original.formulaId,
      initial: original,
    );
    expect(find.text('分母为原矿中目标组分的质量。'), findsOneWidget);
    expect(_fieldText(tester, 'number-feedMass'), ' 100.00 ');
    expect(_fieldText(tester, 'shared-component'), 'Cu');
    expect(find.textContaining('目标组分有缺失或不一致'), findsNothing);
    expect(_result('62.5 %'), findsOneWidget);
    expect(container.read(toolActivityProvider).ranked, isEmpty);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.inputs, {
      ...original.inputs,
      'originalOreGrade': _input('0.02', 'kg/kg', 'Cu'),
    });
    expect(records.rows.single.snapshot.results, original.results);
  });

  for (final (description, savedProductGrade) in [
    ('incompatible components', _input('5', '%', 'Zn')),
    ('missing component label', _input('5', '%')),
    ('missing grade entry', null),
  ]) {
    testWidgets('legacy recovery warns about $description', (tester) async {
      final original = _snapshot('metal_recovery', {
        'recoveryBasis': _input('作业给矿'),
        'feedMass': _input('100', 'kg', dryMassBasis),
        'feedGrade': _input('2', '%', 'Cu'),
        'productMass': _input('25', 'kg', dryMassBasis),
        'productGrade': ?savedProductGrade,
      });
      final (_, records) = await _open(
        tester,
        original.formulaId,
        initial: original,
      );
      expect(_fieldText(tester, 'number-feedGrade'), '2');
      expect(find.textContaining('历史记录中的目标组分不一致'), findsOneWidget);
      if (savedProductGrade == null) {
        await _write(tester, 'number-productGrade', '5');
      } else {
        expect(_fieldText(tester, 'number-productGrade'), '5');
      }
      expect(find.text('请填写目标组分标签，例如 Cu。'), findsNothing);
      await _tap(tester, '添加组分名称');
      await _write(tester, 'shared-component', 'Cu');
      expect(find.textContaining('历史记录中的目标组分不一致'), findsNothing);
      expect(_result('62.5 %'), findsOneWidget);
      await _tap(tester, '保存记录');
      final inputs = records.rows.single.snapshot.inputs;
      expect(inputs['feedGrade'], _input('2', '%', 'Cu'));
      expect(inputs['productGrade'], _input('5', '%', 'Cu'));
    });
  }

  testWidgets('dry fields reject wet-basis history without reusing its mass', (
    tester,
  ) async {
    final original = _snapshot('dry_mass_yield', {
      'feed': _input('100000', 'g', wetMassBasis),
      'product': _input('25.00', 'kg', dryMassBasis),
    });
    final (_, records) = await _open(
      tester,
      original.formulaId,
      initial: original,
    );
    expect(find.text('请核对并补填干给矿质量。'), findsOneWidget);
    expect(_fieldText(tester, 'number-feed'), isEmpty);
    expect(_fieldText(tester, 'number-product'), '25.00');
    expect(
      find.byKey(const ValueKey(('unit-feed', MiningUnit.kilogram))),
      findsOneWidget,
    );
    await _write(tester, 'number-feed', '100');
    expect(_result('25 %'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(
      records.rows.single.snapshot.inputs['feed'],
      _input('100', 'kg', dryMassBasis),
    );
  });

  testWidgets('history restores product row order and selection', (
    tester,
  ) async {
    final original = _snapshot('product_recovery', {
      'productMass2': _input(' 75 ', 'kg', dryMassBasis),
      'productGrade2': _input('1', '%', 'Cu'),
      'selectedProduct2': _input('是'),
      'productMass1': _input('25000', 'g', dryMassBasis),
      'productGrade1': _input('0.05', 'kg/kg', 'Cu'),
      'selectedProduct1': _input('否'),
    });
    final (_, records) = await _open(
      tester,
      original.formulaId,
      initial: original,
    );
    expect(_fieldText(tester, 'shared-component'), 'Cu');
    expect(_fieldText(tester, 'number-productMass1'), '25000');
    expect(_fieldText(tester, 'number-productMass2'), ' 75 ');
    expect(_result('37.5 %'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.inputs, original.inputs);
  });

  testWidgets('history restores D80 raw mixed data and manual reference', (
    tester,
  ) async {
    final original = _snapshot(d80Calculator.id, {
      'aperture1': _input('0.0200', 'mm'),
      'passing1': _input('60', '%'),
      'mesh2': _input('600', '目'),
      'apertureOverride2': _input('0.025', 'mm'),
      'effectiveAperture2': _input('25.0', 'μm', '手动填写'),
      'passing2': _input('0.8', 'kg/kg'),
      'mesh3': _input('400', '目'),
      'effectiveAperture3': _input('38.0', 'μm', '对应表'),
      'passing3': _input('95', '%'),
    });
    final (_, records) = await _open(
      tester,
      original.formulaId,
      initial: original,
    );
    expect(_fieldText(tester, 'number-aperture1'), '0.0200');
    expect(_fieldText(tester, 'number-apertureOverride2'), '0.025');
    expect(_fieldText(tester, 'number-passing2'), '0.8');
    expect(_fieldText(tester, 'number-targetPassing'), '80');
    expect(find.textContaining('请核对'), findsNothing);
    expect(_result('25 μm'), findsOneWidget);
    expect(_result('600 目'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.inputs, {
      'targetPassing': _input('80', '%'),
      ...original.inputs,
    });
  });

  testWidgets('equivalent legacy unit symbols require an explicit choice', (
    tester,
  ) async {
    final original = _snapshot('unit_conversion', {
      'source': _input(' 2000.0 ', 'kg/m³', '矿浆'),
      'targetUnit': _input('kg/m³'),
    });
    final (container, records) = await _open(
      tester,
      original.formulaId,
      initial: original,
    );
    expect(find.textContaining('无法从历史记录确定换算类别'), findsOneWidget);
    expect(find.text('原数值「 2000.0 」 kg/m³'), findsOneWidget);
    expect(find.text('请先选择换算类别。'), findsOneWidget);
    expect(container.read(toolActivityProvider).ranked, isEmpty);
    await _choose(tester, '换算类别', '密度');
    expect(_fieldText(tester, 'number-source'), ' 2000.0 ');
    expect(_fieldText(tester, 'basis-source'), '矿浆');
    expect(
      find.byKey(const ValueKey(('unit-source', MiningUnit.densityKgM3))),
      findsOneWidget,
    );
    expect(_result('2000 kg/m³'), findsOneWidget);
    await _tap(tester, '保存记录');
    final inputs = records.rows.single.snapshot.inputs;
    expect(inputs['source'], original.inputs['source']);
    expect(inputs['conversionKind']?.raw, '密度');
  });

  testWidgets('legacy mass conversion recovers target from original result', (
    tester,
  ) async {
    final original = _snapshot(
      'unit.mass',
      {'mass': _input(' 1.000 ', 'kg', '干矿')},
      results: {'mass': _value(1000, 'g', '干矿')},
    );
    final (_, records) = await _open(
      tester,
      original.formulaId,
      initial: original,
    );
    expect(_fieldText(tester, 'number-source'), ' 1.000 ');
    expect(_result('1000 g'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.formulaId, 'unit_conversion');
    expect(records.rows.single.snapshot.inputs['targetUnit']?.raw, 'g');
  });

  testWidgets('conversion restores a reverse mesh lookup with reference', (
    tester,
  ) async {
    final original = _snapshot('unit_conversion', {
      'conversionKind': _input('粒径'),
      'conversionMode': _input('尺寸查目数'),
      'source': _input('24', 'μm'),
      'sourceMesh': _input('600', '目'),
      'sourceApertureOverride': _input('0.024', 'mm'),
      'sourceEffectiveAperture': _input('24.0', 'μm', '手动填写'),
      'targetUnit': _input('目'),
    });
    final (_, records) = await _open(
      tester,
      original.formulaId,
      initial: original,
    );
    expect(_fieldText(tester, 'number-source'), '24');
    expect(_fieldText(tester, 'number-sourceApertureOverride'), '0.024');
    expect(_result('600 目'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.inputs, original.inputs);
  });
}

RecordedInput _input(String raw, [String unit = '', String basis = '']) =>
    (raw: raw, unit: unit, basis: basis);

RecordedResult _value(double value, String unit, [String basis = '']) =>
    (value: value, unit: unit, basis: basis);

CalculationSnapshot _snapshot(
  String id,
  Map<String, RecordedInput> inputs, {
  Map<String, RecordedResult> results = const {},
}) => CalculationSnapshot(
  formulaId: id,
  formulaVersion: id == 'metal_recovery' ? '2' : '1',
  calculatedAt: DateTime.utc(2026, 11, 26),
  inputs: inputs,
  results: results,
);

Future<(ProviderContainer, _MemoryRecords)> _open(
  WidgetTester tester,
  String id, {
  CalculationSnapshot? initial,
}) async {
  await tester.binding.setSurfaceSize(const Size(360, 640));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final records = _MemoryRecords();
  final container = ProviderContainer(
    overrides: [recordRepositoryProvider.overrideWithValue(records)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: CalculatorPage(calculatorForId(id)!, initialSnapshot: initial),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container, records);
}

Future<void> _tap(WidgetTester tester, String text) =>
    _tapFinder(tester, find.text(text));

Future<void> _tapFinder(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String field, String choice) async {
  await _tap(tester, field);
  await tester.tap(find.text(choice).last);
  await tester.pumpAndSettle();
}

Future<void> _write(WidgetTester tester, String key, String raw) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.enterText(field, raw);
  await tester.pumpAndSettle();
}

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

TextField _sieveField(WidgetTester tester, String label) =>
    tester.widget<TextField>(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == label,
      ),
    );

Finder _result(String text) => find.byWidgetPredicate(
  (widget) => widget is SelectableText && widget.data == text,
);

class _MemoryRecords implements RecordRepository {
  final rows = <SavedCalculation>[];
  final _changes = StreamController<List<SavedCalculation>>.broadcast();
  int _nextId = 1;

  @override
  Future<int> append(CalculationSnapshot snapshot) async {
    final id = _nextId++;
    rows.add((id: id, snapshot: snapshot));
    _changes.add(_snapshot());
    return id;
  }

  @override
  Future<void> deleteById(int id) async {
    rows.removeWhere((row) => row.id == id);
    _changes.add(_snapshot());
  }

  List<SavedCalculation> _snapshot() => List.unmodifiable(
    [...rows]..sort((a, b) {
      final byTime = b.snapshot.calculatedAt.compareTo(a.snapshot.calculatedAt);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    }),
  );

  @override
  Stream<List<SavedCalculation>> watchAll() async* {
    yield _snapshot();
    yield* _changes.stream;
  }

  @override
  Future<void> updateMemo(int id, String? memo) async =>
      throw UnimplementedError();

  @override
  Future<List<SavedCalculation>> readAll() async => List.unmodifiable(rows);

  @override
  Stream<int> watchCount() => Stream.value(rows.length);
}
