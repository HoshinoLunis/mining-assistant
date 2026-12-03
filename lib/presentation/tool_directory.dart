import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../app/providers.dart';
import '../application/custom_formula_snapshot.dart';
import 'calculator_catalog.dart';
import 'calculator_guides.dart';
import 'mining_widgets.dart';
import 'tool_favorite_button.dart';

typedef OpenMiningTool = void Function(BuildContext context, MiningTool tool);

class MiningCategory {
  const MiningCategory(this.id, this.title, this.icon, this.description);

  final String id;
  final String title;
  final IconData icon;
  final String description;

  List<Calculator> get calculators => calculatorGroups[title]!;
}

const miningCategories = [
  MiningCategory(
    'metrics',
    '选矿指标',
    Icons.analytics_outlined,
    '计算产率、品位、回收率与样品质量。',
  ),
  MiningCategory(
    'reagents',
    '药剂配制与用量',
    Icons.science_outlined,
    '换算药剂浓度、配制体积与干矿单耗。',
  ),
  MiningCategory(
    'slurry',
    '矿浆计算',
    Icons.water_drop_outlined,
    '计算矿浆密度、固体含量与调水量。',
  ),
  MiningCategory(
    'particle',
    '粒度分析',
    Icons.grain,
    '计算单筛细度、快速筛析及 D50、D80、D90 等分位粒径。',
  ),
];

class MiningTool {
  const MiningTool(
    this.id,
    this.title,
    this.icon, [
    this.calculator,
    this.categoryId,
  ]) : customFormula = null;

  MiningTool.custom(CustomFormulaSpec formula)
    : id = customFormulaToolId(formula.id),
      title = formula.name,
      icon = Icons.functions,
      calculator = null,
      categoryId = null,
      customFormula = formula;

  final String id;
  final String title;
  final IconData icon;
  final Calculator? calculator;
  final String? categoryId;
  final CustomFormulaSpec? customFormula;

  String? get description => switch (customFormula) {
    final formula? =>
      formula.description.isEmpty
          ? [
              formula.resultLabel,
              formula.resultUnit,
            ].where((part) => part.isNotEmpty).join(' · ')
          : formula.description,
    null => calculatorGuides[id]?.description,
  };
}

const unitHandbookTool = MiningTool(
  'unit_handbook',
  '单位手册',
  Icons.menu_book_outlined,
  null,
  'particle',
);

const generalCalculatorTool = MiningTool(
  generalCalculatorId,
  generalCalculatorTitle,
  Icons.calculate_outlined,
  null,
  'metrics',
);

final auxiliaryTools = [
  generalCalculatorTool,
  MiningTool(
    conversionCalculator.id,
    conversionCalculator.title,
    Icons.swap_horiz_rounded,
    conversionCalculator,
    'metrics',
  ),
  unitHandbookTool,
];

const _calculatorIcons = <String, IconData>{
  'dry_mass_yield': Icons.donut_large_outlined,
  'component_grade': Icons.percent,
  'contained_component_mass': Icons.scale_outlined,
  'metal_recovery': Icons.filter_alt_outlined,
  'product_recovery': Icons.account_tree_outlined,
  'weighted_grade': Icons.functions,
  'batch_test_balance': Icons.table_chart_outlined,
  'three_grade': Icons.looks_3_outlined,
  'yield_grade_recovery': Icons.change_history_outlined,
  'net_mass': Icons.balance_outlined,
  'moisture_from_wet_dry': Icons.water_drop_rounded,
  'dry_mass_from_moisture': Icons.water_drop_outlined,
  'reagent_mass_from_volume': Icons.science_outlined,
  'final_volume_from_mass': Icons.biotech_outlined,
  'mass_volume_percent': Icons.percent,
  'reagent_mass_from_fraction': Icons.pie_chart_outline,
  'reagent_consumption': Icons.medication_outlined,
  'dosage_from_volume': Icons.calculate_outlined,
  'volume_from_dosage': Icons.opacity_outlined,
  'slurry_solids_fraction': Icons.pie_chart_outline,
  'slurry_density': Icons.speed_outlined,
  'slurry_density_flask': Icons.science_outlined,
  'solids_mass_concentration': Icons.grain,
  'solids_fraction_from_concentration': Icons.sync_alt,
  'slurry_water_adjustment': Icons.water_drop_outlined,
  'slurry_pulp_properties': Icons.water_outlined,
  'slurry_mixing': Icons.merge_type,
  'single_sieve_fineness': Icons.filter_list,
  'rapid_sieve_fineness': Icons.filter_alt_outlined,
};

final miningTools = {
  for (final category in miningCategories)
    for (final calculator in category.calculators)
      calculator.id: MiningTool(
        calculator.id,
        calculator.title,
        _calculatorIcons[calculator.id] ?? category.icon,
        calculator,
        category.id,
      ),
  for (final tool in auxiliaryTools) tool.id: tool,
};

