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
import 'package:mining_assistant/presentation/history_page.dart';
import 'package:mining_assistant/presentation/mining_widgets.dart';

void main() {
  test('history day labels use calendar days and keep future dates explicit', () {
    final now = DateTime(2026, 3, 10, 0, 30);
    expect(dayGroupLabel(DateTime(2026, 3, 10, 23, 30), now), '今天');
    // A short (DST-sized) 23-hour wall-clock spacing still crosses one calendar
    // day, so the label must not truncate to 今天.
    expect(dayGroupLabel(DateTime(2026, 3, 9, 23, 30), now), '昨天');
    expect(dayGroupLabel(DateTime(2026, 3, 1, 9), now), '2026-03-01');
    expect(dayGroupLabel(DateTime(2026, 3, 12, 9), now), '2026-03-12');
  });

  testWidgets(
    'legacy conversion history uses current precision and preserves raw input',
    (tester) async {
      final record = CalculationSnapshot(
        formulaId: 'unit.mass',
        formulaVersion: '1',
        calculatedAt: DateTime(2026, 11, 25, 9, 12, 7, 456, 789),
        inputs: {'mass': (raw: ' 0.123456789 ', unit: 'kg', basis: '干矿')},
        results: {'value': (value: 123.456789, unit: 'g', basis: '干矿')},
      );
      final store = await _openHistory(tester, record);
      expect(find.text('123.457 g'), findsOneWidget);
      expect(find.text('0.123456789 kg'), findsOneWidget);
      expect(find.text('2026-11-25 09:12'), findsOneWidget);
      final search = find.byKey(const ValueKey('history-search'));
      await tester.enterText(search, '2026-11-25 09:12:07');
      await tester.pumpAndSettle();
      expect(_recordDetail(1), findsOneWidget);
      await store.setDecimalPlaces('unit_conversion', 2);
      await tester.pumpAndSettle();
      expect(find.text('123.46 g'), findsOneWidget);

      await _tap(tester, _recordDetail(1));
      expect(find.text('计算时间：2026-11-25 09:12:07'), findsOneWidget);
      expect(find.textContaining('.456789'), findsNothing);
      expect(find.text('原数值：「 0.123456789 」 kg\n基准：干矿'), findsOneWidget);
      expect(find.text('123.46 g\n结果基准：干矿'), findsOneWidget);
      final inputCard = find.widgetWithText(MiningSurface, '原始输入');
      final resultCard = find.widgetWithText(MiningSurface, '保存结果');
      expect(inputCard, findsOneWidget);
      expect(resultCard, findsOneWidget);
      for (final card in [inputCard, resultCard]) {
        expect(
          find.descendant(of: card, matching: find.byType(SelectableText)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.byType(Divider)),
          findsOneWidget,
        );
      }
      await store.setDecimalPlaces('unit_conversion', 6);
      await tester.pumpAndSettle();
      expect(find.text('123.456789 g\n结果基准：干矿'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('history-detail-reuse')));
      expect(_fieldText(tester, 'number-source'), ' 0.123456789 ');
    },
  );

  for (final (feed, product, summary) in [
    (' 03.000 ', '001.000', '3 kg · 1 kg'),
    ('0100.0000000', '00000000000025.0000000000000', '100 kg · 25 kg'),
    ('0.0500', '0.000', '0.05 kg · 0 kg'),
    ('.50', '000', '0.5 kg · 0 kg'),
    (
      '+000123456789123456789123456.1234567890123456789000',
      '1e+3',
      '+123456789123456789123456.1234567890123456789 kg · 1e+3 kg',
    ),
  ]) {
    testWidgets('history normalizes only summary for $feed and $product', (
      tester,
    ) async {
      final record = CalculationSnapshot(
        formulaId: 'dry_mass_yield',
        formulaVersion: '1',
        calculatedAt: DateTime(2026, 11, 28, 9, 12),
        inputs: {
          'feed': (raw: feed, unit: 'kg', basis: '干基'),
          'product': (raw: product, unit: 'kg', basis: '干基'),
        },
        results: {'value': (value: 25, unit: '%', basis: '')},
      );
      await _openHistory(tester, record);
      expect(find.text(summary), findsOneWidget);
      final search = find.byKey(const ValueKey('history-search'));
      for (final term in ['${feed.trim()} kg', summary.split(' · ').first]) {
        await tester.enterText(search, term);
        await tester.pumpAndSettle();
        expect(_recordDetail(1), findsOneWidget, reason: term);
      }
      await _tap(tester, _recordDetail(1));
      expect(find.text('干给矿质量：「$feed」 kg\n基准：干基'), findsOneWidget);
      expect(find.text('干产品质量：「$product」 kg\n基准：干基'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('history-detail-reuse')));
      expect(_fieldText(tester, 'number-feed'), feed);
      expect(_fieldText(tester, 'number-product'), product);
    });
  }

  testWidgets('history shows all named results and saved notes', (
    tester,
  ) async {
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final record = CalculationSnapshot(
      formulaId: 'unit_conversion',
      formulaVersion: '1',
      calculatedAt: DateTime.utc(2026, 11, 25),
      inputs: const {},
      results: {
        '筛孔尺寸': (value: 149.99632, unit: 'μm', basis: ''),
        '对应目数': (value: 100, unit: '目', basis: ''),
      },
      notes: ['按常用筛孔规格近似。'],
    );
    final store = await _openHistory(tester, record);
    expect(find.text('筛孔尺寸：149.996 μm'), findsOneWidget);
    expect(find.text('对应目数：100 目'), findsOneWidget);
    await _tap(tester, _recordDetail(1));
    expect(find.text('筛孔尺寸：149.996 μm'), findsOneWidget);
    expect(find.text('对应目数：100 目'), findsOneWidget);
    expect(find.text('按常用筛孔规格近似。'), findsOneWidget);
    final results = find.widgetWithText(MiningSurface, '保存结果');
    expect(
      find.descendant(of: results, matching: find.text('按常用筛孔规格近似。')),
      findsOneWidget,
    );
    await _tap(tester, find.text('复制结果'));
    expect(copied.single, '筛孔尺寸\n149.996 μm\n对应目数\n100 目\n按常用筛孔规格近似。');
    expect(find.text('已复制结果'), findsOneWidget);
    await store.setDecimalPlaces('unit_conversion', 1);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('复制结果'));
    expect(copied.last, '筛孔尺寸\n150 μm\n对应目数\n100 目\n按常用筛孔规格近似。');
    expect(copied, hasLength(2));
  });

  testWidgets('empty history uses the shared panel and browses categories', (
    tester,
  ) async {
    final records = _HistoryRecords([]);
    addTearDown(records.close);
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
    await _tap(tester, find.byKey(const ValueKey('nav-history')));
    expect(find.byType(MiningEmptyPanel), findsOneWidget);
    expect(find.textContaining('暂无计算记录'), findsOneWidget);
    expect(find.byKey(const ValueKey('history-search')), findsNothing);
    await _tap(tester, find.text('浏览分类'));
    expect(find.text('工具分类'), findsOneWidget);
    expect(find.text('计算历史'), findsNothing);
  });

  testWidgets(
    'history combines tool filters with raw, result, component and date search',
    (tester) async {
      await _openRecords(tester, _HistoryRecords(_samples()));
      final search = find.byKey(const ValueKey('history-search'));
      final clearSearch = find.byTooltip('清空搜索');
      expect(clearSearch, findsNothing);
      final all = find.byKey(const ValueKey('history-filter-all'));
      final conversion = find.byKey(
        const ValueKey('history-filter-unit_conversion'),
      );
      final yieldFilter = find.byKey(
        const ValueKey('history-filter-dry_mass_yield'),
      );
      expect(find.byType(FilterChip), findsNWidgets(3));
      expect(
        find.byKey(const ValueKey('history-filter-unit.mass')),
        findsNothing,
      );
      expect(tester.widget<FilterChip>(all).selected, isTrue);
      await _tap(tester, conversion);
      expect(tester.widget<FilterChip>(conversion).selected, isTrue);
      expect(_recordDetail(1), findsOneWidget);
      expect(_recordDetail(2), findsOneWidget);
      expect(_recordDetail(3), findsNothing);

      for (final keyword in ['0.123456789', '  cU ', '123.457', '2026-11-25']) {
        await tester.enterText(search, keyword);
        await tester.pumpAndSettle();
        expect(_recordDetail(1), findsOneWidget, reason: keyword);
        expect(_recordDetail(2), findsNothing, reason: keyword);
      }
      await tester.enterText(search, '单位换算 2000');
      await tester.pumpAndSettle();
      expect(_recordDetail(1), findsNothing);
      expect(_recordDetail(2), findsOneWidget);
      expect(clearSearch, findsOneWidget);
      await _tap(tester, clearSearch);
      expect(_fieldText(tester, 'history-search'), isEmpty);
      expect(clearSearch, findsNothing);
      expect(tester.widget<FilterChip>(conversion).selected, isTrue);
      expect(_recordDetail(1), findsOneWidget);
      expect(_recordDetail(2), findsOneWidget);
      expect(_recordDetail(3), findsNothing);
      await tester.enterText(search, '单位换算 2000');
      await tester.pumpAndSettle();
      await _tap(tester, yieldFilter);
      expect(find.text('没有符合筛选条件的记录。'), findsOneWidget);
      await _tap(tester, find.text('清空筛选'));
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(tester.widget<FilterChip>(all).selected, isTrue);
      expect(_recordDetail(3), findsOneWidget);
      expect(find.text('清空筛选'), findsNothing);
      expect(clearSearch, findsNothing);
    },
  );

  testWidgets(
    'list and detail delete only after confirmation and refresh history',
    (tester) async {
      final records = _HistoryRecords(_samples().take(2).toList());
      final container = await _openRecords(tester, records);
      final counts = container.listen(recordCountProvider, (_, _) {});
      addTearDown(counts.close);
      await tester.pumpAndSettle();
      expect(container.read(recordCountProvider).value, 2);
      final deleteFromList = find.byKey(const ValueKey('history-delete-1'));
      final deleteFromDetail = find.byKey(
        const ValueKey('history-detail-delete'),
      );
      await _tap(tester, deleteFromList);
      expect(find.text('删除后无法恢复。'), findsOneWidget);
      await _tap(tester, _dialogAction('取消'));
      expect(records.rows.map((row) => row.id), [1, 2]);
      expect(_recordDetail(1), findsOneWidget);
      await _tap(tester, deleteFromList);
      await _tap(tester, _dialogAction('删除'));
      expect(records.rows.single.id, 2);
      expect(_recordDetail(1), findsNothing);
      expect(_recordDetail(2), findsOneWidget);
      expect(container.read(recordCountProvider).value, 1);

      await _tap(tester, _recordDetail(2));
      await _tap(tester, deleteFromDetail);
      await _tap(tester, _dialogAction('取消'));
      expect(find.text('记录详情'), findsOneWidget);
      expect(records.rows.single.id, 2);
      await _tap(tester, deleteFromDetail);
      await _tap(tester, _dialogAction('删除'));
      expect(find.text('记录详情'), findsNothing);
      expect(find.text('计算历史'), findsOneWidget);
      expect(find.textContaining('暂无计算记录'), findsOneWidget);
      expect(container.read(recordCountProvider).value, 0);
      expect(records.rows, isEmpty);
    },
  );

  testWidgets('failed deletion keeps the detail and can be retried', (
    tester,
  ) async {
    final records = _HistoryRecords(_samples().take(1).toList())
      ..failDelete = true;
    await _openRecords(tester, records);
    await _tap(tester, _recordDetail(1));
    final delete = find.byKey(const ValueKey('history-detail-delete'));
    await _tap(tester, delete);
    await _tap(tester, _dialogAction('删除'));
    expect(find.text('删除失败，请重试。'), findsOneWidget);
    expect(find.text('记录详情'), findsOneWidget);
    expect(records.rows.single.id, 1);
    records.failDelete = false;
    await _tap(tester, delete);
    await _tap(tester, _dialogAction('删除'));
    expect(find.text('计算历史'), findsOneWidget);
    expect(records.rows, isEmpty);
  });

  testWidgets(
    'calculator saves memo via Bottom Sheet and history searches, edits and copies it',
    (tester) async {
      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final records = _HistoryRecords([]);
      addTearDown(records.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [recordRepositoryProvider.overrideWithValue(records)],
          child: MaterialApp(
            home: CalculatorPage(calculatorForId('dry_mass_yield')!),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('number-feed')), '100');
      await tester.enterText(
        find.byKey(const ValueKey('number-product')),
        '25',
      );
      await tester.pumpAndSettle();

      await _tap(tester, find.byKey(const ValueKey('save-memo-button')));
      await tester.enterText(
        find.byKey(const ValueKey('save-memo')),
        ' Na2SO3 条件(6) ',
      );
      await _tap(tester, find.text('保存备注'));
      await _tap(tester, find.byKey(const ValueKey('copy-result-button')));
      expect(copied.single, contains('备注：Na2SO3 条件(6)'));
      await _tap(tester, find.text('保存记录'));
      expect(records.rows.single.snapshot.memo, 'Na2SO3 条件(6)');

      await _openRecords(tester, records);
      expect(find.text('Na2SO3 条件(6)'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('history-search')),
        '条件(6)',
      );
      await tester.pumpAndSettle();
      expect(_recordDetail(1), findsOneWidget);

      await _tap(tester, _recordDetail(1));
      expect(find.text('试验备注：Na2SO3 条件(6)'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('history-detail-memo')));
      await tester.enterText(
        find.byKey(const ValueKey('save-memo')),
        'Zn-Na 闭路验证',
      );
      await _tap(tester, find.text('保存备注'));
      expect(find.text('试验备注：Zn-Na 闭路验证'), findsOneWidget);
      await _tap(tester, find.text('复制结果'));
      expect(copied.last, contains('备注：Zn-Na 闭路验证'));

      await _tap(tester, find.byKey(const ValueKey('history-detail-memo')));
      await tester.enterText(find.byKey(const ValueKey('save-memo')), '');
      await _tap(tester, find.text('保存备注'));
      expect(find.textContaining('试验备注：'), findsNothing);
      expect(records.rows.single.snapshot.memo, isNull);
    },
  );

  testWidgets(
    'segmented history search matches across static and result fields and refreshes only edited memo',
    (tester) async {
      final records = _HistoryRecords([
        CalculationSnapshot(
          formulaId: 'dry_mass_yield',
          formulaVersion: '1',
          calculatedAt: DateTime(2026, 11, 27, 9, 12),
          inputs: {
            'feed': (raw: '100', unit: 'kg', basis: '干基'),
            'product': (raw: '25', unit: 'kg', basis: '干基'),
          },
          results: {'value': (value: 25, unit: '%', basis: '干给矿质量')},
          memo: '旧批次标签',
        ),
        CalculationSnapshot(
          formulaId: 'unit_conversion',
          formulaVersion: '1',
          calculatedAt: DateTime(2026, 11, 26, 9, 12),
          inputs: {'source': (raw: '2', unit: 'kg', basis: '')},
          results: {'value': (value: 2000, unit: 'g', basis: '')},
          memo: '保留样本',
        ),
      ]);
      await _openRecords(tester, records);

      final search = find.byKey(const ValueKey('history-search'));
      // One term from memo (static) and one term from result text.
      await tester.enterText(search, '旧批次标签 25');
      await tester.pumpAndSettle();
      expect(_recordDetail(1), findsOneWidget);
      expect(_recordDetail(2), findsNothing);

      // Updating memo of record 1 invalidates old memo cache while record 2 remains intact.
      await records.updateMemo(1, '新批次标签');
      await tester.pumpAndSettle();
      expect(_recordDetail(1), findsNothing);

      await tester.enterText(search, '新批次标签 25');
      await tester.pumpAndSettle();
      expect(_recordDetail(1), findsOneWidget);

      await tester.enterText(search, '保留样本 2000');
      await tester.pumpAndSettle();
      expect(_recordDetail(1), findsNothing);
      expect(_recordDetail(2), findsOneWidget);
    },
  );
}

