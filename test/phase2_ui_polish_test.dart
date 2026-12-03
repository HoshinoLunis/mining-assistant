import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/presentation/calculator_catalog.dart';
import 'package:mining_assistant/presentation/calculator_guides.dart';
import 'package:mining_assistant/presentation/calculator_page.dart';

void main() {
  testWidgets(
    'keyboard viewInsets collapses result dock across MiningAssistant and restores on close',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.view.resetViewInsets);

      final records = _MemoryRecords();
      addTearDown(records.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recordRepositoryProvider.overrideWithValue(records),
            customFormulasProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: const MiningAssistant(),
        ),
      );
      await tester.pumpAndSettle();

      await _openDryMassYield(tester);
      await _tap(tester, find.byKey(const ValueKey('dock-fill-example')));
      expect(find.byKey(const ValueKey('dock-compact-bar')), findsNothing);
      expect(find.text('25 %'), findsOneWidget);

      // Simulate soft keyboard opening at the platform window level.
      tester.view.viewInsets = FakeViewPadding(
        bottom: 280 * tester.view.devicePixelRatio,
      );
      await tester.pumpAndSettle();

      final compactBar = find.byKey(const ValueKey('dock-compact-bar'));
      expect(compactBar, findsOneWidget);
      expect(tester.getSize(compactBar).height, lessThanOrEqualTo(56));
      expect(find.text('25 %'), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('show-steps-sheet')));
      expect(find.text('计算推导过程'), findsOneWidget);
      await _tap(tester, find.text('关闭'));

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(compactBar, findsNothing);
      expect(find.byTooltip('显示小数位数'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'calculator bottom bar stays single-row on 360px screen before and after save',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final records = _MemoryRecords();
      addTearDown(records.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [recordRepositoryProvider.overrideWithValue(records)],
          child: MaterialApp(
            home: CalculatorPage(
              calculatorForId('dry_mass_yield')!,
              isTabRoot: true,
              onViewHistory: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // AppBar omits redundant switch-tool button.
      expect(find.byKey(const ValueKey('calc-switch-tool')), findsNothing);

      await _tap(tester, find.byKey(const ValueKey('dock-fill-example')));

      final memoBtn = find.byKey(const ValueKey('save-memo-button'));
      final copyBtn = find.byKey(const ValueKey('copy-result-button'));
      final saveBtn = find.widgetWithText(FilledButton, '保存记录');

      expect(
        (tester.getCenter(memoBtn).dy - tester.getCenter(copyBtn).dy).abs(),
        lessThan(2.0),
      );
      expect(
        (tester.getCenter(copyBtn).dy - tester.getCenter(saveBtn).dy).abs(),
        lessThan(2.0),
      );

      await _tap(tester, saveBtn);
      final savedBtn = find.widgetWithText(FilledButton, '已保存');
      final historyBtn = find.widgetWithText(TextButton, '查看历史');
      expect(
        (tester.getCenter(memoBtn).dy - tester.getCenter(savedBtn).dy).abs(),
        lessThan(2.0),
      );
      expect(
        (tester.getCenter(savedBtn).dy - tester.getCenter(historyBtn).dy).abs(),
        lessThan(2.0),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('multi-result dock shows scroll hint until scrolled to bottom', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final records = _MemoryRecords();
    addTearDown(records.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [recordRepositoryProvider.overrideWithValue(records)],
        child: MaterialApp(
          home: CalculatorPage(calculatorForId('batch_test_balance')!),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const ValueKey('dock-fill-example')));
    final hint = find.byKey(const ValueKey('dock-more-results-hint'));
    expect(hint, findsOneWidget);
    expect(find.textContaining('共 13 项结果'), findsOneWidget);

    final dockScroll = find
        .descendant(
          of: find.byType(Scrollbar),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    await tester.drag(dockScroll, const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(hint, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'history list collapses 13-metric batch record to 4 highlights + badge while preserving search and detail',
    (tester) async {
      final records = _MemoryRecords();
      addTearDown(records.close);
      final example = calculatorGuides['batch_test_balance']!.example!;
      await records.append(
        CalculationSnapshot(
          formulaId: 'batch_test_balance',
          formulaVersion: '1',
          calculatedAt: DateTime(2026, 11, 29, 10, 30),
          inputs: example,
          results: {
            '精矿产率': (value: 50, unit: '%', basis: '全部产品合计干重'),
            '合计干重': (value: 400, unit: 'g', basis: '干基'),
            '精矿干重': (value: 200, unit: 'g', basis: '干基'),
            '精矿 S 品位': (value: 43, unit: '%', basis: '精矿干重'),
            '反算原矿 S 品位': (value: 25, unit: '%', basis: '全部产品合计干重'),
            '精矿 S 质量': (value: 86, unit: 'g', basis: 'S'),
            '全部产品 S 总质量': (value: 100, unit: 'g', basis: 'S'),
            '精矿 S 回收率': (value: 86, unit: '%', basis: '全部产品 S 总质量'),
            '精矿 Zn 品位': (value: 0.13, unit: '%', basis: '精矿干重'),
            '反算原矿 Zn 品位': (value: 0.235, unit: '%', basis: '全部产品合计干重'),
            '精矿 Zn 回收率': (value: 27.66, unit: '%', basis: '全部产品 Zn 总质量'),
            'Zn 品位降幅': (value: 44.681, unit: '%', basis: '相对反算原矿 Zn 品位'),
            'S 富集比': (value: 1.72, unit: '', basis: '精矿品位与反算原矿品位之比'),
          },
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recordRepositoryProvider.overrideWithValue(records),
            customFormulasProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: const MiningAssistant(),
        ),
      );
      await tester.pumpAndSettle();

      // Verify history nav icon has distinct selectedIcon.
      final historyNav = tester
          .widgetList<NavigationDestination>(find.byType(NavigationDestination))
          .last;
      expect(
        (historyNav.icon as Icon).icon,
        isNot((historyNav.selectedIcon as Icon?)?.icon),
      );

      await _tap(tester, find.byKey(const ValueKey('nav-history')));
      expect(find.text('精矿产率：50 %'), findsOneWidget);
      expect(find.text('精矿 S 品位：43 %'), findsOneWidget);
      expect(find.text('精矿 S 回收率：86 %'), findsOneWidget);
      expect(find.text('Zn 品位降幅：44.681 %'), findsOneWidget);
      expect(find.text('+9 项结果'), findsOneWidget);
      // Hidden metrics are not rendered in list card.
      expect(find.text('全部产品 S 总质量：100 g'), findsNothing);
      expect(find.text('S 富集比：1.72'), findsNothing);

      // Search still matches hidden metrics.
      await tester.enterText(
        find.byKey(const ValueKey('history-search')),
        '1.72',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('history-detail-1')), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('history-detail-1')));
      final detailList = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.textContaining('全部产品 S 总质量：100 g'),
        200,
        scrollable: detailList,
      );
      expect(find.textContaining('全部产品 S 总质量：100 g'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('S 富集比：1.72'),
        200,
        scrollable: detailList,
      );
      expect(find.textContaining('S 富集比：1.72'), findsOneWidget);
    },
  );

  testWidgets(
    'collapsed optional sections show active summary badges and support one-tap clear',
    (tester) async {
      final records = _MemoryRecords();
      addTearDown(records.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [recordRepositoryProvider.overrideWithValue(records)],
          child: MaterialApp(
            home: CalculatorPage(calculatorForId('batch_test_balance')!),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _tap(tester, find.byKey(const ValueKey('dock-fill-example')));
      // Example has subComponent='Zn' (expanded initially), uniformTare empty.
      await _tap(tester, find.text('统一皮重（选填）'));
      await tester.enterText(
        find.byKey(const ValueKey('number-uniformTare')),
        '10',
      );
      await tester.pumpAndSettle();
      expect(find.text('370 g'), findsOneWidget);

      // Collapse both optional sections.
      await _tap(tester, find.text('统一皮重（选填）'));
      await _tap(tester, find.text('副/杂质元素名称（选填）'));
      expect(find.text('已设 10 g'), findsOneWidget);
      expect(find.text('已设 Zn'), findsOneWidget);

      // One-tap clear uniformTare updates result immediately without expanding.
      await _tap(
        tester,
        find.byKey(const ValueKey('clear-optional-uniformTare')),
      );
      expect(find.text('已设 10 g'), findsNothing);
      expect(find.text('400 g'), findsOneWidget);

      // One-tap clear subComponent clears Zn and its sub-grade metrics.
      await _tap(
        tester,
        find.byKey(const ValueKey('clear-optional-subComponent')),
      );
      expect(find.text('已设 Zn'), findsNothing);
      expect(find.text('Zn 品位降幅'), findsNothing);
    },
  );

  testWidgets(
    'other optional sections also display active badges and clear cleanly',
    (tester) async {
      final records = _MemoryRecords();
      addTearDown(records.close);

      Future<void> openCalc(String id) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [recordRepositoryProvider.overrideWithValue(records)],
            child: MaterialApp(
              home: CalculatorPage(calculatorForId(id)!, key: ValueKey(id)),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      // 1. component_grade optional component name
      await openCalc('component_grade');
      await _tap(tester, find.text('添加组分名称'));
      await tester.enterText(
        find.byKey(const ValueKey('basis-componentMass')),
        'Cu',
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('添加组分名称'));
      expect(find.text('已设 Cu'), findsOneWidget);
      await _tap(
        tester,
        find.byKey(const ValueKey('clear-optional-componentName')),
      );
      expect(find.text('已设 Cu'), findsNothing);

      // 2. three_grade optional feedYieldToOriginal
      await openCalc('three_grade');
      await _tap(tester, find.text('给矿对原矿产率'));
      await tester.enterText(
        find.byKey(const ValueKey('number-feedYieldToOriginal')),
        '55',
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('给矿对原矿产率').first);
      expect(find.text('已设 55 %'), findsOneWidget);
      await _tap(
        tester,
        find.byKey(const ValueKey('clear-optional-feedYieldToOriginal')),
      );
      expect(find.text('已设 55 %'), findsNothing);

      // 3. slurry_density_flask optional liquidDensity
      await openCalc('slurry_density_flask');
      await _tap(tester, find.text('自定义液体密度'));
      await tester.enterText(
        find.byKey(const ValueKey('number-liquidDensity')),
        '1.2',
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('自定义液体密度'));
      expect(find.text('已设 1.2 g/cm³'), findsOneWidget);
      await _tap(
        tester,
        find.byKey(const ValueKey('clear-optional-liquidDensity')),
      );
      expect(find.text('已设 1.2 g/cm³'), findsNothing);

      // 4. slurry_pulp_properties optional phase densities
      await openCalc('slurry_pulp_properties');
      await _tap(tester, find.text('矿石真密度与液体密度'));
      await tester.enterText(
        find.byKey(const ValueKey('number-solidDensity')),
        '3.26',
      );
      await tester.enterText(
        find.byKey(const ValueKey('number-liquidDensity')),
        '1',
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('矿石真密度与液体密度'));
      expect(find.text('已设 3.26 g/cm³ / 1 g/cm³'), findsOneWidget);
      await _tap(
        tester,
        find.byKey(const ValueKey('clear-optional-phaseDensities')),
      );
      expect(find.text('已设 3.26 g/cm³ / 1 g/cm³'), findsNothing);
    },
  );

  testWidgets(
    'post-save memo editing updates saved record in place and handles clear and error',
    (tester) async {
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

      final records = _MemoryRecords();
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

      await _tap(tester, find.byKey(const ValueKey('dock-fill-example')));
      // Pre-save memo + clear button.
      await _tap(tester, find.byKey(const ValueKey('save-memo-button')));
      await tester.enterText(find.byKey(const ValueKey('save-memo')), '初选草稿');
      await _tap(tester, find.text('保存备注'));
      expect(find.text('初选草稿'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('clear-memo-button')));
      expect(find.text('初选草稿'), findsNothing);

      // Save without memo, then edit memo in-place.
      await _tap(tester, find.widgetWithText(FilledButton, '保存记录'));
      expect(records.rows.single.snapshot.memo, isNull);

      await _tap(tester, find.byKey(const ValueKey('save-memo-button')));
      await tester.enterText(find.byKey(const ValueKey('save-memo')), '精选一段');
      await _tap(tester, find.text('保存备注'));
      expect(records.rows.single.snapshot.memo, '精选一段');
      expect(find.text('精选一段'), findsOneWidget);
      expect(find.text('已更新保存记录备注'), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('copy-result-button')));
      expect(clipboard.single, contains('备注：精选一段'));

      // Simulated update failure keeps original memo intact.
      records.failUpdateMemo = true;
      await _tap(tester, find.byKey(const ValueKey('save-memo-button')));
      await tester.enterText(find.byKey(const ValueKey('save-memo')), '应被回滚');
      await _tap(tester, find.text('保存备注'));
      expect(find.text('备注更新失败，请重试。'), findsOneWidget);
      expect(records.rows.single.snapshot.memo, '精选一段');
      expect(find.text('精选一段'), findsOneWidget);

      // Clear saved memo via × button.
      records.failUpdateMemo = false;
      await _tap(tester, find.byKey(const ValueKey('clear-memo-button')));
      expect(records.rows.single.snapshot.memo, isNull);
      expect(find.text('精选一段'), findsNothing);
      expect(find.text('已清除保存记录备注'), findsOneWidget);
    },
  );

  testWidgets(
    'clearing multi-row dynamic form offers SnackBar undo and discards stale undo after new edits',
    (tester) async {
      final records = _MemoryRecords();
      addTearDown(records.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [recordRepositoryProvider.overrideWithValue(records)],
          child: MaterialApp(
            home: CalculatorPage(calculatorForId('particle_size_d80')!),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _tap(tester, find.byKey(const ValueKey('dock-fill-example')));
      expect(find.text('74 μm'), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('calc-clear-inputs')));
      expect(find.text('74 μm'), findsNothing);
      expect(find.text('已清空多行数据'), findsOneWidget);

      await _tap(tester, find.text('撤销'));
      expect(find.text('74 μm'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('number-passing2')))
            .controller!
            .text,
        '92',
      );

      // Clearing again then editing invalidates the pending undo backup.
      await _tap(tester, find.byKey(const ValueKey('calc-clear-inputs')));
      expect(find.text('已清空多行数据'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('number-aperture1')),
        '150',
      );
      await tester.pumpAndSettle();
      final undo = find.text('撤销');
      if (undo.evaluate().isNotEmpty) {
        await tester.tap(undo);
        await tester.pumpAndSettle();
      }
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('number-aperture1')))
            .controller!
            .text,
        '150',
      );
    },
  );

  testWidgets(
    'batch balance multi-row clear offers SnackBar undo and restores all products',
    (tester) async {
      final records = _MemoryRecords();
      addTearDown(records.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [recordRepositoryProvider.overrideWithValue(records)],
          child: MaterialApp(
            home: CalculatorPage(calculatorForId('batch_test_balance')!),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _tap(tester, find.byKey(const ValueKey('dock-fill-example')));
      expect(find.text('50 %'), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('calc-clear-inputs')));
      expect(find.text('50 %'), findsNothing);
      expect(find.text('已清空多行数据'), findsOneWidget);

      await _tap(tester, find.text('撤销'));
      expect(find.text('50 %'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('text-mainComponent')))
            .controller!
            .text,
        'S',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('number-batchMass3')))
            .controller!
            .text,
        '200',
      );
    },
  );

  testWidgets(
    'keyboard viewInsets animation only rebuilds dock when boolean state flips',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.view.resetViewInsets);

      var navRebuilds = 0;
      var calcPageRebuilds = 0;
      var dockRebuilds = 0;

      void trackRebuild(Element element, bool builtOnce) {
        final typeName = element.widget.runtimeType.toString();
        if (typeName == '_MiningNavigation') navRebuilds++;
        if (element.widget is CalculatorPage) calcPageRebuilds++;
        if (typeName == '_CalculatorResultDock') dockRebuilds++;
      }

      addTearDown(() => debugOnRebuildDirtyWidget = null);

      Future<void> pumpInset(double logicalBottom) async {
        tester.view.viewInsets = FakeViewPadding(
          bottom: logicalBottom * tester.view.devicePixelRatio,
        );
        await tester.pump();
      }

      final records = _MemoryRecords();
      addTearDown(records.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recordRepositoryProvider.overrideWithValue(records),
            customFormulasProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: const MiningAssistant(),
        ),
      );
      await tester.pumpAndSettle();
      await _openDryMassYield(tester);
      await _tap(tester, find.byKey(const ValueKey('dock-fill-example')));

      debugOnRebuildDirtyWidget = trackRebuild;

      // Opening animation: 0 -> 80 flips boolean (dock rebuilds once), 80 -> 160 -> 280 do not.
      await pumpInset(80);
      expect(find.byKey(const ValueKey('dock-compact-bar')), findsOneWidget);
      final dockAfterOpen = dockRebuilds;
      expect(dockAfterOpen, 1);

      await pumpInset(160);
      await pumpInset(280);
      expect(dockRebuilds, dockAfterOpen);

      // Closing animation: 280 -> 180 -> 60 stay open (0 dock rebuilds), 60 -> 0 flips back.
      await pumpInset(180);
      await pumpInset(60);
      expect(dockRebuilds, dockAfterOpen);

      await pumpInset(0);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dock-compact-bar')), findsNothing);
      expect(dockRebuilds, dockAfterOpen + 1);
      expect(navRebuilds, 0);
      expect(calcPageRebuilds, 0);

      // Standalone CalculatorPage (without MiningAssistant) also isolates keyboard frames.
      debugOnRebuildDirtyWidget = null;
      calcPageRebuilds = 0;
      dockRebuilds = 0;
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('standalone-calculator-scope'),
          overrides: [recordRepositoryProvider.overrideWithValue(records)],
          child: MaterialApp(
            home: CalculatorPage(calculatorForId('dry_mass_yield')!),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('dock-fill-example')));

      debugOnRebuildDirtyWidget = trackRebuild;
      await pumpInset(100);
      expect(find.byKey(const ValueKey('dock-compact-bar')), findsOneWidget);
      final standaloneAfterOpen = dockRebuilds;
      expect(standaloneAfterOpen, 1);

      await pumpInset(240);
      await pumpInset(120);
      expect(dockRebuilds, standaloneAfterOpen);

      await pumpInset(0);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dock-compact-bar')), findsNothing);
      expect(dockRebuilds, standaloneAfterOpen + 1);
      expect(calcPageRebuilds, 0);
    },
  );
}

