import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/presentation/calculator_catalog.dart';
import 'package:mining_assistant/presentation/calculator_page.dart';
import 'package:mining_core/mining_core.dart';

void main() {
  for (final fromVolume in [false, true]) {
    testWidgets(
      'rapid sieve saves and restores input mode (volume=$fromVolume)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final records = await _openFromSearch(
          tester,
          'rapid_sieve_fineness',
          '快速筛析法',
        );
        expect(_field('waterFilledMass'), findsOneWidget);
        expect(_field('flaskVolume'), findsNothing);
        await _number(tester, 'waterFilledMass', '600.00');
        await _number(tester, 'beforeScreeningMass', '800.00');
        await _number(tester, 'retainedFilledMass', '599');
        expect(find.text('筛上补水＋壶总重不得小于满水壶重。'), findsOneWidget);
        await _number(tester, 'retainedFilledMass', '650.00');
        expect(_result('75 %'), findsOneWidget);

        if (fromVolume) {
          await _tap(tester, '壶容积和空壶重');
          expect(_field('waterFilledMass'), findsNothing);
          expect(_raw(tester, 'beforeScreeningMass'), '800.00');
          expect(_raw(tester, 'retainedFilledMass'), '650.00');
          await _number(tester, 'flaskVolume', '500.00');
          await _number(tester, 'emptyFlaskMass', '100.00');
          expect(_result('75 %'), findsOneWidget);
        }
        await _tap(tester, '保存记录');
        final snapshot = records.rows.single.snapshot;
        expect(snapshot.formulaVersion, '1');
        expect(snapshot.results['筛下细度']!.value, 75);
        expect(snapshot.results['筛上产率']!.value, 25);
        expect(snapshot.inputs.containsKey('flaskVolume'), fromVolume);
        expect(snapshot.inputs.containsKey('waterFilledMass'), !fromVolume);
        await _reuseFromHistory(tester);
        expect(_raw(tester, 'beforeScreeningMass'), '800.00');
        expect(_raw(tester, 'retainedFilledMass'), '650.00');
        if (fromVolume) {
          expect(_field('waterFilledMass'), findsNothing);
          expect(_raw(tester, 'flaskVolume'), '500.00');
          expect(_raw(tester, 'emptyFlaskMass'), '100.00');
        } else {
          expect(_field('flaskVolume'), findsNothing);
          expect(_raw(tester, 'waterFilledMass'), '600.00');
        }
        expect(_result('75 %'), findsOneWidget);
      },
    );
  }

  testWidgets('long batch retains offscreen fields through edits and save', (
    tester,
  ) async {
    final records = await _open(
      tester,
      'batch_test_balance',
      initial: CalculationSnapshot(
        formulaId: 'batch_test_balance',
        formulaVersion: '1',
        calculatedAt: DateTime.utc(2026, 12),
        inputs: {
          'mainComponent': (raw: 'Cu', unit: '', basis: ''),
          for (var i = 1; i <= 30; i++) ...{
            'batchName$i': (raw: '产品$i', unit: '', basis: ''),
            'batchSelected$i': (raw: i == 1 ? '是' : '否', unit: '', basis: ''),
            'batchMass$i': (raw: '12.34', unit: 'g', basis: '干基'),
            'batchMainGrade$i': (raw: '1.23', unit: '%', basis: 'Cu'),
          },
        },
        results: {},
      ),
    );
    expect(
      find.byType(TextField, skipOffstage: false).evaluate().length,
      lessThan(20),
    );
    final scroll = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    scroll.jumpTo(400);
    await tester.pumpAndSettle();
    await _number(tester, 'batchMass1', '23.4500');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    scroll.jumpTo(scroll.maxScrollExtent - 300);
    await tester.pumpAndSettle();
    await _number(tester, 'batchMass30', '56.7800');
    await _tap(tester, '保存记录');
    final inputs = records.rows.single.snapshot.inputs;
    expect(inputs['batchMass1']!.raw, '23.4500');
    expect(inputs['batchMass15']!.raw, '12.34');
    expect(inputs['batchMass30']!.raw, '56.7800');
  });

  testWidgets('flask weighing results offer only compatible units on a phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _open(tester, 'slurry_density_flask');
    await _tapFinder(tester, find.byKey(const ValueKey('dock-fill-example')));
    expect(_result('50 %'), findsOneWidget);
    expect(_result('1500 kg/m³'), findsOneWidget);
    expect(_result('750 kg/m³'), findsOneWidget);
    expect(_result('1'), findsOneWidget);
    expect(_unitMenu('液固比'), findsNothing);
    await _tapFinder(tester, _unitMenu('矿浆密度'));
    expect(_unitChip('矿浆密度', MiningUnit.concentrationKgM3), findsNothing);
    await _tapFinder(tester, _unitChip('矿浆密度', MiningUnit.densityGcm3));
    expect(_result('1.5 g/cm³'), findsOneWidget);
    expect(_result('750 kg/m³'), findsOneWidget);
    await _tapFinder(tester, _unitMenu('固体质量浓度'));
    expect(_unitChip('固体质量浓度', MiningUnit.densityKgM3), findsNothing);
    await _tapFinder(tester, _unitChip('固体质量浓度', MiningUnit.percentMassVolume));
    await _selectResultUnit(tester, '固体质量分数', MiningUnit.fraction);
    expect(_result('75 % (m/V)'), findsOneWidget);
    expect(_result('0.5 kg/kg'), findsOneWidget);
    await _tapFinder(tester, find.byKey(const ValueKey('show-steps-sheet')));
    expect(find.textContaining('液固比 ='), findsOneWidget);
    expect(_result('矿浆密度单位换算：1500 kg/m³ = 1.5 g/cm³。'), findsOneWidget);
    await _tap(tester, '关闭');
    expect(tester.takeException(), isNull);
  });

  testWidgets('flask density mode saves and restores the custom liquid input', (
    tester,
  ) async {
    final records = await _openFromSearch(
      tester,
      'slurry_density_flask',
      '液固比',
    );
    await _tap(tester, '按实测矿浆密度');
    expect(_field('flaskVolume'), findsNothing);
    await _number(tester, 'solidDensity', '3.00');
    await _number(tester, 'slurryDensity', '0.9');
    expect(find.text('实测矿浆密度须介于液体密度与矿石真密度之间（含端点）。'), findsOneWidget);
    await _number(tester, 'slurryDensity', ' 1.500 ');
    await _tap(tester, '自定义液体密度');
    await _choose(tester, (
      'unit-liquidDensity',
      MiningUnit.densityGcm3,
    ), 'kg/m³');
    await _number(tester, 'liquidDensity', ' 1200.00 ');
    expect(_result('33.333 %'), findsOneWidget);
    expect(_result('500 kg/m³'), findsOneWidget);
    expect(_result('2'), findsOneWidget);
    expect(_unitMenu('矿浆密度'), findsNothing);
    await _tap(tester, '保存记录');
    final snapshot = records.rows.single.snapshot;
    expect(snapshot.formulaId, 'slurry_density_flask');
    expect(snapshot.inputs['flaskMode']!.raw, '按实测矿浆密度');
    expect(snapshot.inputs['slurryDensity']!.unit, 'g/cm³');
    expect(snapshot.inputs['liquidDensity'], (
      raw: ' 1200.00 ',
      unit: 'kg/m³',
      basis: '',
    ));
    expect(snapshot.results['液固比']!.value, 2);

    await _reuseFromHistory(tester);
    expect(_raw(tester, 'solidDensity'), '3.00');
    expect(_raw(tester, 'slurryDensity'), ' 1.500 ');
    expect(_raw(tester, 'liquidDensity'), ' 1200.00 ');
    expect(_unit('liquidDensity', MiningUnit.densityKgM3), findsOneWidget);
    expect(_result('2'), findsOneWidget);
    await _tapFinder(tester, find.byKey(const ValueKey('calc-clear-inputs')));
    expect(_field('slurryDensity'), findsNothing);
    expect(_raw(tester, 'flaskVolume'), isEmpty);
    expect(_field('liquidDensity'), findsNothing);
    await _tap(tester, '自定义液体密度');
    expect(_raw(tester, 'liquidDensity'), isEmpty);
    expect(_unit('liquidDensity', MiningUnit.densityGcm3), findsOneWidget);
  });

  testWidgets('Dx presets and custom target share result and history units', (
    tester,
  ) async {
    final records = await _openFromSearch(tester, 'particle_size_d80', 'P80');
    expect(_raw(tester, 'targetPassing'), '80');
    expect(_selected(tester, _preset(80)), isTrue);
    for (final percent in [10, 90, 80, 50]) {
      await _tapFinder(tester, _preset(percent));
      expect(_raw(tester, 'targetPassing'), '$percent');
      expect(_selected(tester, _preset(percent)), isTrue);
    }
    await _number(tester, 'aperture1', '74');
    await _number(tester, 'passing1', '50');
    await _number(tester, 'aperture2', '147');
    await _number(tester, 'passing2', '92');
    expect(_unitMenu('D50'), findsOneWidget);
    expect(_result('74 μm'), findsOneWidget);
    expect(_result('200 目'), findsOneWidget);
    await _selectResultUnit(tester, 'D50', MiningUnit.millimetre);
    expect(_result('0.074 mm'), findsOneWidget);

    await _choose(tester, ('unit-targetPassing', MiningUnit.percent), 'kg/kg');
    await _number(tester, 'targetPassing', ' 0.7550 ');
    await _number(tester, 'passing1', '75.5');
    for (final percent in [10, 50, 80, 90]) {
      expect(_selected(tester, _preset(percent)), isFalse);
    }
    expect(_unitMenu('D75.5'), findsOneWidget);
    expect(_result('74 μm'), findsOneWidget);
    expect(_unitMenu('对应目数'), findsNothing);
    await _tap(tester, '保存记录');
    final snapshot = records.rows.single.snapshot;
    expect(snapshot.formulaVersion, '2');
    expect(snapshot.inputs['targetPassing'], (
      raw: ' 0.7550 ',
      unit: 'kg/kg',
      basis: '',
    ));
    expect(snapshot.results.keys, ['D75.5', '对应目数']);
    await _reuseFromHistory(tester);
    expect(_raw(tester, 'targetPassing'), ' 0.7550 ');
    expect(_unit('targetPassing', MiningUnit.fraction), findsOneWidget);
    expect(_raw(tester, 'aperture1'), '74');
    expect(_raw(tester, 'passing2'), '92');
    expect(find.textContaining('请核对'), findsNothing);
    expect(_unitMenu('D75.5'), findsOneWidget);
  });

  testWidgets('Dx target changes alone require overwrite confirmation', (
    tester,
  ) async {
    await _open(tester, 'particle_size_d80');
    await _tapFinder(tester, _preset(50));
    await _tap(tester, '算例／用法');
    await _tapFinder(tester, find.text('带入算例').last);
    expect(find.byType(AlertDialog), findsOneWidget);
    await _tap(tester, '保留当前输入');
    expect(_raw(tester, 'targetPassing'), '50');
    await _tapFinder(tester, find.text('带入算例').last);
    await _tap(tester, '覆盖并带入');
    expect(_result('74 μm'), findsOneWidget);
    await _tapFinder(tester, find.byKey(const ValueKey('calc-clear-inputs')));
    expect(_raw(tester, 'targetPassing'), '80');
    expect(_unit('targetPassing', MiningUnit.percent), findsOneWidget);
    expect(_selected(tester, _preset(80)), isTrue);
    expect(find.text('筛分点 3'), findsNothing);
    for (final index in [1, 2]) {
      final sieve = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == '累计筛下率 $index',
      );
      expect(tester.widget<TextField>(sieve).controller!.text, isEmpty);
    }
  });

  testWidgets(
    'moisture from wet and dry mass live-calculates, validates, and round-trips history',
    (tester) async {
      final records = await _openFromSearch(
        tester,
        'moisture_from_wet_dry',
        '烘干',
      );
      expect(find.text('由湿重折算干重'), findsNothing);
      await _number(tester, 'wetMass', '100');
      await _number(tester, 'dryMass', '105');
      expect(find.text('干样质量不得大于湿样质量。'), findsOneWidget);
      await _number(tester, 'dryMass', '92');
      expect(_result('8 %'), findsOneWidget);
      expect(_result('8 g'), findsOneWidget);
      await _selectResultUnit(tester, '水分质量', MiningUnit.kilogram);
      expect(_result('0.008 kg'), findsOneWidget);
      await _tapFinder(tester, find.byKey(const ValueKey('show-steps-sheet')));
      expect(find.textContaining('水分质量 = 湿样质量 − 干样质量'), findsOneWidget);
      await _tap(tester, '关闭');
      await _tap(tester, '保存记录');
      final snapshot = records.rows.single.snapshot;
      expect(snapshot.formulaId, 'moisture_from_wet_dry');
      expect(snapshot.results['湿基含水率']!.value, 8);
      expect(snapshot.results['水分质量']!.unit, 'kg');
      await _reuseFromHistory(tester);
      expect(_raw(tester, 'wetMass'), '100');
      expect(_raw(tester, 'dryMass'), '92');
      expect(_result('8 %'), findsOneWidget);
    },
  );

  testWidgets(
    'dry-mass fields omit wet-mass helper while dry_mass_from_moisture remains standalone',
    (tester) async {
      await _open(tester, 'dry_mass_yield');
      expect(find.text('由湿重折算干重'), findsNothing);
      expect(find.byKey(const ValueKey('convert-wet-feed')), findsNothing);
      await _open(tester, 'dry_mass_from_moisture');
      await _number(tester, 'wetMass', '100');
      await _number(tester, 'moisture', '8');
      expect(_result('92 kg'), findsOneWidget);
    },
  );

  for (final (id, field) in const [
    ('slurry_solids_fraction', 'liquidMass'),
    ('slurry_water_adjustment', 'currentWaterMass'),
  ]) {
    testWidgets('$id restores legacy mode without a mode input', (
      tester,
    ) async {
      await _open(
        tester,
        id,
        initial: CalculationSnapshot(
          formulaId: id,
          formulaVersion: '1',
          calculatedAt: DateTime.utc(2026, 11, 28),
          inputs: {
            'drySolidsMass': (raw: '060.0', unit: 'kg', basis: dryMassBasis),
            field: (raw: '040.0', unit: 'kg', basis: ''),
            if (id == 'slurry_water_adjustment')
              'targetSolidsFraction': (raw: '50', unit: '%', basis: ''),
          },
          results: {},
        ),
      );
      expect(_raw(tester, field), '040.0');
      expect(_raw(tester, 'drySolidsMass'), '060.0');
      expect(find.textContaining('请核对'), findsNothing);
      expect(
        _result(id == 'slurry_solids_fraction' ? '60 %' : '60 kg'),
        findsOneWidget,
      );
    });
  }

  testWidgets('solids by slurry total saves v2 and restores mode and units', (
    tester,
  ) async {
    final records = await _openFromSearch(
      tester,
      'slurry_solids_fraction',
      '矿浆固体质量分数',
    );
    await _tap(tester, '按烘干干重与矿浆总重');
    expect(_field('liquidMass'), findsNothing);
    await _number(tester, 'drySolidsMass', '0.450');
    await _choose(tester, ('unit-slurryMass', MiningUnit.kilogram), 'g');
    await _number(tester, 'slurryMass', '01125.0');
    expect(_result('40 %'), findsOneWidget);
    expect(_result('675 g'), findsOneWidget);
    expect(_result('1.5'), findsOneWidget);
    await _selectResultUnit(tester, '含水量', MiningUnit.kilogram);
    expect(_result('0.675 kg'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.formulaVersion, '2');
    await _reuseFromHistory(tester);
    expect(_raw(tester, 'slurryMass'), '01125.0');
    expect(_unit('slurryMass', MiningUnit.gram), findsOneWidget);
    expect(find.textContaining('请核对'), findsNothing);
    await _number(tester, 'slurryMass', '449');
    expect(find.text('干固体质量不得大于矿浆总质量。'), findsOneWidget);
  });

  testWidgets('water adjustment by two concentrations restores its v2 inputs', (
    tester,
  ) async {
    final records = await _openFromSearch(
      tester,
      'slurry_water_adjustment',
      '目标固体质量分数调水',
    );
    await _tap(tester, '按当前浓度与目标浓度');
    await _number(tester, 'drySolidsMass', '60');
    await _choose(tester, (
      'unit-currentSolidsFraction',
      MiningUnit.percent,
    ), 'kg/kg');
    await _number(tester, 'currentSolidsFraction', '0.600');
    await _number(tester, 'targetSolidsFraction', '50');
    expect(_result('60 kg'), findsOneWidget);
    expect(_result('40 kg'), findsOneWidget);
    expect(_result('20 kg'), findsOneWidget);
    expect(find.text('需加水量'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.formulaVersion, '2');
    await _reuseFromHistory(tester);
    expect(_raw(tester, 'currentSolidsFraction'), '0.600');
    expect(_unit('currentSolidsFraction', MiningUnit.fraction), findsOneWidget);
    expect(_field('currentWaterMass'), findsNothing);
  });

  testWidgets('pulp ratio and optional densities survive history round-trip', (
    tester,
  ) async {
    final records = await _openFromSearch(
      tester,
      'slurry_pulp_properties',
      '矿浆浓度与水量体积',
    );
    await _tapFinder(tester, find.byKey(const ValueKey('dock-fill-example')));
    await _tap(tester, '按液固比');
    expect(_field('solidsFraction'), findsNothing);
    await _number(tester, 'liquidSolidRatio', '1.500');
    await _tap(tester, '矿石真密度与液体密度');
    await _number(tester, 'solidDensity', '3.26');
    await _number(tester, 'liquidDensity', '1.000');
    expect(_result('1125 g'), findsOneWidget);
    expect(_result('675 g'), findsOneWidget);
    expect(_result('40 %'), findsOneWidget);
    expect(find.text('理论矿浆密度'), findsOneWidget);
    await _selectResultUnit(tester, '矿浆总体积', MiningUnit.litre);
    expect(_result('0.813 L'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.inputs['liquidSolidRatio'], (
      raw: '1.500',
      unit: '',
      basis: '',
    ));
    await _reuseFromHistory(tester);
    expect(_raw(tester, 'solidDensity'), '3.26');
    expect(_raw(tester, 'liquidDensity'), '1.000');
    expect(_raw(tester, 'liquidSolidRatio'), '1.500');
  });

  testWidgets(
    'slurry mixing can remove a stream by stable ID and renumber on save',
    (tester) async {
      final records = await _open(tester, 'slurry_mixing');
      await _tap(tester, '添加一股矿浆');
      await _tapFinder(tester, find.byTooltip('移除第 1 股矿浆'));
      expect(_field('streamDrySolids1'), findsNothing);
      await _number(tester, 'streamDrySolids2', '40');
      await _number(tester, 'streamFraction2', '50');
      await _number(tester, 'streamDrySolids3', '40');
      await _number(tester, 'streamFraction3', '50');
      expect(_result('160 kg'), findsOneWidget);
      await _tap(tester, '保存记录');
      expect(
        records.rows.single.snapshot.inputs['streamDrySolids1']!.raw,
        '40',
      );
      expect(
        records.rows.single.snapshot.inputs['streamDrySolids2']!.raw,
        '40',
      );
      expect(records.rows.single.snapshot.inputs['streamDrySolids3'], isNull);
    },
  );

  testWidgets('batch tare controls gross mass and restores a single element', (
    tester,
  ) async {
    final records = await _openFromSearch(
      tester,
      'batch_test_balance',
      '批次试验指标汇总',
    );
    Finder name(String id) => find.byKey(ValueKey('text-$id'));
    await _write(tester, name('batchCompName_c1'), ' S ');
    await _write(tester, name('batchName1'), ' 精矿 ');
    await tester.scrollUntilVisible(
      find.text('统一皮重（选填）'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await _tap(tester, '统一皮重（选填）');
    await _number(tester, 'uniformTare', '10.00');
    await _number(tester, 'batchMass1', '9');
    await tester.scrollUntilVisible(
      _field('batchMass2'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await _number(tester, 'batchMass2', '210');
    await tester.scrollUntilVisible(
      _field('batchGrade_1_c1'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await _number(tester, 'batchGrade_1_c1', '50');
    await tester.scrollUntilVisible(
      _field('batchGrade_2_c1'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await _number(tester, 'batchGrade_2_c1', '25');
    expect(find.text('产品 1 毛重不得小于统一皮重。'), findsOneWidget);
    await tester.scrollUntilVisible(
      _field('batchMass1'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await _number(tester, 'batchMass1', '110');
    expect(find.text('300 g'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.inputs['batchMass1']!.basis, isEmpty);
    await _reuseFromHistory(tester, batchTab: true);
    expect(
      tester.widget<TextField>(name('batchCompName_c1')).controller!.text,
      ' S ',
    );
    expect(
      tester.widget<TextField>(name('batchName1')).controller!.text,
      ' 精矿 ',
    );
    expect(_raw(tester, 'uniformTare'), '10.00');
  });

  testWidgets(
    'batch impurity switches between enrichment and decrease and restores both grades',
    (tester) async {
      await _openFromSearch(tester, 'batch_test_balance', '批次试验指标汇总');
      await _tapFinder(tester, find.byKey(const ValueKey('dock-fill-example')));
      await _number(tester, 'batchGrade_1_c2', '0.50');
      await _tap(tester, '汇总表');
      expect(find.textContaining('Zn降幅/富集'), findsOneWidget);
      await _tap(tester, '录入');
      await _number(tester, 'batchGrade_1_c2', '0.12');
      await _tap(tester, '汇总表');
      expect(find.textContaining('44.681'), findsWidgets);
      await _tapFinder(tester, find.byKey(const ValueKey('batch-table-steps')));
      expect(find.textContaining('粗Ⅰk（精矿）：净干重'), findsOneWidget);
      await _tap(tester, '关闭');
      await _tap(tester, '保存记录');
      await _reuseFromHistory(tester, batchTab: true);
      expect(_raw(tester, 'batchGrade_1_c1'), '44');
      expect(_raw(tester, 'batchGrade_1_c2'), '0.12');
      await tester.scrollUntilVisible(
        _field('batchMass3'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(_raw(tester, 'batchMass3'), '200');
    },
  );

  testWidgets('single sieve validates oversize and switches fines mass units', (
    tester,
  ) async {
    await _open(tester, 'single_sieve_fineness');
    expect(find.text('由湿重折算干重'), findsNothing);
    await _number(tester, 'sampleMass', '200');
    await _number(tester, 'oversizeMass', '201');
    expect(find.text('筛上物干重不得大于取样干重。'), findsOneWidget);
    await _number(tester, 'oversizeMass', '48');
    expect(_result('76 %'), findsOneWidget);
    expect(_result('24 %'), findsOneWidget);
    await _selectResultUnit(tester, '筛下物质量', MiningUnit.kilogram);
    expect(_result('0.152 kg'), findsOneWidget);
  });

  testWidgets(
    'yield-grade-recovery solves targets and restores mode and label',
    (tester) async {
      final records = await _openFromSearch(
        tester,
        'yield_grade_recovery',
        '三角公式',
      );
      await _tapFinder(
        tester,
        find.byKey(const ValueKey('solve-target-yieldRate')),
      );
      expect(_field('yieldRate'), findsNothing);
      await _tap(tester, '添加组分名称');
      await _write(
        tester,
        find.byKey(const ValueKey('shared-component')),
        'Fe',
      );
      await _number(tester, 'feedGrade', '30');
      await _number(tester, 'concentrateGrade', '65');
      await _number(tester, 'recovery', '78');
      expect(_result('36 %'), findsOneWidget);
      expect(_result('2.167'), findsOneWidget);
      await _tap(tester, '保存记录');
      expect(records.rows.single.snapshot.formulaId, 'yield_grade_recovery');
      await _reuseFromHistory(tester);
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('solve-target-yieldRate')),
            )
            .selected,
        isTrue,
      );
      expect(_raw(tester, 'feedGrade'), '30');
      expect(_raw(tester, 'concentrateGrade'), '65');
      expect(_raw(tester, 'recovery'), '78');
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('shared-component')))
            .controller!
            .text,
        'Fe',
      );
      await _number(tester, 'recovery', '100');
      await _number(tester, 'concentrateGrade', '20');
      expect(find.text('精矿产率不能超过 100%，请核对回收率与品位。'), findsOneWidget);
    },
  );

  testWidgets(
    'three-grade optional raw-ore yield expands and survives history',
    (tester) async {
      final records = await _openFromSearch(tester, 'three_grade', '三品位法');
      await _tap(tester, '添加组分名称');
      await _write(
        tester,
        find.byKey(const ValueKey('shared-component')),
        'Fe',
      );
      await _number(tester, 'feedGrade', '30');
      await _number(tester, 'concentrateGrade', '65');
      await _number(tester, 'tailingsGrade', '10');
      await _tapFinder(tester, find.text('给矿对原矿产率').first);
      await _number(tester, 'feedYieldToOriginal', '55');
      expect(_result('20 %'), findsOneWidget);
      expect(_result('2.167'), findsOneWidget);
      await _tap(tester, '保存记录');
      expect(records.rows.single.snapshot.formulaVersion, '2');
      await _tap(tester, '查看历史');
      await _tapFinder(tester, find.byKey(const ValueKey('history-detail-1')));
      await _tapFinder(
        tester,
        find.byKey(const ValueKey('history-detail-reuse')),
      );
      expect(_raw(tester, 'feedYieldToOriginal'), '55');
      expect(find.text('给矿对原矿产率'), findsNWidgets(2));
    },
  );

  testWidgets('multi-stage reagent dosage sums stages and restores v2 inputs', (
    tester,
  ) async {
    final records = await _openFromSearch(
      tester,
      'dosage_from_volume',
      '多段 加药',
    );
    await _choose(tester, ('unit-dryOreMass', MiningUnit.tonne), 'g');
    await _number(tester, 'dryOreMass', '450');
    await _number(tester, 'concentration', '5');
    await _write(tester, find.byKey(const ValueKey('text-stageName1')), '粗Ⅰ');
    await _number(tester, 'solutionVolume', '0.4');
    await _tap(tester, '添加加药点');
    await _write(tester, find.byKey(const ValueKey('text-stageName2')), '精Ⅰ');
    await _number(tester, 'stageVolume2', '0.3');
    await _tap(tester, '添加加药点');
    await _write(tester, find.byKey(const ValueKey('text-stageName3')), '精Ⅱ');
    await _choose(tester, ('unit-stageVolume3', MiningUnit.millilitre), 'L');
    await _number(tester, 'stageVolume3', '0.0002');
    expect(_result('100 g/t'), findsOneWidget);
    expect(_result('0.9 mL'), findsOneWidget);
    expect(_result('0.045 g'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.formulaVersion, '2');
    expect(records.rows.single.snapshot.inputs['stageName1']?.raw, '粗Ⅰ');
    await _reuseFromHistory(tester);
    expect(_raw(tester, 'solutionVolume'), '0.4');
    expect(_raw(tester, 'stageVolume2'), '0.3');
    expect(_raw(tester, 'stageVolume3'), '0.0002');
    expect(_unit('stageVolume3', MiningUnit.litre), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('text-stageName3')))
          .controller!
          .text,
      '精Ⅱ',
    );
    await _tapFinder(tester, find.byTooltip('移除加药点 2'));
    expect(_result('0.6 mL'), findsOneWidget);
  });
}

Future<_Records> _open(
  WidgetTester tester,
  String id, {
  CalculationSnapshot? initial,
}) async {
  final records = _Records();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [recordRepositoryProvider.overrideWithValue(records)],
      child: MaterialApp(
        home: CalculatorPage(
          calculatorForId(id)!,
          key: ValueKey(id),
          initialSnapshot: initial,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return records;
}

Future<_Records> _openFromSearch(
  WidgetTester tester,
  String id,
  String query,
) async {
  final records = _Records();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        recordRepositoryProvider.overrideWithValue(records),
        customFormulasProvider.overrideWith((ref) => Stream.value(const [])),
      ],
      child: const MiningAssistant(),
    ),
  );
  await tester.pumpAndSettle();
  await _tapFinder(tester, find.byKey(const ValueKey('nav-categories')));
  await _write(tester, find.byKey(const ValueKey('tool-search')), query);
  await _tapFinder(tester, find.byKey(ValueKey('search-tool-$id')));
  return records;
}

Future<void> _reuseFromHistory(
  WidgetTester tester, {
  bool batchTab = false,
}) async {
  await _tap(tester, '查看历史');
  if (batchTab) {
    await _tapFinder(tester, find.textContaining('批次试验'));
  }
  await _tapFinder(tester, find.byKey(const ValueKey('history-detail-1')));
  await _tapFinder(tester, find.byKey(const ValueKey('history-detail-reuse')));
}

Finder _preset(int target) => find.byKey(ValueKey('target-passing-$target'));

Finder _field(String id) => find.byKey(ValueKey('number-$id'));

Finder _unit(String id, MiningUnit unit) =>
    find.byKey(ValueKey(('unit-$id', unit)));

Finder _unitMenu(String id) => find.byKey(ValueKey('result-unit-menu-$id'));

Finder _unitChip(String id, MiningUnit unit) =>
    find.byKey(ValueKey(('result-unit-$id', unit)));

Future<void> _selectResultUnit(
  WidgetTester tester,
  String id,
  MiningUnit unit,
) async {
  await _tapFinder(tester, _unitMenu(id));
  await _tapFinder(tester, _unitChip(id, unit));
}

String _raw(WidgetTester tester, String id) =>
    tester.widget<TextField>(_field(id)).controller!.text;

bool _selected(WidgetTester tester, Finder finder) =>
    tester.widget<ChoiceChip>(finder).selected;

Finder _result(String value) => find.byWidgetPredicate(
  (widget) => widget is SelectableText && widget.data == value,
);

Future<void> _tap(WidgetTester tester, String text) =>
    _tapFinder(tester, find.text(text));

Future<void> _tapFinder(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _write(WidgetTester tester, Finder finder, String text) async {
  await tester.ensureVisible(finder);
  await tester.enterText(finder, text);
  await tester.pumpAndSettle();
}

Future<void> _number(WidgetTester tester, String id, String raw) =>
    _write(tester, _field(id), raw);

Future<void> _choose<T>(WidgetTester tester, T key, String option) async {
  await _tapFinder(tester, find.byKey(ValueKey(key)));
  await _tapFinder(tester, find.text(option).last);
}

class _Records implements RecordRepository {
  final rows = <SavedCalculation>[];
  final _changes = StreamController<List<SavedCalculation>>.broadcast();

  @override
  Future<int> append(CalculationSnapshot snapshot) async {
    final id = rows.length + 1;
    rows.add((id: id, snapshot: snapshot));
    _changes.add(_snapshot());
    return id;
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
  Future<void> deleteById(int id) async => throw UnimplementedError();

  @override
  Future<void> updateMemo(int id, String? memo) async =>
      throw UnimplementedError();

  @override
  Future<List<SavedCalculation>> readAll() async => List.unmodifiable(rows);

  @override
  Stream<int> watchCount() => Stream.value(rows.length);
}