Finder _recordDetail(int id) => find.byKey(ValueKey('history-detail-$id'));

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

Finder _dialogAction(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

List<CalculationSnapshot> _samples() => [
  CalculationSnapshot(
    formulaId: 'unit.mass',
    formulaVersion: '1',
    calculatedAt: DateTime(2026, 11, 25, 9, 12),
    inputs: {'mass': (raw: ' 0.123456789 ', unit: 'kg', basis: 'Cu')},
    results: {'value': (value: 123.456789, unit: 'g', basis: 'Cu')},
  ),
  CalculationSnapshot(
    formulaId: 'unit_conversion',
    formulaVersion: '1',
    calculatedAt: DateTime(2026, 11, 26, 9, 12),
    inputs: {'source': (raw: '2', unit: 'kg', basis: 'Zn')},
    results: {'value': (value: 2000, unit: 'g', basis: 'Zn')},
  ),
  CalculationSnapshot(
    formulaId: 'dry_mass_yield',
    formulaVersion: '1',
    calculatedAt: DateTime(2026, 11, 27, 9, 12),
    inputs: {'product': (raw: '25', unit: 'kg', basis: '干基')},
    results: {'value': (value: 25, unit: '%', basis: '')},
  ),
];

Future<CalculatorPrecisionStore> _openHistory(
  WidgetTester tester,
  CalculationSnapshot snapshot,
) async {
  final container = await _openRecords(tester, _HistoryRecords([snapshot]));
  return container.read(calculatorPrecisionStoreProvider);
}

Future<ProviderContainer> _openRecords(
  WidgetTester tester,
  _HistoryRecords records,
) async {
  addTearDown(records.close);
  final container = ProviderContainer.test(
    overrides: [recordRepositoryProvider.overrideWithValue(records)],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: HistoryPage()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

class _HistoryRecords implements RecordRepository {
  _HistoryRecords(List<CalculationSnapshot> snapshots)
    : rows = [
        for (final (index, snapshot) in snapshots.indexed)
          (id: index + 1, snapshot: snapshot),
      ];

  final List<SavedCalculation> rows;
  final _counts = StreamController<int>.broadcast();
  final _records = StreamController<List<SavedCalculation>>.broadcast();
  bool failDelete = false;

  List<SavedCalculation> _sorted() => List.unmodifiable(
    [...rows]..sort((a, b) {
      final byTime = b.snapshot.calculatedAt.compareTo(a.snapshot.calculatedAt);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    }),
  );

  void _publish() {
    _counts.add(rows.length);
    _records.add(_sorted());
  }

  @override
  Future<int> append(CalculationSnapshot snapshot) async {
    final id = rows.isEmpty ? 1 : rows.last.id + 1;
    rows.add((id: id, snapshot: snapshot));
    _publish();
    return id;
  }

  @override
  Future<void> deleteById(int id) async {
    if (failDelete) throw StateError('delete failed');
    rows.removeWhere((row) => row.id == id);
    _publish();
  }

  @override
  Future<void> updateMemo(int id, String? memo) async {
    final index = rows.indexWhere((row) => row.id == id);
    if (index < 0) return;
    final current = rows[index].snapshot;
    final trimmed = memo?.trim();
    rows[index] = (
      id: id,
      snapshot: CalculationSnapshot(
        formulaId: current.formulaId,
        formulaVersion: current.formulaVersion,
        calculatedAt: current.calculatedAt,
        inputs: current.inputs,
        results: current.results,
        notes: current.notes,
        memo: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      ),
    );
    _publish();
  }

  @override
  Future<List<SavedCalculation>> readAll() async => List.unmodifiable(rows);

  @override
  Stream<List<SavedCalculation>> watchAll() async* {
    yield _sorted();
    yield* _records.stream;
  }

  @override
  Stream<int> watchCount() async* {
    yield rows.length;
    yield* _counts.stream;
  }

  Future<void> close() async {
    await _counts.close();
    await _records.close();
  }
}
