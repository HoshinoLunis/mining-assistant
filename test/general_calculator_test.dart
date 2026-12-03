import 'dart:convert';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/presentation/general_calculator_page.dart';

import 'support/memory_calculation_records.dart';

void main() {
  testWidgets('默认通用计算器精确续算、科学函数和安静预览', (tester) async {
    final (container, records) = await _openApp(tester);
    await container
        .read(toolActivityStoreProvider)
        .recordSuccess('dry_mass_yield');
    await _tapKey(tester, 'nav-calculator');
    expect(find.byType(GeneralCalculatorPage), findsOneWidget);
    expect(_key('create-custom-formula-calc'), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);

    await _pressAll(tester, ['0', '.', '1', '+']);
    expect(_text(tester, 'general-result').trim(), isEmpty);
    await _pressAll(tester, ['0', '.', '2']);
    expect(_text(tester, 'general-result'), '0.3');
    expect(tester.widget<FilledButton>(_key('general-save')).onPressed, isNull);
    await _pressAll(tester, ['=']);
    expect(_text(tester, 'general-result'), '0.3');
    expect(_text(tester, 'general-last-equation'), '0.1 + 0.2 = 0.3');

    await _pressAll(tester, ['1', '0', '0', '÷', '3', '=']);
    expect(_text(tester, 'general-result'), '33.333333333333');
    await _pressAll(tester, ['×', '3', '=']);
    expect(_text(tester, 'general-expression'), 'Ans × 3');
    expect(_text(tester, 'general-result'), '100');
    expect(container.read(generalCalculatorProvider).ans?.exactDecimal, '100');
    await _pressAll(tester, ['%', '=']);
    expect(_text(tester, 'general-expression'), 'Ans%');
    expect(_text(tester, 'general-result'), '1');

    await _tapKey(tester, 'general-tools-科学');
    expect(find.text('三角函数默认弧度制，角度请用 rad() 转换'), findsOneWidget);
    await _tapKey(tester, 'general-science-sin');
    expect(container.read(generalCalculatorProvider).tokens, ['sin(']);
    await _pressAll(tester, ['⌫']);
    expect(container.read(generalCalculatorProvider).tokens, isEmpty);
    await _tapKey(tester, 'general-science-sin');
    await _tapKey(tester, 'general-science-rad');
    await _pressAll(tester, ['9', '0', '=']);
    expect(_text(tester, 'general-result'), '1');
    // All keypad rows are on-screen together at 360 × 640 dp.
    expect(
      tester.getBottomLeft(_key('general-main-=')).dy,
      lessThanOrEqualTo(tester.getTopLeft(_key('nav-calculator')).dy),
    );
    await _tapKey(tester, 'general-science-lg');
    await _pressAll(tester, ['1', '0', '0', '0', '=']);
    expect(_text(tester, 'general-result'), '3');
    await _tapKey(tester, 'general-science-√');
    await _pressAll(tester, ['9', '=']);
    expect(_text(tester, 'general-result'), '3');
    await _pressAll(tester, ['1', '÷', '0']);
    expect(find.text('除数/分母不能为零'), findsNothing);
    await _pressAll(tester, ['=']);
    expect(find.text('除数/分母不能为零'), findsOneWidget);
    final error = tester.widget<Text>(_key('general-result'));
    expect(
      error.style?.color,
      Theme.of(tester.element(_key('general-result'))).colorScheme.error,
    );
    expect(records.rows, isEmpty);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('手工保存、复制、更新清空备注、新输入复位并带回精确 Ans', (tester) async {
    final (container, records) = await _openApp(tester);
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        } else if (call.method == 'Clipboard.getData') {
          return {'text': clipboard};
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await _tapKey(tester, 'nav-calculator');
    await _pressAll(tester, ['1', '0', '0', '÷', '3', '=', '×', '3', '=']);
    expect(records.rows, isEmpty);
    await _tapKey(tester, 'general-copy');
    expect(clipboard, '100');
    expect(find.text('已复制结果'), findsOneWidget);

    await _tapKey(tester, 'general-save');
    final record = records.rows.single;
    final snapshot = record.snapshot;
    expect(snapshot.formulaId, 'general_calculator');
    expect(snapshot.formulaVersion, '1');
    expect(snapshot.inputs, {
      'expression': (raw: 'Ans × 3', unit: '', basis: ''),
      'ans': (raw: '33.333333333333', unit: '', basis: ''),
    });
    expect(snapshot.results, {'value': (value: 100.0, unit: '', basis: '')});
    expect(jsonDecode(snapshot.metadataJson!), {
      'type': 'general_calculator',
      'tokens': ['Ans', '×', '3'],
      'ast': {
        'type': 'binary',
        'op': 'mul',
        'left': {'type': 'variable', 'varId': 'Ans'},
        'right': {'type': 'number', 'raw': '3'},
      },
      'exactDecimal': '100',
      'ansValue': {'numerator': '100', 'denominator': '3'},
    });
    expect(container.read(generalCalculatorProvider).savedRecordId, record.id);
    expect(find.text('已保存'), findsOneWidget);

    await _tapKey(tester, 'general-memo');
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: _key('save-memo'),
              matching: find.byType(EditableText),
            ),
          )
          .keyboardType,
      TextInputType.text,
    );
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(_key('save-memo'), '先写一条备注');
    await tester.tap(find.text('保存备注'));
    await tester.pumpAndSettle();
    expect(records.rows.single.snapshot.memo, '先写一条备注');

    await _tapKey(tester, 'general-clear-memo');
    expect(records.rows.single.snapshot.memo, isNull);
    await _tapKey(tester, 'general-memo');
    await tester.enterText(_key('save-memo'), '复算结果');
    await tester.tap(find.text('保存备注'));
    await tester.pumpAndSettle();
    expect(records.rows.single.id, record.id);
    expect(records.rows.single.snapshot.memo, '复算结果');
    expect(records.rows.single.snapshot.metadataJson, snapshot.metadataJson);

    await _tapKey(tester, 'general-history');
    final tile = _key('history-detail-${record.id}');
    expect(
      find.descendant(of: tile, matching: find.text('通用计算器')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: tile, matching: find.text('Ans × 3')),
      findsOneWidget,
    );
    await _tapKey(tester, 'nav-calculator');
    await _pressAll(tester, ['9']);
    expect(container.read(generalCalculatorProvider).savedRecordId, isNull);
    expect(find.text('已保存'), findsNothing);
    await _tapKey(tester, 'nav-history');
    await _tapKey(tester, 'history-detail-${record.id}');
    final source = find.text('来源：通用计算器');
    expect(source, findsOneWidget);
    final expression = find.text('算式：「Ans × 3」');
    await tester.scrollUntilVisible(
      expression,
      200,
      scrollable: find
          .ancestor(of: source, matching: find.byType(Scrollable))
          .first,
    );
    expect(expression, findsOneWidget);
    expect(find.text('引用 Ans：「33.333333333333」'), findsOneWidget);
    await _tapKey(tester, 'history-detail-reuse');
    expect(_text(tester, 'general-expression'), 'Ans × 3');
    expect(_text(tester, 'general-result'), '100');
    expect(_text(tester, 'general-memo-text'), '备注：复算结果');
    expect(container.read(generalCalculatorProvider).savedRecordId, isNull);
    await _pressAll(tester, ['=']);
    expect(container.read(generalCalculatorProvider).ans?.exactDecimal, '100');
    await _pressAll(tester, ['9']);
    expect(_text(tester, 'general-expression'), '9');
    expect(find.text('已保存'), findsNothing);
    expect(records.rows, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('长标题专业计算器在 360 dp 保留标题和快捷切回', (tester) async {
    final (container, _) = await _openApp(tester);
    await _tapKey(tester, 'nav-calculator');
    await _pressAll(tester, ['1', '0', '0', '÷', '3', '=']);
    final confirmed = container.read(generalCalculatorProvider);
    await _tapKey(tester, 'nav-home');
    await tester.enterText(_key('home-tool-search'), '单耗');
    await tester.pumpAndSettle();
    await _tapKey(tester, 'home-search-tool-dosage_from_volume');
    await _tapKey(tester, 'dock-fill-example');

    final appBar = find.byType(AppBar);
    final title = find.descendant(
      of: appBar,
      matching: find.text('按溶液体积计算干矿单耗'),
    );
    expect(
      tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
      isFalse,
    );
    expect(_key('calc-clear-inputs'), findsOneWidget);
    expect(find.byTooltip('收藏：按溶液体积计算干矿单耗'), findsOneWidget);
    final shortcut = _key('switch-general-calculator');
    expect(find.descendant(of: appBar, matching: shortcut), findsOneWidget);
    await _tapKey(tester, 'switch-general-calculator');
    expect(container.read(generalCalculatorProvider), same(confirmed));
    expect(_text(tester, 'general-expression'), '100 ÷ 3');
    expect(_text(tester, 'general-result'), '33.333333333333');
    await _pressAll(tester, ['×', '3', '=']);
    expect(_text(tester, 'general-result'), '100');
    expect(tester.takeException(), isNull);
  });

  testWidgets('辅助工具与全局搜索可打开和收藏，深色高分屏会话保活', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.5;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final (container, _) = await _openApp(tester, narrow: false);
    await _tapKey(tester, 'nav-categories');
    await _tapKey(tester, 'auxiliary-favorite-general_calculator');
    await _tapKey(tester, 'auxiliary-tool-general_calculator');
    expect(
      Theme.of(tester.element(find.byType(GeneralCalculatorPage))).brightness,
      Brightness.dark,
    );
    await _tapKey(tester, 'general-tools-科学');
    await _pressAll(tester, ['2']);
    await _tapKey(tester, 'general-science-π');
    await _pressAll(tester, ['+/-', '=']);
    expect(_text(tester, 'general-result'), '-6.2831853071796');
    await _tapKey(tester, 'nav-home');
    expect(_key('favorites-tool-general_calculator'), findsOneWidget);
    expect(container.read(toolActivityProvider).ranked, isEmpty);
    expect(container.read(toolActivityProvider).lastUsedId, isNull);
    await tester.enterText(_key('home-tool-search'), '科学计算 sqrt Ans');
    await tester.pumpAndSettle();
    expect(_key('home-search-favorite-general_calculator'), findsOneWidget);
    await _tapKey(tester, 'home-search-favorite-general_calculator');
    expect(container.read(toolActivityProvider).favoriteIds, isEmpty);
    await _tapKey(tester, 'home-search-tool-general_calculator');
    expect(_text(tester, 'general-result'), '-6.2831853071796');
    expect(tester.takeException(), isNull);
  });

  testWidgets('历史无元数据时按原始算式和备注恢复', (tester) async {
    final (container, records) = await _openApp(tester);
    await records.append(
      CalculationSnapshot(
        formulaId: 'general_calculator',
        formulaVersion: '1',
        calculatedAt: DateTime.now(),
        inputs: {'expression': (raw: 'sqrt(9) + .5', unit: '', basis: '')},
        results: {'value': (value: 3.5, unit: '', basis: '')},
        memo: '旧记录',
      ),
    );
    await _tapKey(tester, 'nav-history');
    await _tapKey(tester, 'history-reuse-1');
    expect(_text(tester, 'general-result'), '3.5');
    expect(_text(tester, 'general-memo-text'), '备注：旧记录');
    expect(container.read(generalCalculatorProvider).tokens, [
      'sqrt(',
      '9',
      ')',
      '+',
      '.',
      '5',
    ]);
  });

  testWidgets('专业计算器跳入通用计算器支持顶栏返回与系统返回键且保活原输入', (tester) async {
    final (_, _) = await _openApp(tester);
    await _tapKey(tester, 'nav-calculator');
    expect(_key('general-return-previous-tool'), findsNothing);

    await _tapKey(tester, 'nav-categories');
    await _tapKey(tester, 'category-reagents');
    await _tapKey(tester, 'category-tool-reagent_mass_from_volume');
    await _tapKey(tester, 'dock-fill-example');
    expect(find.text('1.5 g'), findsOneWidget);

    await _tapKey(tester, 'switch-general-calculator');
    expect(_key('general-return-previous-tool'), findsOneWidget);
    expect(_text(tester, 'general-return-subtitle'), '返回：按体积计算药剂质量');
    await _pressAll(tester, ['8', '5', '9', '1', '+', '2', '5', '8', '=']);
    expect(_text(tester, 'general-result'), '8849');

    await _tapKey(tester, 'general-return-previous-tool');
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('按体积计算药剂质量'),
      ),
      findsOneWidget,
    );
    expect(find.text('1.5 g'), findsOneWidget);

    await _tapKey(tester, 'switch-general-calculator');
    expect(_key('general-return-previous-tool'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('按体积计算药剂质量'),
      ),
      findsOneWidget,
    );
    expect(find.text('1.5 g'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('药剂配制与用量'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Finder _key(String id) => find.byKey(ValueKey(id));

String _text(WidgetTester tester, String id) =>
    tester.widget<Text>(_key(id)).data!;

Future<void> _tapKey(WidgetTester tester, String id) async {
  final target = _key(id);
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _pressAll(WidgetTester tester, List<String> keys) async {
  for (final label in keys) {
    await _tapKey(tester, 'general-main-$label');
  }
}

Future<(ProviderContainer, MemoryCalculationRecords)> _openApp(
  WidgetTester tester, {
  bool narrow = true,
}) async {
  if (narrow) {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }
  final records = MemoryCalculationRecords();
  final container = ProviderContainer(
    overrides: [
      recordRepositoryProvider.overrideWithValue(records),
      customFormulasProvider.overrideWith((ref) => Stream.value(const [])),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await records.close();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MiningAssistant(),
    ),
  );
  await tester.pumpAndSettle();
  return (container, records);
}
