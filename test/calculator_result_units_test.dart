import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/presentation/calculator_catalog.dart';
import 'package:mining_assistant/presentation/calculator_page.dart';
import 'package:mining_assistant/presentation/copy_result_button.dart';
import 'package:mining_core/mining_core.dart';

void main() {
  const cases =
      <
        String,
        ({String key, Map<MiningUnit, String> choices, MiningUnit initial})
      >{
        'reagent_consumption': (
          key: 'value',
          initial: MiningUnit.gram,
          choices: {
            MiningUnit.milligram: '1000000 mg',
            MiningUnit.gram: '1000 g',
            MiningUnit.kilogram: '1 kg',
            MiningUnit.tonne: '0.001 t',
          },
        ),
        'final_volume_from_mass': (
          key: 'value',
          initial: MiningUnit.millilitre,
          choices: {
            MiningUnit.millilitre: '50 mL',
            MiningUnit.litre: '0.05 L',
            MiningUnit.cubicMetre: '<0.001 m³',
          },
        ),
        'particle_size_d80': (
          key: 'D80',
          initial: MiningUnit.micrometre,
          choices: {
            MiningUnit.micrometre: '74 μm',
            MiningUnit.millimetre: '0.074 mm',
          },
        ),
        'slurry_density': (
          key: 'value',
          initial: MiningUnit.densityKgM3,
          choices: {
            MiningUnit.densityKgM3: '2000 kg/m³',
            MiningUnit.densityGcm3: '2 g/cm³',
            MiningUnit.densityKgL: '2 kg/L',
          },
        ),
        'solids_mass_concentration': (
          key: 'value',
          initial: MiningUnit.concentrationKgM3,
          choices: {
            MiningUnit.concentrationMgL: '1200000 mg/L',
            MiningUnit.concentrationGL: '1200 g/L',
            MiningUnit.concentrationKgM3: '1200 kg/m³',
            MiningUnit.percentMassVolume: '120 % (m/V)',
          },
        ),
        'dry_mass_yield': (
          key: 'value',
          initial: MiningUnit.percent,
          choices: {
            MiningUnit.fraction: '0.25 kg/kg',
            MiningUnit.percent: '25 %',
          },
        ),
        'dosage_from_volume': (
          key: '干矿药剂单耗',
          initial: MiningUnit.gramsPerDryTonne,
          choices: {
            MiningUnit.gramsPerDryTonne: '100 g/t',
            MiningUnit.milligramsPerDryKg: '100 mg/kg',
            MiningUnit.kilogramsPerDryTonne: '0.1 kg/t',
          },
        ),
      };

  for (final entry in cases.entries) {
    final id = entry.key;
    final (key: key, choices: choices, initial: initial) = entry.value;
    testWidgets('$id offers and switches only its quantity units', (
      tester,
    ) async {
      await _open(tester, id);
      await _example(tester);
      expect(_unitMenu(key), findsOneWidget);
      await _tap(tester, _unitMenu(key));
      final items = _resultMenuItems(tester);
      expect(
        items.map((item) => item.key),
        choices.keys.map((unit) => _chipKey(key, unit)),
      );
      expect(
        tester
            .widget<CheckedPopupMenuItem<MiningUnit>>(_chip(key, initial))
            .checked,
        isTrue,
      );
      await _tap(tester, _chip(key, initial));
      expect(_result(choices[initial]!), findsOneWidget);
      for (final unit in [...choices.keys, initial]) {
        await _selectUnit(tester, key, unit);
        expect(_result(choices[unit]!), findsOneWidget);
        await _tap(tester, _unitMenu(key));
        expect(
          tester
              .widget<CheckedPopupMenuItem<MiningUnit>>(_chip(key, unit))
              .checked,
          isTrue,
        );
        await _tap(tester, _chip(key, unit));
      }
      if (id == 'particle_size_d80') {
        expect(_result('200 目'), findsOneWidget);
        expect(find.bySemanticsLabel('对应目数输出单位'), findsNothing);
      }
    });
  }

  testWidgets('weighted grade results switch independently on a 360×640 view', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _open(tester, 'weighted_grade');
    await _example(tester);

    const grade = '加权品位';
    const total = '干产品总质量';
    const component = '目标组分总质量';
    expect(find.bySemanticsLabel('加权品位输出单位'), findsOneWidget);
    await _selectUnit(tester, grade, MiningUnit.fraction);
    expect(_result('0.06 kg/kg'), findsOneWidget);
    expect(_result('10 kg'), findsOneWidget);
    expect(_result('0.6 kg'), findsOneWidget);
    await _selectUnit(tester, total, MiningUnit.tonne);
    await _selectUnit(tester, component, MiningUnit.gram);
    expect(_result('0.06 kg/kg'), findsOneWidget);
    expect(_result('0.01 t'), findsOneWidget);
    expect(_result('600 g'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('show-steps-sheet')));
    expect(_result('加权品位单位换算：6 % = 0.06 kg/kg。'), findsOneWidget);
    expect(_result('干产品总质量单位换算：10 kg = 0.01 t。'), findsOneWidget);
    expect(_result('目标组分总质量单位换算：0.6 kg = 600 g。'), findsOneWidget);
    await _tap(tester, find.text('关闭'));

    await _selectUnit(tester, total, MiningUnit.kilogram);
    expect(_result('10 kg'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('show-steps-sheet')));
    expect(find.textContaining('干产品总质量单位换算'), findsNothing);
    await _tap(tester, find.text('关闭'));
    expect(_result('600 g'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unit conversion uses the target from its form', (tester) async {
    await _open(tester, 'unit_conversion');
    await _example(tester);
    expect(_result('100 μm'), findsOneWidget);
    expect(_resultMenus(tester), isEmpty);
  });

  testWidgets('a failed conversion preserves the active result and unit', (
    tester,
  ) async {
    await _open(tester, 'reagent_consumption');
    await _number(tester, 'dosage', '1e306');
    await _number(tester, 'dryOreMass', '1');
    await _selectUnit(tester, 'value', MiningUnit.kilogram);
    expect(_result('1e+303 kg'), findsOneWidget);
    await _selectUnit(tester, 'value', MiningUnit.milligram);
    expect(find.widgetWithText(SnackBar, '数值超出可表示范围。'), findsOneWidget);
    await _tap(tester, _unitMenu('value'));
    expect(
      tester
          .widget<CheckedPopupMenuItem<MiningUnit>>(
            _chip('value', MiningUnit.kilogram),
          )
          .checked,
      isTrue,
    );
    await _tap(tester, _chip('value', MiningUnit.kilogram));
    expect(_result('1e+303 kg'), findsOneWidget);
  });

  testWidgets('precision, steps sheet and clipboard follow the result view', (
    tester,
  ) async {
    final container = await _open(tester, 'reagent_consumption');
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
    await _number(tester, 'dosage', '617.283945');
    await _number(tester, 'dryOreMass', '2');
    await tester.pump(const Duration(milliseconds: 600));

    await _tap(tester, find.byKey(const ValueKey('show-steps-sheet')));
    final step = find.byWidgetPredicate(
      (widget) =>
          widget is SelectableText && widget.data!.startsWith('药剂消耗量 ='),
    );
    expect(step, findsOneWidget);
    final originalStep = tester.widget<SelectableText>(step).data;
    expect(originalStep, endsWith('≈ 1234.568 g。'));
    await _tap(tester, find.text('关闭'));

    await _selectUnit(tester, 'value', MiningUnit.kilogram);
    expect(_result('1.235 kg'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('show-steps-sheet')));
    expect(_result(originalStep!), findsOneWidget);
    expect(_result('单位换算：1234.568 g ≈ 1.235 kg。'), findsOneWidget);
    await _tap(tester, find.text('关闭'));

    await _precision(tester, 6);
    expect(_result('1.234568 kg'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('show-steps-sheet')));
    expect(_result('单位换算：1234.56789 g ≈ 1.234568 kg。'), findsOneWidget);
    await _tap(tester, find.text('关闭'));

    await _tap(tester, find.byKey(const ValueKey('copy-result-button')));
    expect(clipboard.single.split('\n')[1], '1.234568 kg');

    for (var round = 0; round < 2; round++) {
      await _selectUnit(tester, 'value', MiningUnit.tonne);
      expect(_result('0.001235 t'), findsOneWidget);
      await _selectUnit(tester, 'value', MiningUnit.gram);
      expect(_result('1234.56789 g'), findsOneWidget);
      await _selectUnit(tester, 'value', MiningUnit.kilogram);
      expect(_result('1.234568 kg'), findsOneWidget);
    }
    await _precision(tester, 0);
    await _selectUnit(tester, 'value', MiningUnit.tonne);
    expect(_result('<1 t'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('show-steps-sheet')));
    expect(_result('单位换算：1235 g < 1 t。'), findsOneWidget);
    await _tap(tester, find.text('关闭'));
    expect(container.read(toolActivityProvider).ranked, [
      (id: 'reagent_consumption', count: 1),
    ]);
  });

  testWidgets('save freezes unrounded values and history reuses inputs', (
    tester,
  ) async {
    final records = _Records()..pending = Completer<void>();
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
    await _tap(tester, find.byKey(const ValueKey('nav-categories')));
    await tester.enterText(
      find.byKey(const ValueKey('tool-search')),
      '按干矿单耗计算药剂用量',
    );
    await tester.pumpAndSettle();
    await _tap(
      tester,
      find.byKey(const ValueKey('search-tool-reagent_consumption')),
    );
    await _number(tester, 'dosage', ' 617.2839450 ');
    await _number(tester, 'dryOreMass', '2');
    final copy = find.byType(CopyResultButton);
    final original = tester.widget<CopyResultButton>(copy).snapshot;
    await _selectUnit(tester, 'value', MiningUnit.kilogram);
    await _tap(tester, find.text('保存记录'));
    expect(find.text('保存中…'), findsOneWidget);
    expect(_resultMenus(tester), hasLength(1));
    expect(_resultMenus(tester).every((menu) => !menu.enabled), isTrue);

    records.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('已保存'), findsOneWidget);
    final saved = records.rows.single.snapshot;
    final originalValue = original.results['value']!;
    final expected = Measurement(
      originalValue.value,
      MiningUnit.gram,
    ).inUnit(MiningUnit.kilogram);
    expect(saved.results['value'], (
      value: expected.value,
      unit: 'kg',
      basis: originalValue.basis,
    ));
    expect(saved.results['value']!.value, isNot(1.235));
    expect(saved.formulaId, original.formulaId);
    expect(saved.formulaVersion, original.formulaVersion);
    expect(saved.calculatedAt, original.calculatedAt);
    expect(saved.inputs, original.inputs);
    expect(saved.notes, original.notes);

    await _selectUnit(tester, 'value', MiningUnit.milligram);
    expect(_result('1234567.89 mg'), findsOneWidget);
    expect(
      tester.widget<CopyResultButton>(copy).snapshot.results['value']!.unit,
      'mg',
    );
    expect(find.text('已保存'), findsOneWidget);
    expect(find.text('保存记录'), findsNothing);
    expect(records.rows.single.snapshot, same(saved));

    await _tap(tester, find.text('查看历史'));
    await _tap(tester, find.byKey(const ValueKey('history-detail-1')));
    expect(find.textContaining('1.235 kg'), findsOneWidget);
    expect(_resultMenus(tester), isEmpty);
    expect(tester.widget<CopyResultButton>(copy).snapshot, same(saved));
    await _tap(tester, find.text('带入输入'));
    expect(
      tester.widget<TextField>(_numberField('dosage')).controller!.text,
      ' 617.2839450 ',
    );
    expect(_result('1234.568 g'), findsOneWidget);
    expect(records.rows, hasLength(1));
  });

  testWidgets('editing and clearing restore default output units', (
    tester,
  ) async {
    await _open(tester, 'reagent_consumption');
    await _example(tester);
    await _selectUnit(tester, 'value', MiningUnit.kilogram);
    await _number(tester, 'dosage', '800');
    expect(_result('1600 g'), findsOneWidget);
    await _selectUnit(tester, 'value', MiningUnit.tonne);
    await _tap(tester, find.byKey(const ValueKey('calc-clear-inputs')));
    expect(_resultMenus(tester), isEmpty);
    await _example(tester);
    expect(_result('1000 g'), findsOneWidget);
    await _tap(tester, _unitMenu('value'));
    expect(
      tester
          .widget<CheckedPopupMenuItem<MiningUnit>>(
            _chip('value', MiningUnit.gram),
          )
          .checked,
      isTrue,
    );
  });
}

