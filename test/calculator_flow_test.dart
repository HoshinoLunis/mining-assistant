import 'dart:async';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/app/theme.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/presentation/calculator_catalog.dart';
import 'package:mining_assistant/presentation/calculator_page.dart';
import 'package:mining_assistant/presentation/category_page.dart';
import 'package:mining_core/mining_core.dart';

void main() {
  for (final (id, selector, choice, expectsWrap) in [
    ('slurry_solids_fraction', 'slurry-mode', '按烘干干重与矿浆总重', true),
    ('slurry_water_adjustment', 'slurry-mode', '按当前浓度与目标浓度', true),
    ('slurry_pulp_properties', 'slurry-mode', '按液固比', false),
    ('slurry_density_flask', 'flask-mode', '按实测矿浆密度', false),
    ('metal_recovery', 'recovery-basis', '原矿', false),
    ('unit_conversion', 'particle-conversion-mode', '目数转尺寸', false),
    ('particle_size_d80', 'sieve-type-1', '筛网目数', false),
  ]) {
    testWidgets('$id 的模式在 360 × 640 和 1.3 倍字下完整可切换', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recordRepositoryProvider.overrideWithValue(_MemoryRecords()),
          ],
          child: MaterialApp(
            theme: MiningTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: CalculatorPage(calculatorForId(id)!),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (id == 'unit_conversion') await _choose(tester, '换算类别', '粒径');
      final control = find.byKey(ValueKey(selector));
      await tester.ensureVisible(control);
      final segmented = find.descendant(
        of: control,
        matching: find.byWidgetPredicate((widget) => widget is SegmentedButton),
      );

      void verifyLabels() {
        final button = tester.widget<SegmentedButton<dynamic>>(segmented);
        expect(button.showSelectedIcon, isFalse);
        expect(
          find.descendant(of: control, matching: find.byIcon(Icons.check)),
          findsNothing,
        );
        var hasWrapped = false;
        for (final segment in button.segments) {
          final label = segment.label as Text;
          expect(label.maxLines, 2);
          expect(label.softWrap, isTrue);
          expect(label.textAlign, TextAlign.center);
          final richText = find.descendant(
            of: control,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is RichText && widget.text.toPlainText() == label.data,
            ),
          );
          final paragraph = tester.renderObject<RenderParagraph>(richText);
          expect(paragraph.textScaler.scale(10), 13);
          final painter = TextPainter(
            text: paragraph.text,
            textDirection: paragraph.textDirection,
            textScaler: paragraph.textScaler,
            textHeightBehavior: paragraph.textHeightBehavior,
          )..layout(maxWidth: paragraph.size.width);
          try {
            final lines = painter.computeLineMetrics();
            hasWrapped |= lines.length == 2;
            expect(lines.length, lessThanOrEqualTo(2), reason: label.data);
            expect(
              paragraph.size.height + .01,
              greaterThanOrEqualTo(painter.height),
              reason: label.data,
            );
          } finally {
            painter.dispose();
          }
        }
        if (expectsWrap) expect(hasWrapped, isTrue);
        expect(tester.takeException(), isNull);
      }

      verifyLabels();
      final before = tester.widget<SegmentedButton<dynamic>>(segmented);
      final target = before.segments.singleWhere(
        (s) => (s.label as Text).data == choice,
      );
      expect(before.selected, isNot(contains(target.value)));
      await _tapSegment(tester, selector, choice);
      expect(tester.widget<SegmentedButton<dynamic>>(segmented).selected, {
        target.value,
      });
      verifyLabels();
    });
  }

  testWidgets(
    'dry yield live-calculates, shows steps sheet, and saves one immutable record',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final records = _MemoryRecords()..pending = Completer<void>();
      await _start(tester, records);
      await _tap(tester, '选矿指标');
      await _tap(tester, '干基产率');
      await _number(tester, 'feed', ' 100.000 ');
      await _number(tester, 'product', '25');
      expect(find.text('25 %'), findsOneWidget);
      expect(find.textContaining('统一质量单位为'), findsNothing);
      await _tapFinder(tester, find.byKey(const ValueKey('show-steps-sheet')));
      expect(find.text('计算推导过程'), findsOneWidget);
      expect(find.textContaining('统一质量单位为'), findsOneWidget);
      await _tap(tester, '关闭');

      final save = find.widgetWithText(FilledButton, '保存记录');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('保存中…'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('calc-clear-inputs')))
            .onPressed,
        isNull,
      );
      expect(records.attempts, 1);
      records.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('已保存'), findsOneWidget);
      expect(records.rows.single.snapshot.inputs['feed'], (
        raw: ' 100.000 ',
        unit: 'kg',
        basis: '干基',
      ));
      expect(records.rows.single.snapshot.results['value']!.value, 25.0);

      await _number(tester, 'product', '30');
      expect(find.text('30 %'), findsOneWidget);
      expect(find.text('保存记录'), findsOneWidget);
      expect(records.rows.single.snapshot.inputs['product']!.raw, '25');
    },
  );

  testWidgets(
    'an invalid filled field reports before an earlier missing field',
    (tester) async {
      await _start(tester, _MemoryRecords());
      await _tap(tester, '选矿指标');
      await _tap(tester, '干基产率');
      await _number(tester, 'product', 'abc');
      expect(find.text('干产品质量：请输入有效的有限数值。'), findsOneWidget);
      await _number(tester, 'product', '-5');
      expect(find.text('干产品质量：数值不能为负。'), findsOneWidget);
      await _number(tester, 'product', '');
      expect(find.textContaining('请输入有效的有限数值'), findsNothing);
      expect(find.text('输入参数后实时显示计算结果'), findsOneWidget);
    },
  );

  testWidgets(
    'local search matches titles, descriptions and symbols and opens tools',
    (tester) async {
      await _start(tester, _MemoryRecords());
      expect(find.text('3 项'), findsOneWidget);
      final search = find.byKey(const ValueKey('tool-search'));
      Finder row(String id) => find.byKey(ValueKey('search-tool-$id'));
      Future<void> searchFor(String query) async {
        await tester.enterText(search, query);
        await tester.pumpAndSettle();
      }

      await searchFor('  d80 ');
      expect(row('particle_size_d80'), findsOneWidget);
      expect(row('unit_handbook'), findsNothing);
      final star = find.byKey(
        const ValueKey('search-favorite-particle_size_d80'),
      );
      await _tapFinder(tester, star);
      expect(find.byTooltip('移除收藏：分位粒径 Dx'), findsOneWidget);
      await _tapFinder(tester, row('particle_size_d80'));
      expect(find.byKey(const ValueKey('number-passing1')), findsOneWidget);
      await _nav(tester, 'categories');
      expect(tester.widget<TextField>(search).controller!.text, '  d80 ');

      await searchFor('烘干');
      expect(row('moisture_from_wet_dry'), findsOneWidget);
      await searchFor('目标水量');
      expect(row('slurry_water_adjustment'), findsOneWidget);
      await searchFor('目数');
      expect(row('particle_size_d80'), findsOneWidget);
      expect(row('unit_conversion'), findsOneWidget);
      await searchFor('M/v');
      expect(row('mass_volume_percent'), findsOneWidget);
      expect(row('unit_handbook'), findsOneWidget);
      await searchFor('G/T 单耗');
      expect(row('reagent_consumption'), findsOneWidget);
      await searchFor('单位手册');
      await _tapFinder(tester, row('unit_handbook'));
      expect(find.text('单位手册'), findsOneWidget);
      await _back(tester);
      await searchFor('无对应工具abc');
      expect(find.text('没有找到匹配的工具'), findsOneWidget);
      await _tapFinder(tester, find.byTooltip('清空搜索'));
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(find.text('没有找到匹配的工具'), findsNothing);
      expect(find.text('3 项'), findsOneWidget);
    },
  );

  testWidgets(
    'D80 saves its measured row and history maps the original input',
    (tester) async {
      final records = _MemoryRecords();
      await _start(tester, records);
      await _tap(tester, '粒度分析');
      await _tap(tester, '分位粒径 Dx');
      expect(find.text('筛分点 1'), findsOneWidget);
      expect(find.text('筛分点 2'), findsOneWidget);
      await _number(tester, 'aperture1', '100');
      await _number(tester, 'passing1', '90');
      await _number(tester, 'aperture2', '100');
      await _number(tester, 'passing2', '80');
      expect(find.textContaining('筛孔尺寸重复'), findsOneWidget);
      await _tapFinder(tester, find.byTooltip('移除筛分点 1'));
      expect(find.text('筛分点 1'), findsOneWidget);
      expect(find.text('筛分点 2'), findsNothing);
      expect(find.byTooltip('移除筛分点 1'), findsNothing);
      expect(find.byKey(const ValueKey('number-passing1')), findsNothing);
      expect(_numberText(tester, 'passing2'), '80');
      expect(find.text('100 μm'), findsOneWidget);
      await _tap(tester, '保存记录');
      final snapshot = records.rows.single.snapshot;
      expect(snapshot.formulaId, 'particle_size_d80');
      expect(snapshot.formulaVersion, '2');
      expect(
        snapshot.inputs.keys,
        unorderedEquals(['targetPassing', 'aperture1', 'passing1']),
      );
      expect(snapshot.inputs['aperture1']?.raw, '100');
      expect(snapshot.inputs['passing1']?.raw, '80');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await _start(tester, records, showCategories: false);
      await _nav(tester, 'history');
      await _tapFinder(tester, find.byKey(const ValueKey('history-detail-1')));
      expect(find.text('记录详情'), findsOneWidget);
      expect(find.text('公式版本：2'), findsOneWidget);
      expect(find.text('筛孔尺寸 1：「100」 μm'), findsOneWidget);
      expect(find.text('累计筛下率 1：「80」 %'), findsOneWidget);
      expect(find.textContaining('100 μm'), findsOneWidget);
      await _tapFinder(
        tester,
        find.byKey(const ValueKey('history-detail-reuse')),
      );
      expect(find.text('筛分点 1'), findsOneWidget);
      expect(find.text('筛分点 2'), findsNothing);
      expect(_numberText(tester, 'aperture1'), '100');
      expect(_numberText(tester, 'passing1'), '80');
      expect(_result('100 μm'), findsOneWidget);
    },
  );

  testWidgets(
    'unit conversion changes quantity kind and preserves entered basis',
    (tester) async {
      final records = _MemoryRecords();
      await _start(tester, records);
      await _openUnitConversion(tester);
      await _choose(tester, '换算类别', '粒径');
      await _choose(tester, '原单位', 'mm');
      await _choose(tester, '目标单位', 'μm');
      await _number(tester, 'source', '0.1');
      await tester.enterText(find.byKey(const ValueKey('basis-source')), '筛孔');
      await tester.pumpAndSettle();
      expect(find.text('100 μm'), findsOneWidget);
      expect(find.text('结果基准：筛孔'), findsOneWidget);
      await _tap(tester, '保存记录');
      expect(records.rows.single.snapshot.inputs['source'], (
        raw: '0.1',
        unit: 'mm',
        basis: '筛孔',
      ));
      expect(records.rows.single.snapshot.inputs['targetUnit']!.raw, 'μm');
    },
  );

  testWidgets('reagent mass and volume forms calculate in both directions', (
    tester,
  ) async {
    await _start(tester, _MemoryRecords());
    await _tap(tester, '药剂配制与用量');
    await _tap(tester, '按体积计算药剂质量');
    await _number(tester, 'concentration', '3');
    await _number(tester, 'finalVolume', '50');
    expect(find.text('1.5 g'), findsOneWidget);
    await _nav(tester, 'categories');
    await _tap(tester, '按药剂质量计算配制体积');
    await _number(tester, 'concentration', '3');
    await _number(tester, 'reagentMass', '1.5');
    expect(find.text('50 mL'), findsOneWidget);
  });

  testWidgets('swapping conversion units keeps input and live-recalculates', (
    tester,
  ) async {
    final records = _MemoryRecords()..pending = Completer<void>();
    await _start(tester, records);
    await _openUnitConversion(tester);
    final swap = find.byTooltip('互换原单位与目标单位');
    expect(swap, findsOneWidget);
    await _number(tester, 'source', '2');
    await _write(tester, const ValueKey('basis-source'), '样品');
    expect(_result('2000 g'), findsOneWidget);

    await _tapFinder(tester, swap);
    expect(_numberText(tester, 'source'), '2');
    expect(
      find.byKey(const ValueKey(('unit-source', MiningUnit.gram))),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey(('目标单位', MiningUnit.kilogram))),
      findsOneWidget,
    );
    expect(_result('0.002 kg'), findsOneWidget);
    expect(find.text('结果基准：样品'), findsOneWidget);

    await _tap(tester, '保存记录');
    final swapButton = find.ancestor(
      of: swap,
      matching: find.byType(IconButton),
    );
    expect(tester.widget<IconButton>(swapButton).onPressed, isNull);
    records.pending!.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(swapButton).onPressed, isNotNull);
    final inputs = records.rows.single.snapshot.inputs;
    expect(inputs['source'], (raw: '2', unit: 'g', basis: '样品'));
    expect(inputs['targetUnit']?.raw, 'kg');
  });

  testWidgets(
    'input unit changes live-recalculate dry yield without wet-mass buttons',
    (tester) async {
      await _start(tester, _MemoryRecords());
      await _tap(tester, '选矿指标');
      await _tap(tester, '干基产率');
      await _number(tester, 'feed', '100');
      await _number(tester, 'product', '25');
      expect(find.text('25 %'), findsOneWidget);
      final unit = find.byKey(
        const ValueKey(('unit-product', MiningUnit.kilogram)),
      );
      await tester.ensureVisible(unit);
      await tester.tap(unit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('g').last);
      await tester.pumpAndSettle();
      expect(find.text('0.025 %'), findsOneWidget);
      expect(find.text('由湿重折算干重'), findsNothing);
    },
  );

  testWidgets(
    'every remaining formula can be reached and live-calculated from categories',
    (tester) async {
      await _start(tester, _MemoryRecords());
      final cases = {
        '选矿指标': [
          (
            '干基品位',
            {'componentMass': '2', 'drySampleMass': '100'},
            ['basis-componentMass'],
            '2 %',
          ),
          (
            '组分质量',
            {'drySampleMass': '100', 'grade': '2'},
            ['basis-grade'],
            '2 kg',
          ),
          (
            '单产品回收率',
            {
              'feedMass': '100',
              'feedGrade': '2',
              'productMass': '25',
              'productGrade': '5',
            },
            ['shared-component'],
            '62.5 %',
          ),
          (
            '毛重与皮重求净重',
            {'grossMass': '100', 'tareMass': '8'},
            <String>[],
            '92 kg',
          ),
          ('烘干测含水率', {'wetMass': '100', 'dryMass': '92'}, <String>[], '8 %'),
          (
            '按湿基含水率求干重',
            {'wetMass': '100', 'moisture': '8'},
            <String>[],
            '92 kg',
          ),
        ],
        '药剂配制与用量': [
          (
            '质量体积百分浓度',
            {'reagentMass': '1.5', 'finalVolume': '50'},
            <String>[],
            '3 % (m/V)',
          ),
          (
            '按质量分数计算药剂质量',
            {'massFraction': '5', 'solutionMass': '20'},
            <String>[],
            '1000 g',
          ),
          (
            '按干矿单耗计算药剂用量',
            {'dosage': '500', 'dryOreMass': '2'},
            <String>[],
            '1000 g',
          ),
          (
            '按溶液体积计算干矿单耗',
            {'dryOreMass': '2', 'concentration': '5', 'solutionVolume': '4000'},
            <String>[],
            '100 g/t',
          ),
          (
            '按干矿单耗计算溶液体积',
            {'dryOreMass': '2', 'concentration': '5', 'dosage': '100'},
            <String>[],
            '4000 mL',
          ),
        ],
        '矿浆计算': [
          (
            '矿浆固体质量分数',
            {'drySolidsMass': '60', 'liquidMass': '40'},
            <String>[],
            '60 %',
          ),
          (
            '矿浆密度',
            {'slurryMass': '100', 'slurryVolume': '0.05'},
            <String>[],
            '2000 kg/m³',
          ),
          (
            '固体质量浓度',
            {'solidsFraction': '60', 'slurryDensity': '2000'},
            <String>[],
            '1200 kg/m³',
          ),
          (
            '按浓度反算固体质量分数',
            {'solidsConcentration': '1200', 'slurryDensity': '2000'},
            <String>[],
            '60 %',
          ),
          (
            '按目标固体质量分数调水',
            {
              'drySolidsMass': '60',
              'currentWaterMass': '20',
              'targetSolidsFraction': '60',
            },
            <String>[],
            '40 kg',
          ),
        ],
      };
      for (final group in cases.entries) {
        await _tap(tester, group.key);
        for (final (title, numbers, components, result) in group.value) {
          await _tap(tester, title);
          for (final input in numbers.entries) {
            await _number(tester, input.key, input.value);
          }
          for (final field in components) {
            if (title == '干基品位' ||
                title == '组分质量' ||
                field == 'shared-component') {
              await _tap(tester, '添加组分名称');
            }
            await _write(tester, ValueKey(field), 'Cu');
          }
          expect(find.text(result), findsOneWidget, reason: title);
          await _nav(tester, 'categories');
        }
        await _back(tester);
      }
    },
  );

  testWidgets('three recovery denominators preserve selection and raw inputs', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final records = _MemoryRecords();
    await _start(tester, records);
    await _tap(tester, '选矿指标');
    await _tap(tester, '单产品回收率');
    await _tap(tester, '添加组分名称');
    final component = find.byKey(const ValueKey('shared-component'));
    expect(component, findsOneWidget);
    await _write(tester, const ValueKey('shared-component'), 'Cu');
    await _number(tester, 'feedMass', '100');
    await _number(tester, 'feedGrade', '2');
    await _number(tester, 'productMass', '25');
    await _number(tester, 'productGrade', '5');
    expect(_result('62.5 %'), findsOneWidget);
    expect(find.text('结果基准：作业给矿中 Cu 的质量'), findsOneWidget);
    await _tap(tester, '保存记录');
    final operationInputs = records.rows.last.snapshot.inputs;
    expect(operationInputs['feedGrade']?.basis, 'Cu');
    expect(operationInputs['productGrade']?.basis, 'Cu');

    await _tap(tester, '原矿');
    expect(find.text('分母为原矿中目标组分的质量。'), findsOneWidget);
    await _number(tester, 'feedMass', ' 200.00 ');
    expect(_result('31.25 %'), findsOneWidget);
    expect(find.text('结果基准：原矿中 Cu 的质量'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(
      records.rows.last.snapshot.inputs['originalOreMass']?.raw,
      ' 200.00 ',
    );
    expect(records.rows.last.snapshot.results['value']?.value, 31.25);
    final oreInputs = records.rows.last.snapshot.inputs;
    expect(oreInputs['originalOreGrade']?.basis, 'Cu');
    expect(oreInputs['productGrade']?.basis, 'Cu');
    expect(oreInputs['feedGrade'], isNull);

    await _nav(tester, 'categories');
    await _tap(tester, '全部产品基准回收率');
    await _tap(tester, '添加组分名称');
    await _write(tester, const ValueKey('shared-component'), 'Cu');
    await _number(tester, 'productMass1', '25');
    await _number(tester, 'productGrade1', '5');
    await _number(tester, 'productMass2', '75');
    await _number(tester, 'productGrade2', '1');
    expect(_result('62.5 %'), findsOneWidget);
    expect(find.text('结果基准：全部产品中 Cu 的总质量'), findsOneWidget);
    await _tapFinder(tester, find.byKey(const ValueKey('select-product-2')));
    expect(_result('100 %'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.last.snapshot.inputs['selectedProduct2']?.raw, '是');
    expect(tester.takeException(), isNull);
  });

  testWidgets('weighted rows and three-grade results fit a phone screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final records = _MemoryRecords();
    await _start(tester, records);
    await _tap(tester, '选矿指标');
    await _tap(tester, '产品加权品位');
    await _tap(tester, '添加组分名称');
    await _write(tester, const ValueKey('shared-component'), 'Cu');
    await _number(tester, 'productMass1', '2');
    await _number(tester, 'productGrade1', '10');
    await _tap(tester, '添加产品');
    await _number(tester, 'productMass2', '8');
    await _number(tester, 'productGrade2', '5');
    expect(_result('6 %'), findsOneWidget);
    expect(_result('10 kg'), findsOneWidget);
    expect(_result('0.6 kg'), findsOneWidget);
    await _tapFinder(tester, find.byTooltip('移除产品 1'));
    expect(_result('5 %'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.last.snapshot.inputs['productMass1']?.raw, '8');
    expect(records.rows.last.snapshot.inputs['productMass2'], isNull);

    await _nav(tester, 'categories');
    await _tap(tester, '三品位法');
    await _tap(tester, '添加组分名称');
    await _write(tester, const ValueKey('shared-component'), 'Cu');
    await _number(tester, 'feedGrade', '4');
    await _number(tester, 'concentrateGrade', '10');
    await _number(tester, 'tailingsGrade', '2');
    expect(find.text('精矿产率'), findsOneWidget);
    expect(_result('25 %'), findsOneWidget);
    expect(find.text('精矿回收率'), findsOneWidget);
    expect(_result('62.5 %'), findsOneWidget);
    await _number(tester, 'feedGrade', '0');
    await _number(tester, 'tailingsGrade', '0');
    expect(_result('0 %'), findsOneWidget);
    expect(find.text('精矿回收率'), findsNothing);
    expect(find.textContaining('精矿回收率无定义'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.last.snapshot.notes.single, contains('精矿回收率无定义'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('D80 normalizes mixed rows and stores edited sieve apertures', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final records = _MemoryRecords();
    await _start(tester, records);
    await _tap(tester, '粒度分析');
    await _tap(tester, '分位粒径 Dx');

    await _tapSegment(tester, 'sieve-type-1', '筛网目数');
    await _chooseField(tester, const ValueKey(('mesh-1', 100)), '800 目');
    expect(_numberText(tester, 'apertureOverride1'), '18');
    await _number(tester, 'passing1', '40');
    await _chooseField(
      tester,
      const ValueKey(('unit-aperture2', MiningUnit.micrometre)),
      'mm',
    );
    await _number(tester, 'aperture2', '0.020');
    await _number(tester, 'passing2', '60');
    await _tap(tester, '添加筛分行');
    await _tapSegment(tester, 'sieve-type-3', '筛网目数');
    await _chooseField(tester, const ValueKey(('mesh-3', 100)), '600 目');
    expect(_numberText(tester, 'apertureOverride3'), '23');
    await _chooseField(
      tester,
      const ValueKey(('unit-apertureOverride3', MiningUnit.micrometre)),
      'mm',
    );
    await _number(tester, 'apertureOverride3', '0.025');
    await _number(tester, 'passing3', '80');
    await _tap(tester, '添加筛分行');
    await _tapSegment(tester, 'sieve-type-4', '筛网目数');
    await _chooseField(tester, const ValueKey(('mesh-4', 100)), '400 目');
    await _number(tester, 'passing4', '95');

    expect(_result('25 μm'), findsOneWidget);
    expect(_result('600 目'), findsOneWidget);
    await _tapFinder(tester, find.byKey(const ValueKey('show-steps-sheet')));
    expect(find.textContaining('600 目采用筛孔尺寸'), findsOneWidget);
    await _tap(tester, '关闭');

    await _tap(tester, '保存记录');
    final snapshot = records.rows.single.snapshot;
    expect(snapshot.inputs['mesh3']?.raw, '600');
    expect(snapshot.inputs['apertureOverride3'], (
      raw: '0.025',
      unit: 'mm',
      basis: '',
    ));
    expect(snapshot.inputs['effectiveAperture1']?.basis, '参考值');
    expect(snapshot.inputs['effectiveAperture3']?.basis, '手动填写');
    expect(snapshot.inputs['effectiveAperture4']?.basis, '对应表');
    expect(snapshot.results['对应目数']?.value, 600);
    expect(tester.takeException(), isNull);

    await _number(tester, 'passing3', '90');
    expect(_result('600 目'), findsNothing);
    await _tapFinder(tester, find.byKey(const ValueKey('show-steps-sheet')));
    expect(find.textContaining('自然对数轴插值'), findsOneWidget);
    await _tap(tester, '关闭');

    await _tapFinder(tester, find.byTooltip('移除筛分点 2'));
    expect(find.text('筛分点 3'), findsOneWidget);
    expect(find.text('筛分点 4'), findsNothing);
    expect(find.byKey(const ValueKey('number-passing2')), findsNothing);
    expect(_numberText(tester, 'apertureOverride3'), '0.025');
    await _number(tester, 'passing3', '80');
    expect(_result('25 μm'), findsOneWidget);
    await _tapFinder(tester, find.byKey(const ValueKey('show-steps-sheet')));
    expect(find.textContaining('第 2 行：600 目采用筛孔尺寸'), findsOneWidget);
    await _tap(tester, '关闭');
    await _tap(tester, '保存记录');
    final renumbered = records.rows.last.snapshot.inputs;
    expect(renumbered['mesh2']?.raw, '600');
    expect(
      renumbered['apertureOverride2'],
      snapshot.inputs['apertureOverride3'],
    );
    expect(
      renumbered['effectiveAperture2'],
      snapshot.inputs['effectiveAperture3'],
    );
    expect(renumbered['passing2']?.raw, '80');
    expect(renumbered['mesh3']?.raw, '400');
    expect(renumbered['aperture2'], isNull);
    expect(renumbered['mesh4'], isNull);
  });

  testWidgets('mesh conversion supports exact reverse lookup and overrides', (
    tester,
  ) async {
    final records = _MemoryRecords();
    await _start(tester, records);
    await _openUnitConversion(tester);
    await _choose(tester, '换算类别', '粒径');
    await _tapSegment(tester, 'particle-conversion-mode', '目数转尺寸');
    expect(find.byTooltip('互换原单位与目标单位'), findsNothing);
    await _chooseField(tester, const ValueKey(('mesh-source', 100)), '800 目');
    await _choose(tester, '目标单位', 'μm');
    expect(_result('18 μm'), findsOneWidget);

    await _tapSegment(tester, 'particle-conversion-mode', '尺寸查目数');
    expect(find.byTooltip('互换原单位与目标单位'), findsNothing);
    await _number(tester, 'source', '24');
    expect(find.textContaining('没有唯一对应的目数'), findsOneWidget);
    await _tap(tester, '填写 600 或 800 目的实测筛孔');
    await _number(tester, 'sourceApertureOverride', '24');
    expect(_result('600 目'), findsOneWidget);
    expect(_result('24 μm'), findsOneWidget);
    await _tap(tester, '保存记录');
    expect(records.rows.single.snapshot.results['value'], (
      value: 600.0,
      unit: '目',
      basis: '',
    ));

    await _number(tester, 'source', '18');
    await _number(tester, 'sourceApertureOverride', '18');
    expect(find.textContaining('没有唯一对应的目数'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'successful use ranks a favorite and history restores its inputs across 4 tabs',
    (tester) async {
      final records = _MemoryRecords();
      await _start(tester, records, showCategories: false);
      expect(
        find.byKey(const ValueKey('recommended-tool-dry_mass_yield')),
        findsNothing,
      );
      await _tapFinder(
        tester,
        find.byKey(const ValueKey('home-browse-categories')),
      );
      await _tap(tester, '选矿指标');
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('选矿指标')),
        findsOneWidget,
      );
      expect(find.text('计算产率、品位、回收率与样品质量。'), findsOneWidget);
      await _tapFinder(
        tester,
        find.byKey(const ValueKey('category-favorite-dry_mass_yield')),
      );
      expect(find.byTooltip('移除收藏：干基产率'), findsOneWidget);
      expect(find.byKey(const ValueKey('number-feed')), findsNothing);
      await _tapFinder(
        tester,
        find.byKey(const ValueKey('category-tool-dry_mass_yield')),
      );
      expect(find.byKey(const ValueKey('number-feed')), findsOneWidget);
      await _nav(tester, 'home');
      expect(
        find.byKey(const ValueKey('favorites-tool-dry_mass_yield')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('recommended-tool-dry_mass_yield')),
        findsNothing,
      );

      await _tapFinder(
        tester,
        find.byKey(const ValueKey('favorites-tool-dry_mass_yield')),
      );
      await _nav(tester, 'history');
      expect(find.textContaining('暂无计算记录'), findsOneWidget);
      await _nav(tester, 'calculator');
      await _number(tester, 'feed', ' 100.000 ');
      await _number(tester, 'product', '25');
      await _tap(tester, '保存记录');
      await _tap(tester, '查看历史');
      await _tapFinder(tester, find.byKey(const ValueKey('history-detail-1')));
      expect(find.text('来源：干基产率'), findsOneWidget);
      expect(find.text('公式版本：1'), findsOneWidget);
      await _tapFinder(
        tester,
        find.byKey(const ValueKey('history-detail-reuse')),
      );
      expect(_numberText(tester, 'feed'), ' 100.000 ');
      expect(_numberText(tester, 'product'), '25');
      expect(find.text('25 %'), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-history')), findsOneWidget);
      await _tap(tester, '保存记录');

      await _nav(tester, 'home');
      final lastUsed = find.byKey(
        const ValueKey('last-used-tool-dry_mass_yield'),
      );
      await tester.scrollUntilVisible(
        lastUsed,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(lastUsed, findsOneWidget);
      expect(
        find.byKey(const ValueKey('recommended-tool-dry_mass_yield')),
        findsNothing,
      );
      expect(find.text('使用其他计算器后，会按频率推荐在这里。'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MiningAssistant)),
      );
      expect(container.read(toolActivityProvider).ranked, [
        (id: 'dry_mass_yield', count: 1),
      ]);
      final favStar = find.byKey(
        const ValueKey('favorites-favorite-dry_mass_yield'),
      );
      await tester.scrollUntilVisible(
        favStar,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await _tapFinder(tester, favStar);
      expect(
        find.byKey(const ValueKey('favorites-tool-dry_mass_yield')),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        lastUsed,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(lastUsed, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('empty size-to-mesh conversion stays pending without an error', (
    tester,
  ) async {
    await _start(tester, _MemoryRecords());
    await _openUnitConversion(tester);
    await _choose(tester, '换算类别', '粒径');
    await _tapSegment(tester, 'particle-conversion-mode', '尺寸查目数');
    expect(find.textContaining('没有唯一对应的目数'), findsNothing);
    expect(find.text('输入参数后实时显示计算结果'), findsOneWidget);
    await _number(tester, 'source', 'abc');
    expect(find.textContaining('请输入有效的有限数值'), findsOneWidget);
  });

  testWidgets('Dx reports invalid later fields before missing earlier rows', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _start(tester, _MemoryRecords());
    await _tap(tester, '粒度分析');
    await _tap(tester, '分位粒径 Dx');
    await _number(tester, 'aperture2', '100');
    await _number(tester, 'passing2', 'abc');
    expect(find.text('累计筛下率 2：请输入有效的有限数值。'), findsOneWidget);
    await _number(tester, 'passing2', '-5');
    expect(find.text('累计筛下率 2：数值不能为负。'), findsOneWidget);
    await _tapSegment(tester, 'sieve-type-1', '筛网目数');
    await _chooseField(tester, const ValueKey(('mesh-1', 100)), '600 目');
    expect(find.text('累计筛下率 2：数值不能为负。'), findsOneWidget);
    await _number(tester, 'passing2', '');
    await _number(tester, 'apertureOverride1', '0');
    expect(find.text('第 1 行实测筛孔：筛孔尺寸必须大于零。'), findsOneWidget);
  });
}

Future<void> _openUnitConversion(WidgetTester tester) async {
  final tile = find.byKey(const ValueKey('auxiliary-tool-unit_conversion'));
  await tester.scrollUntilVisible(
    tile,
    150,
    scrollable: find
        .descendant(
          of: find.byType(CategoryPage),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

Future<void> _start(
  WidgetTester tester,
  _MemoryRecords records, {
  bool showCategories = true,
}) async {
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
  if (showCategories) await _nav(tester, 'categories');
}

Future<void> _nav(WidgetTester tester, String destination) =>
    _tapFinder(tester, find.byKey(ValueKey('nav-$destination')));

Future<void> _tap(WidgetTester tester, String text) =>
    _tapFinder(tester, find.text(text));

Future<void> _tapSegment(WidgetTester tester, String key, String label) =>
    _tapFinder(
      tester,
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.text(label),
      ),
    );

Future<void> _tapFinder(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.byType(BackButton));
  await tester.pumpAndSettle();
}

Future<void> _number(WidgetTester tester, String id, String text) =>
    _write(tester, ValueKey('number-$id'), text);

Future<void> _write(WidgetTester tester, Key key, String text) async {
  final target = find.byKey(key);
  await tester.ensureVisible(target);
  await tester.enterText(target, text);
  await tester.pumpAndSettle();
}

String _numberText(WidgetTester tester, String id) => tester
    .widget<TextField>(find.byKey(ValueKey('number-$id')))
    .controller!
    .text;

Future<void> _choose(WidgetTester tester, String field, String choice) async {
  await _tap(tester, field);
  await tester.tap(find.text(choice).last);
  await tester.pumpAndSettle();
}

Future<void> _chooseField(
  WidgetTester tester,
  Key fieldKey,
  String choice,
) async {
  await _tapFinder(tester, find.byKey(fieldKey));
  await tester.tap(find.text(choice).last);
  await tester.pumpAndSettle();
}

Finder _result(String text) => find.byWidgetPredicate(
  (widget) => widget is SelectableText && widget.data == text,
);

class _MemoryRecords implements RecordRepository {
  final rows = <SavedCalculation>[];
  final _changes = StreamController<List<SavedCalculation>>.broadcast();
  Completer<void>? pending;
  int attempts = 0;

  @override
  Future<int> append(CalculationSnapshot snapshot) async {
    attempts++;
    await pending?.future;
    final id = rows.length + 1;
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
