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
  });

  final OpenMiningTool onOpenTool;
  final VoidCallback? onCreateFormula;
  final ValueChanged<CustomFormulaSpec>? onEditFormula;
  final VoidCallback? onImportFormulas;
  final ValueChanged<CustomFormulaSpec>? onExportFormula;
  final ValueChanged<List<CustomFormulaSpec>>? onExportFormulas;

  @override
  ConsumerState<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends ConsumerState<CategoryPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final formulas = ref.watch(customFormulasProvider);
    return Scaffold(
      appBar: miningBrandBar(),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            const MiningHeading('工具分类'),
            const SizedBox(height: 12),
            MiningSearchPill(
              fieldKey: const ValueKey('tool-search'),
              controller: _search,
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