Future<ProviderContainer> _open(WidgetTester tester, String id) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [recordRepositoryProvider.overrideWithValue(_Records())],
      child: MaterialApp(home: CalculatorPage(calculatorForId(id)!)),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(CalculatorPage)));
}

Future<void> _example(WidgetTester tester) async {
  await _tap(tester, find.byKey(const ValueKey('dock-fill-example')));
}

Future<void> _precision(WidgetTester tester, int places) async {
  await _tap(tester, find.byTooltip('显示小数位数'));
  await _tap(tester, find.text('$places 位小数'));
}

Finder _numberField(String id) => find.byKey(ValueKey('number-$id'));

Future<void> _number(WidgetTester tester, String id, String input) async {
  final field = _numberField(id);
  await tester.ensureVisible(field);
  await tester.enterText(field, input);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

ValueKey<(String, MiningUnit)> _chipKey(String key, MiningUnit unit) =>
    ValueKey(('result-unit-$key', unit));

Finder _chip(String key, MiningUnit unit) => find.byKey(_chipKey(key, unit));

Finder _unitMenu(String key) => find.byKey(ValueKey('result-unit-menu-$key'));

Future<void> _selectUnit(
  WidgetTester tester,
  String key,
  MiningUnit unit,
) async {
  await _tap(tester, _unitMenu(key));
  await _tap(tester, _chip(key, unit));
}

Iterable<CheckedPopupMenuItem<MiningUnit>> _resultMenuItems(
  WidgetTester tester,
) => tester
    .widgetList<CheckedPopupMenuItem<MiningUnit>>(
      find.byType(CheckedPopupMenuItem<MiningUnit>),
    )
    .where((item) => item.key is ValueKey<(String, MiningUnit)>);

Iterable<PopupMenuButton<MiningUnit>> _resultMenus(WidgetTester tester) =>
    tester.widgetList<PopupMenuButton<MiningUnit>>(
      find.byType(PopupMenuButton<MiningUnit>),
    );

Finder _result(String text) => find.byWidgetPredicate(
  (widget) => widget is SelectableText && widget.data == text,
);

class _Records implements RecordRepository {
  final rows = <SavedCalculation>[];
  final _changes = StreamController<List<SavedCalculation>>.broadcast();
  Completer<void>? pending;

  @override
  Future<int> append(CalculationSnapshot snapshot) async {
    await pending?.future;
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
