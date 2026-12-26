import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../app/providers.dart';
import '../app/theme.dart';
import 'custom_formula_directory.dart';
import 'mining_widgets.dart';
import 'tool_directory.dart';

class CategoryPage extends ConsumerStatefulWidget {
  const CategoryPage({
    super.key,
    required this.onOpenTool,
    this.onCreateFormula,
    this.onEditFormula,
    this.onImportFormulas,
    this.onExportFormula,
    this.onExportFormulas,
    this.searchFocusNode,
    this.initialCategoryId,
    this.selectedCategoryNotifier,
  });

  final OpenMiningTool onOpenTool;
  final VoidCallback? onCreateFormula;
  final ValueChanged<CustomFormulaSpec>? onEditFormula;
  final VoidCallback? onImportFormulas;
  final ValueChanged<CustomFormulaSpec>? onExportFormula;
  final ValueChanged<List<CustomFormulaSpec>>? onExportFormulas;
  final FocusNode? searchFocusNode;
  final String? initialCategoryId;
  final ValueNotifier<String?>? selectedCategoryNotifier;

  @override
  ConsumerState<CategoryPage> createState() => _CategoryPageState();
}

const _customCategoryId = '__custom__';
const _auxiliaryCategoryId = '__auxiliary__';

class _CategoryPageState extends ConsumerState<CategoryPage> {
  final _search = TextEditingController();
  late String _selectedId =
      widget.selectedCategoryNotifier?.value ??
      widget.initialCategoryId ??
      miningCategories.first.id;

  @override
  void initState() {
    super.initState();
    widget.selectedCategoryNotifier?.addListener(_onExternalCategoryChanged);
  }

