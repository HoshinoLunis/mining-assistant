import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../app/providers.dart';
import '../app/theme.dart';
import '../application/custom_formula_snapshot.dart';
import 'mining_widgets.dart';
import 'tool_directory.dart';

const appDisplayVersion = 'v0.7.0';

class StartPage extends ConsumerStatefulWidget {
  const StartPage({
    super.key,
    required this.onBrowse,
    required this.onOpenTool,
    this.onOpenCategory,
  });

  final VoidCallback onBrowse;
  final OpenMiningTool onOpenTool;
  final void Function(BuildContext context, String categoryId)? onOpenCategory;

  @override
  ConsumerState<StartPage> createState() => _StartPageState();
}

class _StartPageState extends ConsumerState<StartPage> {
  final _search = TextEditingController();
  Timer? _versionTapTimeout;
  var _versionTaps = 0;

  @override
  void dispose() {
    _versionTapTimeout?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _tapVersion() {
    _versionTapTimeout?.cancel();
    if (++_versionTaps < 5) {
      _versionTapTimeout = Timer(const Duration(milliseconds: 1500), () {
        _versionTaps = 0;
      });
      return;
    }
    _versionTaps = 0;
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) {
          final theme = Theme.of(context);
          final secondary = theme.colorScheme.onSurfaceVariant;
          final groupStyle = theme.textTheme.labelMedium?.copyWith(
            color: secondary,
          );
          final creditStyle = theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          );
          return AlertDialog(
            key: const ValueKey('about-credits-dialog'),
            title: const Text('关于与版权致谢'),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '选矿计算助手（mining_assistant）',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$appDisplayVersion · 纯离线本地运行（零网络依赖，全量数据仅保存在本机）',
                  style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                ),
                const SizedBox(height: 16),
                Text('项目发起与设计', style: groupStyle),
                Text('梅零落', style: creditStyle),
                const SizedBox(height: 12),
                Text('AI 联合研发协作', style: groupStyle),
                Text('Gemini、DeepSeek、GPT', style: creditStyle),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('关闭'),
              ),
            ],
          );
        },
      ),
    );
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

    return Scaffold(
      appBar: miningBrandBar(),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            MiningSearchPill(
              fieldKey: const ValueKey('home-tool-search'),
              controller: _search,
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
                  const Expanded(child: MiningHeading('快速分类', section: true)),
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
                  const Expanded(child: MiningHeading('快速分类', section: true)),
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
                  const Expanded(child: MiningHeading('我的常用', section: true)),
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
              child: GestureDetector(
                key: const ValueKey('app-version-easter-egg'),
                behavior: HitTestBehavior.opaque,
                onTap: _tapVersion,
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

  Widget _categoryQuickGrid(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          constraints.maxWidth < 300 ||
          MediaQuery.textScalerOf(context).scale(16) > 24;
      final tileWidth = compact
          ? constraints.maxWidth
          : (constraints.maxWidth - 10) / 2;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final category in miningCategories)
            SizedBox(
              width: tileWidth,
              child: _QuickCategoryChip(
                category: category,
                onTap: () {
                  if (widget.onOpenCategory case final open?) {
                    open(context, category.id);
                  } else {
                    widget.onBrowse();
                  }
                },
              ),
            ),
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.title,
                      maxLines: 1,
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
