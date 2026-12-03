import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/application/tool_activity.dart';
import 'package:mining_assistant/presentation/category_page.dart';
import 'package:mining_assistant/presentation/mining_widgets.dart';
import 'package:mining_assistant/presentation/start_page.dart';
import 'package:mining_assistant/presentation/tool_directory.dart';
import 'package:mining_core/mining_core.dart';

void main() {
  for (final coldStart in [true, false]) {
    testWidgets('工作台版本脚标在${coldStart ? '冷启动' : '常规'}状态连续五击打开致谢', (
      tester,
    ) async {
      final activity = coldStart
          ? const ToolActivity.empty()
          : ToolActivity.fromEntries({
              'dry_mass_yield': (count: 1, lastSuccessOrder: 1, favorite: true),
            });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            toolActivityProvider.overrideWithValue(activity),
            recordRepositoryProvider.overrideWithValue(_NoopRecords()),
            customFormulasProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: const MiningAssistant(),
        ),
      );
      await tester.pumpAndSettle();
      final version = find.byKey(const ValueKey('app-version-easter-egg'));
      final dialog = find.byKey(const ValueKey('about-credits-dialog'));
      final scroll = find.descendant(
        of: find.byType(StartPage),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      );
      await tester.scrollUntilVisible(version, 250, scrollable: scroll);
      expect(appDisplayVersion, 'v0.7.0');
      expect(
        find.descendant(of: version, matching: find.text('v0.7.0')),
        findsOneWidget,
      );
      for (var i = 0; i < 4; i++) {
        await tester.tap(version);
        await tester.pump(const Duration(milliseconds: 100));
        expect(dialog, findsNothing);
      }
      await tester.pump(const Duration(milliseconds: 1501));
      for (var i = 0; i < 4; i++) {
        await tester.tap(version);
        await tester.pump(const Duration(milliseconds: 100));
        expect(dialog, findsNothing);
      }
      await tester.tap(version);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      for (final text in [
        '关于与版权致谢',
        '选矿计算助手（mining_assistant）',
        'v0.7.0 · 纯离线本地运行（零网络依赖，全量数据仅保存在本机）',
        '项目发起与设计',
        '梅零落',
        'AI 联合研发协作',
        'Gemini、DeepSeek、GPT',
      ]) {
        expect(
          find.descendant(of: dialog, matching: find.text(text)),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      await tester.tap(version);
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'home backfills three frequency recommendations in ranked order',
    (tester) async {
      final activity = ToolActivity.fromEntries({
        'dry_mass_yield': (count: 12, lastSuccessOrder: 6, favorite: false),
        'particle_size_d80': (count: 8, lastSuccessOrder: 3, favorite: false),
        'component_grade': (count: 8, lastSuccessOrder: 5, favorite: false),
        'net_mass': (count: 4, lastSuccessOrder: 4, favorite: false),
        'unit_conversion': (count: 1, lastSuccessOrder: 2, favorite: false),
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            toolActivityProvider.overrideWithValue(activity),
            recordRepositoryProvider.overrideWithValue(_NoopRecords()),
            customFormulasProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: const MiningAssistant(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('last-used-tool-dry_mass_yield')),
        findsOneWidget,
      );
      final rows = find.byWidgetPredicate(
        (widget) => widget is MiningToolRow && widget.section == 'recommended',
      );
      expect(
        tester.widgetList<MiningToolRow>(rows).map((row) => row.tool.id),
        orderedEquals(['component_grade', 'particle_size_d80', 'net_mass']),
      );
      expect(find.text('计算 8 次'), findsNWidgets(2));
      expect(find.text('计算 4 次'), findsOneWidget);
      expect(find.text('使用其他计算器后，会按频率推荐在这里。'), findsNothing);
      expect(activity.recommendations.first, (id: 'dry_mass_yield', count: 12));
    },
  );

  test('category tools use distinct icons within each category', () {
    for (final category in miningCategories) {
      final icons = category.calculators.map(
        (tool) => miningTools[tool.id]!.icon,
      );
      expect(icons.toSet(), hasLength(category.calculators.length));
    }
  });

  testWidgets(
    'startup workspace supports 4 tabs, theme toggle, home search, and handbook',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            toolActivityProvider.overrideWithValue(const ToolActivity.empty()),
            recordRepositoryProvider.overrideWithValue(_NoopRecords()),
            customFormulasProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: const MiningAssistant(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('选矿计算助手'), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-home')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-calculator')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-categories')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-history')), findsOneWidget);
      expect(find.text('快速分类'), findsOneWidget);
      expect(find.byType(MiningEmptyPanel), findsOneWidget);
      expect(
        find.byKey(const ValueKey('home-cold-start-panel')),
        findsOneWidget,
      );
      expect(find.text('上次使用'), findsNothing);
      expect(find.text('按使用频率推荐'), findsNothing);
      expect(find.text('我的常用'), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('home-tool-search')))
            .decoration
            ?.hintText,
        '搜索工具、公式或单位（如 D80）',
      );

      // Theme toggle switches between light and dark themes.
      final appBefore = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(appBefore.themeMode, ThemeMode.system);
      await tester.tap(find.byKey(const ValueKey('theme-mode-toggle')));
      await tester.pumpAndSettle();
      final appAfter = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(appAfter.themeMode, isNot(ThemeMode.system));

      // Home search finds the new wet-dry moisture calculator.
      await tester.enterText(
        find.byKey(const ValueKey('home-tool-search')),
        '烘干',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('home-search-tool-moisture_from_wet_dry')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('清空搜索'));
      await tester.pumpAndSettle();

      // Browse categories and open unit handbook.
      final browse = find.byKey(const ValueKey('home-browse-categories'));
      await tester.ensureVisible(browse);
      await tester.tap(browse);
      await tester.pumpAndSettle();
      expect(find.text('工具分类'), findsOneWidget);
      expect(find.text('12 项'), findsOneWidget);
      expect(find.text('7 项'), findsOneWidget);
      expect(find.text('8 项'), findsOneWidget);
      expect(find.text('3 项'), findsOneWidget);
      final handbook = find.byKey(
        const ValueKey('auxiliary-tool-unit_handbook'),
      );
      await tester.scrollUntilVisible(
        handbook,
        150,
        scrollable: find
            .descendant(
              of: find.byType(CategoryPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('单位手册'), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.tap(handbook);
      await tester.pumpAndSettle();
      expect(find.text('7 类物理量 · 21 个单位'), findsOneWidget);
      expect(find.text('算例／用法'), findsOneWidget);
      await tester.tap(find.text('质量'));
      await tester.pumpAndSettle();
      expect(find.text(QuantityKind.mass.definition), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(find.text(QuantityKind.mass.definition), findsNothing);
    },
  );

  testWidgets(
    'quick category opens inside home navigator and pops back to home',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            toolActivityProvider.overrideWithValue(const ToolActivity.empty()),
            recordRepositoryProvider.overrideWithValue(_NoopRecords()),
            customFormulasProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: const MiningAssistant(),
        ),
      );
      await tester.pumpAndSettle();
      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.selectedIndex, 0);

      await tester.tap(find.byKey(const ValueKey('home-category-metrics')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('选矿指标')),
        findsOneWidget,
      );
      // Stays on the home tab without flashing into the categories tab.
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('快速分类'), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
    },
  );
}

class _NoopRecords implements RecordRepository {
  @override
  Future<int> append(CalculationSnapshot snapshot) =>
      throw UnimplementedError();

  @override
  Future<void> deleteById(int id) => throw UnimplementedError();

  @override
  Future<void> updateMemo(int id, String? memo) => throw UnimplementedError();

  @override
  Future<List<SavedCalculation>> readAll() async => const [];

  @override
  Stream<List<SavedCalculation>> watchAll() => const Stream.empty();

  @override
  Stream<int> watchCount() => const Stream.empty();
}
