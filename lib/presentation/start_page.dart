import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../app/app_version.dart';
import '../app/providers.dart';
import '../app/theme.dart';
import '../application/custom_formula_snapshot.dart';
import 'about_page.dart';
import 'calculator_catalog.dart';
import 'history_page.dart' show OpenSavedCalculation, historyRecordsProvider;
import 'mining_widgets.dart';
import 'result_format.dart';
import 'tool_directory.dart';

class StartPage extends ConsumerStatefulWidget {
  const StartPage({
    super.key,
    required this.onBrowse,
    required this.onOpenTool,
    this.onOpenCategory,
    this.searchFocusNode,
    this.onOpenGeneralCalculator,
    this.onCreateFormula,
    this.onViewHistory,
    this.onOpenHistoryRecord,
  });

  final VoidCallback onBrowse;
  final OpenMiningTool onOpenTool;
  final void Function(BuildContext context, String categoryId)? onOpenCategory;
  final FocusNode? searchFocusNode;
  final VoidCallback? onOpenGeneralCalculator;
  final VoidCallback? onCreateFormula;
  final VoidCallback? onViewHistory;
  final OpenSavedCalculation? onOpenHistoryRecord;

  @override
  ConsumerState<StartPage> createState() => _StartPageState();
}

class _StartPageState extends ConsumerState<StartPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activity = ref.watch(toolActivityProvider);
    final customFormulas =
        ref.watch(customFormulasProvider).value ?? const <CustomFormulaSpec>[];
    final customById = {
      for (final formula in customFormulas)
        customFormulaToolId(formula.id): MiningTool.custom(formula),
    };
    final colors = Theme.of(context).colorScheme;
    final lastUsedTool = miningTools[activity.lastUsedId];
    final lastUsed = lastUsedTool?.calculator == null ? null : lastUsedTool;
    final recommended = [
      for (final entry in activity.ranked)
        if (miningTools[entry.id] case final tool?
            when tool.calculator != null && tool.id != lastUsed?.id)
          (tool: tool, count: entry.count),
    ].take(3);
    final favorites = activity.favoriteIds
        .map((id) => miningTools[id] ?? customById[id])
        .whereType<MiningTool>()
        .toList();
    final isColdStart =
        lastUsed == null && recommended.isEmpty && favorites.isEmpty;
    final query = _search.text.trim();
    final isWide = MediaQuery.sizeOf(context).width >= 840;

    return Scaffold(
      appBar: miningBrandBar(),
      body: SafeArea(
        top: false,
        bottom: false,
        child: isWide
            ? _buildDesktopDashboard(
                context,
                lastUsed: lastUsed,
                recommended: recommended.toList(),
                favorites: favorites,
                customFormulas: customFormulas,
                query: query,
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  MiningSearchPill(
                    fieldKey: const ValueKey('home-tool-search'),
                    controller: _search,
                    focusNode: widget.searchFocusNode,
                    hintText: '搜索工具、公式或单位（如 D80）',
                    onChanged: (_) => setState(() {}),
                    onClear: () => setState(_search.clear),
                  ),
                  const SizedBox(height: 16),
                  if (query.isNotEmpty)
                    _searchResults(query, customFormulas)
                  else if (isColdStart) ...[
                    Row(
                      children: [
                        const Expanded(
                          child: MiningHeading('快速分类', section: true),
                        ),
                        _BrowseButton(
                          key: const ValueKey('home-browse-all'),
                          label: '全部工具',
                          onPressed: widget.onBrowse,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _categoryQuickGrid(context),
                    const SizedBox(height: 18),
                    MiningEmptyPanel(
                      '完成首次计算后，这里会展示上次使用与高频推荐；点亮星标可收藏常用工具。',
                      key: const ValueKey('home-cold-start-panel'),
                      action: _BrowseButton(
                        key: const ValueKey('home-browse-categories'),
                        label: '浏览分类',
                        onPressed: widget.onBrowse,
                      ),
                    ),
                  ] else ...[
                    if (lastUsed != null) ...[
                      const MiningHeading('上次使用', section: true),
                      const SizedBox(height: 8),
                      MiningSurface(
                        color: colors.primaryContainer,
                        radius: 20,
                        child: MiningToolRow(
                          lastUsed,
                          section: 'last-used',
                          description: '继续上次计算',
                          highlighted: true,
                          onOpenTool: widget.onOpenTool,
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                    Row(
                      children: [
                        const Expanded(
                          child: MiningHeading('快速分类', section: true),
                        ),
                        _BrowseButton(
                          key: const ValueKey('home-browse-all'),
                          label: '全部工具',
                          onPressed: widget.onBrowse,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _categoryQuickGrid(context),
                    if (lastUsed != null || recommended.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const MiningHeading('按使用频率推荐', section: true),
                      const SizedBox(height: 8),
                      if (recommended.isEmpty)
                        MiningEmptyPanel(
                          '使用其他计算器后，会按频率推荐在这里。',
                          action: _BrowseButton(
                            key: const ValueKey('home-browse-categories'),
                            label: '浏览分类',
                            onPressed: widget.onBrowse,
                          ),
                        )
                      else
                        MiningToolList(
                          children: [
                            for (final entry in recommended)
                              MiningToolRow(
                                entry.tool,
                                section: 'recommended',
                                description: '计算 ${entry.count} 次',
                                onOpenTool: widget.onOpenTool,
                              ),
                          ],
                        ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Expanded(
                          child: MiningHeading('我的常用', section: true),
                        ),
                        _BrowseButton(
                          key: const ValueKey('home-browse-favorites'),
                          label: '浏览并收藏',
                          onPressed: widget.onBrowse,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (favorites.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Text(
                          '点亮工具旁的星标，即可在此快速打开。',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      )
                    else
                      MiningToolList(
                        children: [
                          for (final tool in favorites)
                            MiningToolRow(
                              tool,
                              section: 'favorites',
                              onOpenTool: widget.onOpenTool,
                            ),
                        ],
                      ),
                  ],
                  const SizedBox(height: 18),
                  Center(
                    child: InkWell(
                      key: const ValueKey('app-version-about'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => openAboutPage(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Text(
                          appDisplayVersion,
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.outline.withValues(alpha: 0.72),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildDesktopDashboard(
    BuildContext context, {
    required MiningTool? lastUsed,
    required List<({MiningTool tool, int count})> recommended,
    required List<MiningTool> favorites,
    required List<CustomFormulaSpec> customFormulas,
    required String query,
  }) {
    final colors = Theme.of(context).colorScheme;
    final recentAsync = ref.watch(historyRecordsProvider);
    final recentRecords = (recentAsync.value ?? const []).take(5).toList();
    return ListView(
      key: const ValueKey('start-desktop-dashboard'),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: MiningSearchPill(
                fieldKey: const ValueKey('home-tool-search'),
                controller: _search,
                focusNode: widget.searchFocusNode,
                hintText: '搜索工具、公式或单位（Ctrl+K）',
                onChanged: (_) => setState(() {}),
                onClear: () => setState(_search.clear),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.onOpenGeneralCalculator case final openGeneral?)
                  FilledButton.tonalIcon(
                    onPressed: openGeneral,
                    icon: const Icon(Icons.calculate_outlined, size: 18),
                    label: const Text('通用计算器'),
                  ),
                if (widget.onCreateFormula case final create?)
                  FilledButton.tonalIcon(
                    onPressed: create,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('新建公式'),
                  ),
                OutlinedButton.icon(
                  onPressed: () {
                    final handbook = miningTools['unit_handbook'];
                    if (handbook != null) widget.onOpenTool(context, handbook);
                  },
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: const Text('单位手册'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (query.isNotEmpty)
          _desktopSearchGrid(query, customFormulas)
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 62,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: MiningHeading('快速分类', section: true),
                        ),
                        _BrowseButton(
                          key: const ValueKey('home-browse-all'),
                          label: '全部工具',
                          onPressed: widget.onBrowse,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _categoryQuickGrid(context, desktop: true),
                    const SizedBox(height: 20),
                    const MiningHeading('按使用频率推荐', section: true),
                    const SizedBox(height: 8),
                    if (recommended.isEmpty)
                      MiningEmptyPanel(
                        '使用其他计算器后，会按频率推荐在这里。',
                        key: lastUsed == null
                            ? const ValueKey('home-cold-start-panel')
                            : null,
                        action: _BrowseButton(
                          key: const ValueKey('home-browse-categories'),
                          label: '浏览分类',
                          onPressed: widget.onBrowse,
                        ),
                      )
                    else
                      _toolCardGrid(
                        recommended.map(
                          (e) => (tool: e.tool, subtitle: '计算 ${e.count} 次'),
                        ),
                        section: 'recommended',
                      ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Expanded(
                          child: MiningHeading('我的常用', section: true),
                        ),
                        _BrowseButton(
                          key: const ValueKey('home-browse-favorites'),
                          label: '浏览并收藏',
                          onPressed: widget.onBrowse,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (favorites.isEmpty)
                      const MiningEmptyPanel('点亮工具旁的星标，即可在此快速打开。')
                    else
                      _toolCardGrid(
                        favorites.map(
                          (tool) => (tool: tool, subtitle: tool.description),
                        ),
                        section: 'favorites',
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 38,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (lastUsed != null) ...[
                      const MiningHeading('上次使用', section: true),
                      const SizedBox(height: 8),
                      MiningSurface(
                        color: colors.primaryContainer,
                        radius: 20,
                        child: MiningToolRow(
                          lastUsed,
                          section: 'last-used',
                          description: '继续上次计算',
                          highlighted: true,
                          onOpenTool: widget.onOpenTool,
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                    Row(
                      children: [
                        const Expanded(
                          child: MiningHeading('最近试验记录', section: true),
                        ),
                        if (widget.onViewHistory != null)
                          _BrowseButton(
                            label: '查看全部',
                            onPressed: widget.onViewHistory!,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (recentRecords.isEmpty)
                      const MiningEmptyPanel('保存计算记录后，可在此快速查看与复用。')
                    else
                      MiningSurface(
                        child: Column(
                          children: [
                            for (final (idx, rec) in recentRecords.indexed) ...[
                              if (idx > 0) const Divider(height: 1),
                              ListTile(
                                dense: true,
                                title: Text(
                                  calculatorForId(rec.snapshot.formulaId)
                                          ?.title ??
                                      (rec.snapshot.formulaId ==
                                              generalCalculatorId
                                          ? generalCalculatorTitle
                                          : '自定义公式'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  rec.snapshot.memo?.trim().isNotEmpty == true
                                      ? rec.snapshot.memo!.trim()
                                      : _shortTime(rec.snapshot.calculatedAt),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: rec.snapshot.results.isEmpty
                                    ? null
                                    : Text(
                                        formatQuantity(
                                          rec
                                              .snapshot
                                              .results
                                              .values
                                              .first
                                              .value,
                                          rec
                                              .snapshot
                                              .results
                                              .values
                                              .first
                                              .unit,
                                          3,
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge
                                            ?.copyWith(
                                              color: colors.primary,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                onTap: widget.onOpenHistoryRecord == null
                                    ? widget.onViewHistory
                                    : () => widget.onOpenHistoryRecord!(
                                        context,
                                        rec.snapshot,
                                      ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    const SizedBox(height: 18),
                    MiningSurface(
                      color: colors.surfaceContainerLow,
                      child: ListTile(
                        key: const ValueKey('app-version-about'),
                        leading: const Icon(Icons.info_outline_rounded),
                        title: const Text('关于与检查更新'),
                        subtitle: const Text(appDisplayVersion),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => openAboutPage(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }

  String _shortTime(DateTime utc) {
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Widget _desktopSearchGrid(
    String query,
    Iterable<CustomFormulaSpec> customFormulas,
  ) {
    final results = searchMiningTools(
      query,
      customFormulas: customFormulas,
    ).toList();
    if (results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Semantics(
          liveRegion: true,
          child: Text(
            '没有找到匹配的工具',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return _toolCardGrid(
      results.map((t) => (tool: t, subtitle: t.description)),
      section: 'home-search',
      keyPrefix: 'home-search-',
    );
  }

  Widget _toolCardGrid(
    Iterable<({MiningTool tool, String? subtitle})> items, {
    required String section,
    String? keyPrefix,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 780
          ? 3
          : (constraints.maxWidth >= 420 ? 2 : 1);
      const spacing = 10.0;
      final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final item in items)
            SizedBox(
              width: width,
              child: MiningSurface(
                child: MiningToolRow(
                  key: keyPrefix == null
                      ? null
                      : ValueKey('$keyPrefix${item.tool.id}'),
                  item.tool,
                  section: section,
                  description: item.subtitle,
                  onOpenTool: (context, tool) {
                    FocusScope.of(context).unfocus();
                    widget.onOpenTool(context, tool);
                  },
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _searchResults(
    String query,
    Iterable<CustomFormulaSpec> customFormulas,
  ) {
    final results = searchMiningTools(
      query,
      customFormulas: customFormulas,
    ).toList();
    if (results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Semantics(
          liveRegion: true,
          child: Text(
            '没有找到匹配的工具',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return MiningToolList(
      children: [
        for (final tool in results)
          MiningToolRow(
            key: ValueKey('home-search-${tool.id}'),
            tool,
            section: 'home-search',
            description: tool.description,
            onOpenTool: (context, tool) {
              FocusScope.of(context).unfocus();
              widget.onOpenTool(context, tool);
            },
          ),
      ],
    );
  }

  Widget _categoryQuickGrid(BuildContext context, {bool desktop = false}) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              constraints.maxWidth < 300 ||
              MediaQuery.textScalerOf(context).scale(16) > 24;
          final columns = compact
              ? 1
              : (desktop && constraints.maxWidth >= 820 ? 4 : 2);
          final rows = <List<MiningCategory>>[];
          for (var i = 0; i < miningCategories.length; i += columns) {
            final end = (i + columns < miningCategories.length)
                ? i + columns
                : miningCategories.length;
            rows.add(miningCategories.sublist(i, end));
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (rowIndex, row) in rows.indexed) ...[
                if (rowIndex > 0) const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var col = 0; col < columns; col++) ...[
                        if (col > 0) const SizedBox(width: 10),
                        if (col < row.length)
                          Expanded(
                            child: _QuickCategoryChip(
                              category: row[col],
                              onTap: () {
                                if (widget.onOpenCategory case final open?) {
                                  open(context, row[col].id);
                                } else {
                                  widget.onBrowse();
                                }
                              },
                            ),
                          )
                        else
                          const Spacer(),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      );
}

class _QuickCategoryChip extends StatelessWidget {
  const _QuickCategoryChip({required this.category, required this.onTap});

  final MiningCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = MiningTheme.categoryTone(context, category.id);
    return Material(
      color: tone.background,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('home-category-${category.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: tone.foreground.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(category.icon, size: 19, color: tone.foreground),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.title,
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: tone.foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${category.calculators.length} 个工具',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tone.foreground.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrowseButton extends StatelessWidget {
  const _BrowseButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      visualDensity: VisualDensity.compact,
    ),
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        const Icon(Icons.chevron_right_rounded, size: 18),
      ],
    ),
  );
}