Future<void> _openDryMassYield(WidgetTester tester) async {
  await tester.enterText(find.byKey(const ValueKey('home-tool-search')), '产率');
  await tester.pumpAndSettle();
  await _tap(
    tester,
    find.byKey(const ValueKey('home-search-tool-dry_mass_yield')),
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

class _MemoryRecords implements RecordRepository {
  final rows = <SavedCalculation>[];
  final _changes = StreamController<List<SavedCalculation>>.broadcast();
  bool failUpdateMemo = false;

  List<SavedCalculation> _sorted() => List.unmodifiable(
    [...rows]..sort((a, b) {
      final byTime = b.snapshot.calculatedAt.compareTo(a.snapshot.calculatedAt);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    }),
  );

  void _publish() => _changes.add(_sorted());

  @override
  Future<int> append(CalculationSnapshot snapshot) async {
    final id = rows.length + 1;
    rows.add((id: id, snapshot: snapshot));
    _publish();
    return id;
  }

  @override
  Future<void> deleteById(int id) async {
    rows.removeWhere((row) => row.id == id);
    _publish();
  }

  @override
  Future<void> updateMemo(int id, String? memo) async {
    if (failUpdateMemo) throw StateError('update memo failed');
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
  Future<List<SavedCalculation>> readAll() async => _sorted();

  @override
  Stream<List<SavedCalculation>> watchAll() async* {
    yield _sorted();
    yield* _changes.stream;
  }

  @override
  Stream<int> watchCount() => Stream.value(rows.length);

  Future<void> close() => _changes.close();
}
