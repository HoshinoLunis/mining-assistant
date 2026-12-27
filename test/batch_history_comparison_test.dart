import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/batch_balance_snapshot.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/data/local/app_database.dart';
import 'package:mining_assistant/presentation/batch_comparison_page.dart';
import 'package:mining_assistant/presentation/calculator_catalog.dart';
import 'package:mining_assistant/presentation/calculator_page.dart';
import 'package:mining_assistant/presentation/history_page.dart';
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

BatchBalanceReport _batch(double a, double b, {double w = 50}) =>
    calculateBatchTestBalanceV2(
      components: const [BatchComponentSpec(id: 'c1', name: 'Au')],
      products: [
        (
          name: 'C',
          role: BatchProductRole.concentrate,
          mass: Measurement(w, MiningUnit.gram, basis: dryMassBasis),
          grades: {'c1': Measurement(a, MiningUnit.percent)},
        ),
        (
          name: 'T',
          role: BatchProductRole.tailings,
          mass: Measurement(50, MiningUnit.gram, basis: dryMassBasis),
          grades: {'c1': Measurement(b, MiningUnit.percent)},
        ),
      ],
    );
SavedCalculation _saved(int id, BatchBalanceReport report) => (
  id: id,
  snapshot: CalculationSnapshot(
    formulaId: 'batch_test_balance',
    formulaVersion: '2',
    calculatedAt: DateTime(2026),
    inputs: const {},
    results: const {'value': (value: 50, unit: '%', basis: '')},
    metadataJson: encodeBatchBalanceMetadata(report),
  ),
);

// v0.8.0 wrote labels in display order but kept controller IDs in the
// report and grade keys. Simulate both dropped and re-added components.
CalculationSnapshot _legacyV2(String first, String second) {
  final report = calculateBatchTestBalanceV2(
    components: [
      BatchComponentSpec(id: first, name: 'Cu'),
      BatchComponentSpec(id: second, name: 'Zn', isImpurity: true),
    ],
    products: [
      (
        name: 'A',
        role: BatchProductRole.concentrate,
        mass: Measurement(50, MiningUnit.gram, basis: dryMassBasis),
        grades: {
          first: Measurement(10, MiningUnit.percent),
          second: Measurement(300, MiningUnit.gradeGramsPerTonne),
        },
      ),
      (
        name: 'B',
        role: BatchProductRole.tailings,
        mass: Measurement(0, MiningUnit.gram, basis: dryMassBasis),
        grades: {
          first: Measurement(2, MiningUnit.percent),
          second: Measurement(0.04, MiningUnit.percent),
        },
      ),
    ],
  );
  final metadata = report.toJson();
  final zeroRow = (metadata['productRows'] as List).last as Map;
  for (final metric in (zeroRow['metrics'] as Map).values) {
    metric['grade'] = 0.0;
  }
  RecordedInput text(String value) => (raw: value, unit: '', basis: '');
  return CalculationSnapshot(
    formulaId: 'batch_test_balance',
    formulaVersion: '2',
    calculatedAt: DateTime.utc(2026, 12, 26),
    inputs: {
      'batchCompCount': text('2'),
      'batchCompName1': text(' Cu '),
      'batchCompName2': text('Zn'),
      'batchCompImpurity1': text('否'),
      'batchCompImpurity2': text('是'),
      for (final i in [1, 2]) ...{
        'batchRole$i': text(i == 1 ? '精矿' : '尾矿'),
        'batchMass$i': (
          raw: i == 1 ? '50.0' : '0',
          unit: 'g',
          basis: dryMassBasis,
        ),
        'batchGrade_p${i}_$first': (
          raw: i == 1 ? '10.00' : '2',
          unit: '%',
          basis: 'Cu',
        ),
        'batchGrade_p${i}_$second': (
          raw: i == 1 ? '300' : '0.040',
          unit: i == 1 ? 'g/t' : '%',
          basis: 'Zn',
        ),
      },
    },
    results: const {'精矿产率': (value: 100, unit: '%', basis: '全部产品合计干重')},
    metadataJson: jsonEncode(metadata),
  );
}

