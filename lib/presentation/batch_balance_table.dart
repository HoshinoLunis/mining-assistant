import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import 'result_format.dart';

/// Structured batch balance table with a frozen leading column, horizontal
/// scrolling for metric columns, and optional per-component filtering.
class BatchBalanceTableView extends StatefulWidget {
  const BatchBalanceTableView({
    super.key,
    required this.report,
    required this.places,
    this.onPrecisionChanged,
    this.onShowSteps,
    this.onExportXlsx,
    this.compact = false,
  });

  final BatchBalanceReport report;
  final int places;
  final ValueChanged<int>? onPrecisionChanged;
  final VoidCallback? onShowSteps;
  final VoidCallback? onExportXlsx;
  final bool compact;

  @override
  State<BatchBalanceTableView> createState() => _BatchBalanceTableViewState();
}

class _BatchBalanceTableViewState extends State<BatchBalanceTableView> {
  String? _selectedComponentId;

  @override
  void didUpdateWidget(covariant BatchBalanceTableView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedComponentId != null &&
        (widget.report.components.length !=
                oldWidget.report.components.length ||
            !widget.report.components.any(
              (c) => c.id == _selectedComponentId,
            ))) {
      _selectedComponentId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final visibleComponents = _selectedComponentId == null
        ? report.components
        : report.components
              .where((c) => c.id == _selectedComponentId)
              .toList(growable: false);
    final allRows = [...report.productRows, ...report.summaryRows];
    final hasTare = report.uniformTare != null;
    final hasConc = report.concentrateRow != null;
    final massUnit = report.massUnit.symbol;
    final columns = _buildColumns(
      visibleComponents,
      hasTare: hasTare,
      hasConc: hasConc,
      massUnit: massUnit,
    );
    const frozenWidth = 128.0;
    final rowHeight = widget.compact ? 42.0 : 48.0;
    const headerHeight = 46.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.onPrecisionChanged != null ||
            widget.onShowSteps != null ||
            widget.onExportXlsx != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  hasTare
                      ? '统一皮重：${formatQuantity(report.uniformTare!, massUnit, widget.places)}'
                      : '共 ${report.productRows.length} 个产品 · ${report.components.length} 个组分',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.onPrecisionChanged case final onPlaces?)
                      PopupMenuButton<int>(
                        key: const ValueKey('batch-table-precision'),
                        tooltip: '显示小数位数',
                        initialValue: widget.places,
                        onSelected: onPlaces,
                        itemBuilder: (_) => [
                          for (
                            var n = minDecimalPlaces;
                            n <= maxDecimalPlaces;
                            n++
                          )
                            PopupMenuItem(value: n, child: Text('$n 位小数')),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.secondaryContainer,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '小数位 ${widget.places}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSecondaryContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Icon(
                                Icons.arrow_drop_down_rounded,
                                size: 16,
                                color: colors.onSecondaryContainer,
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (widget.onShowSteps case final onSteps?)
                      TextButton.icon(
                        key: const ValueKey('batch-table-steps'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: onSteps,
                        icon: const Icon(Icons.functions_rounded, size: 16),
                        label: const Text('步骤'),
                      ),
                    if (widget.onExportXlsx case final onExport?)
                      FilledButton.tonalIcon(
                        key: const ValueKey('batch-table-export-xlsx'),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: onExport,
                        icon: const Icon(Icons.table_view_rounded, size: 16),
                        label: const Text('导出 Excel'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (report.components.length >= 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  ChoiceChip(
                    key: const ValueKey('batch-filter-all'),
                    label: const Text('全部组分'),
                    selected: _selectedComponentId == null,
                    onSelected: (selected) {
                      if (selected) {
                        setState(() => _selectedComponentId = null);
                      }
                    },
                  ),
                  for (final comp in report.components)
                    ChoiceChip(
                      key: ValueKey('batch-filter-${comp.id}'),
                      label: Text(
                        comp.isImpurity
                            ? '${comp.displayName}（杂质）'
                            : comp.displayName,
                      ),
                      selected: _selectedComponentId == comp.id,
                      onSelected: (selected) {
                        setState(
                          () =>
                              _selectedComponentId = selected ? comp.id : null,
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(14),
            color: colors.surfaceContainerLowest,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Frozen leading column (product/summary name + role badge)
                SizedBox(
                  width: frozenWidth,
                  key: const ValueKey('batch-table-frozen-col'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _headerCell(
                        context,
                        '产品 / 汇总',
                        height: headerHeight,
                        alignment: Alignment.centerLeft,
                        rightBorder: true,
                      ),
                      for (final row in allRows)
                        _frozenRowCell(context, row, height: rowHeight),
                    ],
                  ),
                ),
                // Horizontally scrollable data columns
                Expanded(
                  child: SingleChildScrollView(
                    key: const ValueKey('batch-table-scroll'),
                    scrollDirection: Axis.horizontal,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            for (final col in columns)
                              SizedBox(
                                width: col.width,
                                child: _headerCell(
                                  context,
                                  col.title,
                                  height: headerHeight,
                                  alignment: Alignment.centerRight,
                                ),
                              ),
                          ],
                        ),
                        for (final row in allRows)
                          Container(
                            height: rowHeight,
                            decoration: BoxDecoration(
                              color: _rowColor(colors, row),
                              border: Border(
                                top: BorderSide(
                                  color:
                                      row.kind == BatchSummaryRowKind.totalFeed
                                      ? colors.primary.withValues(alpha: 0.35)
                                      : colors.outlineVariant.withValues(
                                          alpha: 0.55,
                                        ),
                                  width:
                                      row.kind ==
                                          BatchSummaryRowKind
                                              .concentrateSubtotal
                                      ? 1.2
                                      : 0.8,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                for (final col in columns)
                                  SizedBox(
                                    width: col.width,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      child: Align(
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          col.valueFor(row, widget.places),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              (row.isSummary
                                                      ? theme
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            )
                                                      : theme
                                                            .textTheme
                                                            .bodySmall)
                                                  ?.copyWith(
                                                    color: _rowTextColor(
                                                      colors,
                                                      row,
                                                    ),
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (report.notes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final note in report.notes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      note,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _headerCell(
    BuildContext context,
    String text, {
    required double height,
    required Alignment alignment,
    bool rightBorder = false,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      alignment: alignment,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        border: rightBorder
            ? Border(right: BorderSide(color: colors.outlineVariant))
            : null,
      ),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: alignment == Alignment.centerLeft
            ? TextAlign.left
            : TextAlign.right,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _frozenRowCell(
    BuildContext context,
    BatchBalanceRow row, {
    required double height,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final roleTag = switch (row.role) {
      BatchProductRole.concentrate => (
        '精',
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      BatchProductRole.tailings => (
        '尾',
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      _ => null,
    };
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: _rowColor(colors, row),
        border: Border(
          top: BorderSide(
            color: row.kind == BatchSummaryRowKind.totalFeed
                ? colors.primary.withValues(alpha: 0.35)
                : colors.outlineVariant.withValues(alpha: 0.55),
            width: row.kind == BatchSummaryRowKind.concentrateSubtotal
                ? 1.2
                : 0.8,
          ),
          right: BorderSide(color: colors.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          if (roleTag != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: roleTag.$2,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                roleTag.$1,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: roleTag.$3,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              row.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style:
                  (row.isSummary
                          ? theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            )
                          : theme.textTheme.bodySmall)
                      ?.copyWith(color: _rowTextColor(colors, row)),
            ),
          ),
        ],
      ),
    );
  }

  Color? _rowColor(ColorScheme colors, BatchBalanceRow row) =>
      switch (row.kind) {
        BatchSummaryRowKind.concentrateSubtotal =>
          colors.primaryContainer.withValues(alpha: 0.45),
        BatchSummaryRowKind.tailingsSubtotal => colors.surfaceContainerLow,
        BatchSummaryRowKind.unmarkedSubtotal =>
          colors.secondaryContainer.withValues(alpha: 0.35),
        BatchSummaryRowKind.totalFeed => colors.tertiaryContainer.withValues(
          alpha: 0.45,
        ),
        BatchSummaryRowKind.product => null,
      };

  Color _rowTextColor(ColorScheme colors, BatchBalanceRow row) =>
      row.kind == BatchSummaryRowKind.totalFeed
      ? colors.onTertiaryContainer
      : colors.onSurface;

  List<_BatchColumn> _buildColumns(
    List<BatchComponentSpec> components, {
    required bool hasTare,
    required bool hasConc,
    required String massUnit,
  }) => [
    if (hasTare)
      _BatchColumn(
        title: '毛重\n($massUnit)',
        width: 82,
        valueFor: (row, places) => row.grossMass == null
            ? '—'
            : formatQuantity(row.grossMass!, '', places),
      ),
    _BatchColumn(
      title: '净干重\n($massUnit)',
      width: 86,
      valueFor: (row, places) => formatQuantity(row.dryMass, '', places),
    ),
    _BatchColumn(
      title: '产率\n(%)',
      width: 74,
      valueFor: (row, places) => formatQuantity(row.yieldPercent, '', places),
    ),
    for (final comp in components) ...[
      _BatchColumn(
        title: '${comp.displayName}品位\n(${_unitSymbolForComp(comp.id)})',
        width: 92,
        valueFor: (row, places) {
          final m = row.metrics[comp.id];
          return m == null ? '—' : formatQuantity(m.grade, '', places);
        },
      ),
      _BatchColumn(
        title: '${comp.displayName}金属量\n($massUnit)',
        width: 92,
        valueFor: (row, places) {
          final m = row.metrics[comp.id];
          return m == null ? '—' : formatQuantity(m.containedMass, '', places);
        },
      ),
      _BatchColumn(
        title: '${comp.displayName}分布率\n(%)',
        width: 88,
        valueFor: (row, places) {
          final dist = row.metrics[comp.id]?.distributionPercent;
          return dist == null ? '无定义' : formatQuantity(dist, '', places);
        },
      ),
      if (hasConc)
        _BatchColumn(
          title: comp.isImpurity
              ? '${comp.displayName}降幅/富集'
              : '${comp.displayName}富集比',
          width: 94,
          valueFor: (row, places) {
            final m = row.metrics[comp.id];
            if (m == null ||
                row.kind != BatchSummaryRowKind.concentrateSubtotal) {
              return '—';
            }
            if (m.impurityDecreasePercent case final dec?) {
              return '降 ${formatQuantity(dec, '%', places)}';
            }
            if (m.enrichmentRatio case final ratio?) {
              return m.impurityIncreased
                  ? '升 ${formatQuantity(ratio, '', places)}x'
                  : formatQuantity(ratio, '', places);
            }
            return '无定义';
          },
        ),
    ],
  ];

  String _unitSymbolForComp(String compId) {
    final row = widget.report.productRows.firstOrNull;
    return row?.metrics[compId]?.gradeUnit.symbol ?? '%';
  }
}

final class _BatchColumn {
  const _BatchColumn({
    required this.title,
    required this.width,
    required this.valueFor,
  });

  final String title;
  final double width;
  final String Function(BatchBalanceRow row, int places) valueFor;
}