const _searchAliases = <String, String>{
  generalCalculatorId:
      '通用 计算器 科学计算 四则运算 算术 sin cos tan ln lg exp sqrt 根号 幂次 Ans 百分号',
  'dry_mass_yield': '产量 收率',
  'component_grade': '化验 含量',
  'contained_component_mass': '金属量 含量',
  'metal_recovery': '回收率 金属 原矿 作业给矿',
  'product_recovery': '回收率 金属 精矿 尾矿',
  'weighted_grade': '平均品位 混合品位',
  'batch_test_balance': '批次试验 干重 毛重 统一皮重 精矿 反算原矿 富集比 杂质 品位降幅',
  'three_grade': '三品位 产率 回收率 富集比 给矿对原矿产率',
  'yield_grade_recovery': '产率 品位 回收率 互算 反算 富集比 三角公式',
  'net_mass': '净重 净质量 去皮 称重',
  'moisture_from_wet_dry': '含水率 水分 烘干 湿重 干重 测水 水分质量',
  'dry_mass_from_moisture': '含水率 水分 湿重 干重 折干',
  'mass_volume_percent': 'm/V w/v 药剂浓度',
  'reagent_mass_from_fraction': '药剂浓度',
  'dosage_from_volume': '多段 加药 药剂溶液体积 mL g/t 单耗',
  'slurry_water_adjustment': '调水 加水 减水 浓度',
  'slurry_pulp_properties': '矿浆浓度 水量 液固比 理论密度 矿浆体积 取样',
  'slurry_mixing': '多股 混合 合流 矿浆 浓度 液固比',
  'slurry_density_flask': '浓度壶 矿浆浓度 矿石密度 真密度 液固比 比重壶',
  'particle_size_d80': 'Dx D10 D50 D80 D90 P80 目数 筛网 筛分 粒径',
  'single_sieve_fineness': '细度 筛上 筛下 磨矿细度 -200目 粒度',
  'rapid_sieve_fineness': '快速筛析法 湿筛 浓度壶 满水壶重 筛上补水 磨矿细度',
  'unit_conversion': '粒径 目数 μm mm g/t m/V',
  'unit_handbook': '单位 换算 目数 μm mm g/t m/V',
};

final _toolSearchIndex = {
  for (final tool in miningTools.values)
    tool: [
      tool.title,
      tool.description,
      tool.calculator?.description,
      _searchAliases[tool.id],
      for (final input in tool.calculator?.inputs ?? const <CalculatorInput>[])
        '${input.label} ${input.unit.symbol}',
    ].whereType<String>().join(' ').toLowerCase(),
};

final _toolSearchTerms = RegExp(r'\s+');

Iterable<MiningTool> searchMiningTools(
  String query, {
  Iterable<CustomFormulaSpec> customFormulas = const [],
}) sync* {
  final terms = query.trim().toLowerCase().split(_toolSearchTerms);
  yield* _toolSearchIndex.entries
      .where((entry) => terms.every(entry.value.contains))
      .map((entry) => entry.key);
  for (final formula in customFormulas) {
    final fields = [
      formula.name,
      formula.description,
      formula.resultLabel,
      formula.resultUnit,
      for (final variable in formula.variables) ...[
        variable.label,
        variable.unit,
      ],
    ].join(' ').toLowerCase();
    if (terms.every(fields.contains)) yield MiningTool.custom(formula);
  }
}

class MiningToolList extends StatelessWidget {
  const MiningToolList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => MiningSurface(
    child: Column(
      children: [
        for (final (index, widget) in children.indexed) ...[
          if (index != 0) const Divider(height: 1, indent: 64, endIndent: 14),
          widget,
        ],
      ],
    ),
  );
}

class MiningToolRow extends StatelessWidget {
  const MiningToolRow(
    this.tool, {
    super.key,
    required this.section,
    required this.onOpenTool,
    this.description,
    this.highlighted = false,
    this.trailing,
  });

  final MiningTool tool;
  final String section;
  final OpenMiningTool onOpenTool;
  final String? description;
  final bool highlighted;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final titleColor = highlighted
        ? colors.onPrimaryContainer
        : colors.onSurface;
    final subtitleColor = highlighted
        ? colors.onPrimaryContainer.withValues(alpha: 0.78)
        : colors.onSurfaceVariant;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            key: ValueKey('$section-tool-${tool.id}'),
            onTap: () => onOpenTool(context, tool),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
              child: Row(
                children: [
                  MiningTileIcon(
                    tool.icon,
                    highlighted: highlighted,
                    categoryId: tool.categoryId,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tool.title,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(color: titleColor),
                        ),
                        if (description case final text?)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: subtitleColor),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          height: 24,
          child: VerticalDivider(
            width: 12,
            thickness: 1,
            color: highlighted
                ? colors.onPrimaryContainer.withValues(alpha: 0.18)
                : colors.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(right: trailing == null ? 6 : 0),
          child: ToolFavoriteButton(
            key: ValueKey('$section-favorite-${tool.id}'),
            identifier: tool.id,
            title: tool.title,
            highlighted: highlighted,
          ),
        ),
        ?trailing,
      ],
    );
  }
}