  @override
  void didUpdateWidget(covariant CategoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedCategoryNotifier != widget.selectedCategoryNotifier) {
      oldWidget.selectedCategoryNotifier?.removeListener(
        _onExternalCategoryChanged,
      );
      widget.selectedCategoryNotifier?.addListener(_onExternalCategoryChanged);
      _onExternalCategoryChanged();
    }
  }

  void _onExternalCategoryChanged() {
    final next = widget.selectedCategoryNotifier?.value;
    if (next == null || next == _selectedId || !mounted) return;
    setState(() {
      _selectedId = next;
      _search.clear();
    });
  }

  @override
  void dispose() {
    widget.selectedCategoryNotifier?.removeListener(_onExternalCategoryChanged);
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final formulas = ref.watch(customFormulasProvider);
    final isWide = MediaQuery.sizeOf(context).width >= 840;
    return Scaffold(
      appBar: miningBrandBar(),
      body: SafeArea(
        top: false,
        bottom: false,
        child: isWide
            ? _buildDesktopSplit(context, formulas)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  const MiningHeading('工具分类'),
                  const SizedBox(height: 12),
                  MiningSearchPill(
                    fieldKey: const ValueKey('tool-search'),
                    controller: _search,
                    focusNode: widget.searchFocusNode,
                    hintText: '搜索工具，例如 D80、含水率、回收率',
                    onChanged: (_) => setState(() {}),
                    onClear: () => setState(_search.clear),
                  ),
                  const SizedBox(height: 16),
                  if (_search.text.trim().isEmpty)
                    ..._directory(formulas)
                  else
                    _searchResults(formulas.value ?? const []),
                ],
              ),
      ),
    );
  }

  Widget _buildDesktopSplit(
    BuildContext context,
    AsyncValue<List<CustomFormulaSpec>> formulas,
  ) {
    final colors = Theme.of(context).colorScheme;
    final customCount = formulas.value?.length ?? 0;
    final query = _search.text.trim();
    final activeCategory = miningCategories
        .where((c) => c.id == _selectedId)
        .firstOrNull;
    return Row(
      key: const ValueKey('category-desktop-split'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 236,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 20),
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: MiningHeading('分类目录', section: true),
              ),
              const SizedBox(height: 4),
              for (final category in miningCategories)
                _desktopNavItem(
                  key: ValueKey('category-${category.id}'),
                  icon: category.icon,
                  title: category.title,
                  count: category.calculators.length,
                  selected: query.isEmpty && _selectedId == category.id,
                  tone: MiningTheme.categoryTone(context, category.id),
                  onTap: () => setState(() {
                    _selectedId = category.id;
                    widget.selectedCategoryNotifier?.value = category.id;
                    _search.clear();
                  }),
                ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(height: 1),
              ),
              _desktopNavItem(
                key: const ValueKey('category-custom'),
                icon: Icons.functions_rounded,
                title: '自定义公式',
                count: customCount,
                selected: query.isEmpty && _selectedId == _customCategoryId,
                onTap: () => setState(() {
                  _selectedId = _customCategoryId;
                  widget.selectedCategoryNotifier?.value = _customCategoryId;
                  _search.clear();
                }),
              ),
              _desktopNavItem(
                key: const ValueKey('category-auxiliary'),
                icon: Icons.build_outlined,
                title: '辅助工具',
                count: auxiliaryTools.length,
                selected: query.isEmpty && _selectedId == _auxiliaryCategoryId,
                onTap: () => setState(() {
                  _selectedId = _auxiliaryCategoryId;
                  widget.selectedCategoryNotifier?.value = _auxiliaryCategoryId;
                  _search.clear();
                }),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: MiningSearchPill(
                  fieldKey: const ValueKey('tool-search'),
                  controller: _search,
                  focusNode: widget.searchFocusNode,
                  hintText: '跨分类搜索工具（Ctrl+K）',
                  onChanged: (_) => setState(() {}),
                  onClear: () => setState(_search.clear),
                ),
              ),
              const SizedBox(height: 18),
              if (query.isNotEmpty) ...[
                Text(
                  '搜索结果',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                _desktopToolGrid(
                  searchMiningTools(
                    query,
                    customFormulas: formulas.value ?? const [],
                  ).toList(),
                  section: 'search',
                  keyPrefix: '',
                  emptyText: '没有找到匹配的工具',
                ),
              ] else if (_selectedId == _customCategoryId) ...[
                CustomFormulaDirectory(
                  formulas: formulas,
                  onOpen: widget.onOpenTool,
                  onCreate: widget.onCreateFormula,
                  onEdit: widget.onEditFormula,
                  onImport: widget.onImportFormulas,
                  onExport: widget.onExportFormula,
                  onExportSelected: widget.onExportFormulas,
                ),
              ] else if (_selectedId == _auxiliaryCategoryId) ...[
                Text(
                  '辅助工具',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '通用科学计算、物理量单位换算与定义手册。',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                _desktopToolGrid(auxiliaryTools, section: 'auxiliary'),
              ] else if (activeCategory != null) ...[
                Text(
                  activeCategory.title,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  activeCategory.description,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                _desktopToolGrid([
                  for (final calc in activeCategory.calculators)
                    miningTools[calc.id]!,
                ], section: 'category'),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _desktopNavItem({
    required Key key,
    required IconData icon,
    required String title,
    required int count,
    required bool selected,
    required VoidCallback onTap,
    ({Color background, Color foreground})? tone,
  }) {
    final colors = Theme.of(context).colorScheme;
    final bg = selected
        ? (tone?.background ?? colors.primaryContainer)
        : Colors.transparent;
    final fg = selected
        ? (tone?.foreground ?? colors.onPrimaryContainer)
        : colors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 19, color: fg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: selected ? fg : colors.onSurface,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: fg.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: fg, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _desktopToolGrid(
    List<MiningTool> tools, {
    required String section,
    String? keyPrefix,
    String emptyText = '暂无工具',
  }) {
    if (tools.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(
          emptyText,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 820
            ? 3
            : (constraints.maxWidth >= 460 ? 2 : 1);
        const spacing = 12.0;
        final tileWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final tool in tools)
              SizedBox(
                width: tileWidth,
                child: MiningSurface(
                  child: MiningToolRow(
                    key: keyPrefix == null
                        ? null
                        : ValueKey('$keyPrefix${tool.id}'),
                    tool,
                    section: section,
                    description: tool.description,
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
  }

  Widget _searchResults(List<CustomFormulaSpec> formulas) {
    final results = searchMiningTools(
      _search.text,
      customFormulas: formulas,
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
            key: ValueKey(tool.id),
            tool,
            section: 'search',
            description: tool.description,
            onOpenTool: (context, tool) {
              FocusScope.of(context).unfocus();
              widget.onOpenTool(context, tool);
            },
          ),
      ],
    );
  }

  List<Widget> _directory(AsyncValue<List<CustomFormulaSpec>> formulas) => [
    LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth < 300 ||
            MediaQuery.textScalerOf(context).scale(16) > 24;
        final tileWidth = compact
            ? constraints.maxWidth
            : (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final category in miningCategories)
              SizedBox(
                width: tileWidth,
                child: _CategoryTile(
                  category,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CategoryToolsPage(
                        category,
                        onOpenTool: widget.onOpenTool,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
    const SizedBox(height: 12),
    CustomFormulaDirectory(
      formulas: formulas,
      onOpen: widget.onOpenTool,
      onCreate: widget.onCreateFormula,
      onEdit: widget.onEditFormula,
      onImport: widget.onImportFormulas,
      onExport: widget.onExportFormula,
      onExportSelected: widget.onExportFormulas,
    ),
    const SizedBox(height: 20),
    const MiningHeading('辅助工具', section: true),
    const SizedBox(height: 8),
    MiningToolList(
      children: [
        for (final tool in auxiliaryTools)
          MiningToolRow(
            tool,
            section: 'auxiliary',
            description: tool.description,
            onOpenTool: widget.onOpenTool,
          ),
      ],
    ),
  ];
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile(this.category, {required this.onTap});

  final MiningCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = MiningTheme.categoryTone(context, category.id);
    return Material(
      color: tone.background,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('category-${category.id}'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 124),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: tone.foreground.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        category.icon,
                        size: 21,
                        color: tone.foreground,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: tone.foreground.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${category.calculators.length} 项',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tone.foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: tone.foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tone.foreground.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CategoryToolsPage extends StatelessWidget {
  const CategoryToolsPage(this.category, {super.key, required this.onOpenTool});

  final MiningCategory category;
  final OpenMiningTool onOpenTool;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(category.title)),
    body: SafeArea(
      top: false,
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Text(
            category.description,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          MiningToolList(
            children: [
              for (final calculator in category.calculators)
                MiningToolRow(
                  miningTools[calculator.id]!,
                  section: 'category',
                  description: miningTools[calculator.id]!.description,
                  onOpenTool: onOpenTool,
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