void main() {
  test('v2 sparse IDs remap without rewriting the frozen snapshot', () {
    for (final (first, second) in [('c2', 'c3'), ('c1', 'c3'), ('c2', 'c5')]) {
      final snapshot = _legacyV2(first, second);
      final report = decodeBatchBalanceReport(snapshot)!;
      expect(report.productRows.last.metrics[second]!.grade, 400);
      expect(report.totalRow.metrics[second]!.grade, 300);
      final inputs = batchInputsForRead(snapshot, report: report);
      expect(inputs['batchGrade_p1_c1']!.raw, '10.00');
      expect(inputs['batchGrade_p2_c2']!.raw, '0.040');
      expect(inputs['batchGrade_p2_c2']!.unit, '%');
      expect(snapshot.inputs['batchGrade_p1_$second']!.raw, '300');
      expect(snapshot.inputs.containsKey('batchGrade_p2_c3'), second == 'c3');
    }
  });

  testWidgets(
    '0.8.0 sparse grades restore their original units, names and flags',
    (t) async {
      _desktop(t);
      await t.pumpWidget(
        ProviderScope(
          overrides: [recordRepositoryProvider.overrideWithValue(_records())],
          child: MaterialApp(
            home: CalculatorPage(
              calculatorForId('batch_test_balance')!,
              initialSnapshot: _legacyV2('c2', 'c3'),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      String raw(String id) => t.widget<TextField>(_key(id)).controller!.text;
      expect(raw('text-batchCompName_c1'), ' Cu ');
      expect(raw('number-batchGrade_1_c1'), '10.00');
      expect(raw('number-batchGrade_1_c2'), '300');
      expect(raw('number-batchGrade_2_c2'), '0.040');
      expect(
        t.widget<FilterChip>(_key('batch-comp-impurity-c2')).selected,
        isTrue,
      );
      expect(
        find.byKey(
          const ValueKey((
            'unit-batchGrade_1_c2',
            MiningUnit.gradeGramsPerTonne,
          )),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('请核对'), findsNothing);
    },
  );
  testWidgets('delete first of three components then save and reuse', (
    t,
  ) async {
    _desktop(t);
    final repo = _records();
    final calc = calculatorForId('batch_test_balance')!;
    Widget wrap([CalculationSnapshot? snap]) => ProviderScope(
      overrides: [recordRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: CalculatorPage(
          calc,
          key: ValueKey(snap == null),
          initialSnapshot: snap,
        ),
      ),
    );
    await t.pumpWidget(wrap());
    await t.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await t.tap(_key('batch-add-component'));
      await t.pumpAndSettle();
    }
    await t.tap(_key('batch-comp-remove-c1'));
    await t.pumpAndSettle();
    for (final e in {
      'text-batchCompName_c2': 'Cu',
      'text-batchCompName_c3': 'Zn',
      'number-batchMass1': '25',
      'number-batchMass2': '75',
      'number-batchGrade_1_c2': '10',
      'number-batchGrade_1_c3': '20',
      'number-batchGrade_2_c2': '2',
      'number-batchGrade_2_c3': '4',
    }.entries) {
      await t.enterText(_key(e.key), e.value);
      await t.pumpAndSettle();
    }
    await t.tap(find.text('保存记录').first);
    await t.pumpAndSettle();
    final snap = (await t.runAsync(() async {
      final db = AppDatabase(NativeDatabase.memory());
      try {
        await db.append(repo.rows.single.snapshot);
        final stored = (await db.readAll()).single.snapshot;
        expect(stored.inputs, repo.rows.single.snapshot.inputs);
        expect(stored.metadataJson, repo.rows.single.snapshot.metadataJson);

        return stored;
      } finally {
        await db.close();
      }
    }))!;

    await t.pumpWidget(wrap(snap));
    await t.pumpAndSettle();
    String raw(String s) => t.widget<TextField>(_key(s)).controller!.text;
    expect(snap.inputs['batchGrade_p1_c1']!.basis, 'Cu');
    expect(snap.inputs['batchGrade_p1_c2']!.basis, 'Zn');
    expect(snap.inputs.containsKey('batchGrade_p1_c3'), isFalse);
    final fields = [
      for (var c = 1; c <= 2; c++)
        [
          raw('text-batchCompName_c$c'),
          raw('number-batchGrade_1_c$c'),
          raw('number-batchGrade_2_c$c'),
        ],
    ];

    expect(fields, [
      ['Cu', '10', '2'],
      ['Zn', '20', '4'],
    ]);
  });
  testWidgets('measured grade exactly 5% relative difference', (t) async {
    _desktop(t);
    await t.pumpWidget(
      ProviderScope(
        overrides: [recordRepositoryProvider.overrideWithValue(_records())],
        child: MaterialApp(
          home: BatchComparisonPage(
            records: [_saved(1, _batch(2.1, 2.1)), _saved(2, _batch(3, 3))],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(_key('compare-measured-au'), '2');
    await t.pumpAndSettle();
    final field = find.text('+5 %');
    final color = t.widget<Text>(field).style!.color;
    final error = Theme.of(t.element(field)).colorScheme.onErrorContainer;

    expect(color, isNot(error));
    expect(t.widget<Text>(find.text('+50 %')).style!.color, error);
  });

  testWidgets('zero measured grade shows undefined in comparison', (t) async {
    _desktop(t);
    await t.pumpWidget(
      ProviderScope(
        overrides: [recordRepositoryProvider.overrideWithValue(_records())],
        child: MaterialApp(
          home: BatchComparisonPage(
            records: [_saved(1, _batch(10, 2)), _saved(2, _batch(0, 0))],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(_key('compare-measured-au'), '0');
    await t.pumpAndSettle();
    expect(find.text('无定义'), findsNWidgets(2));
  });
  testWidgets('360x640 batch form with keyboard', (t) async {
    _desktop(t);
    t.view.physicalSize = const Size(360, 640);
    await t.pumpWidget(
      ProviderScope(
        overrides: [recordRepositoryProvider.overrideWithValue(_records())],
        child: MaterialApp(
          home: CalculatorPage(calculatorForId('batch_test_balance')!),
        ),
      ),
    );
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('invalid measured grade should be rejected at the input', (
    t,
  ) async {
    _desktop(t);
    await t.pumpWidget(
      ProviderScope(
        overrides: [recordRepositoryProvider.overrideWithValue(_records())],
        child: MaterialApp(
          home: BatchComparisonPage(
            records: [_saved(1, _batch(10, 2)), _saved(2, _batch(0, 0))],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final field = _key('compare-measured-au');
    final button = _key('batch-compare-export-xlsx');
    for (final raw in ['101', '-1', 'abc', 'NaN', '1e-500']) {
      await t.enterText(field, raw);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).decoration!.errorText, isNotNull);
      expect(t.widget<FilledButton>(button).onPressed, isNull);
    }
    for (final raw in ['100', '0', '']) {
      await t.enterText(field, raw);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).decoration!.errorText, isNull);
      expect(t.widget<FilledButton>(button).onPressed, isNotNull);
    }
  });
  testWidgets('cross tab search with 25 hits must not claim exactly 20', (
    t,
  ) async {
    _desktop(t);
    final repo = _records()
      ..rows.addAll([
        for (int id = 1; id <= 25; id++) _saved(id, _batch(10, 2)),
      ]);
    await t.pumpWidget(
      ProviderScope(
        overrides: [recordRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: HistoryPage()),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(_key('history-search'), '批次');
    await t.pumpAndSettle();
    final hint = find.textContaining('另有');

    expect(t.widget<Text>(hint).data, contains('另有 25 条'));
    for (int i = 26; i <= 56; i++) {
      await repo.append(_saved(i, _batch(10, 2)).snapshot);
    }
    await t.pumpAndSettle();
    expect(t.widget<Text>(hint).data, contains('至少 51 条'));
  });
}
