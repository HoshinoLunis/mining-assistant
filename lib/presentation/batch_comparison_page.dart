import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../app/providers.dart';
import '../application/batch_balance_snapshot.dart';
import '../application/batch_comparison.dart';
import '../application/record_repository.dart';
import 'batch_export_dialog.dart';
import 'calculator_form_input.dart';
import 'mining_widgets.dart';
import 'result_format.dart';

/// Compares >= 2 saved batch test records side by side with optional measured
/// feed grade checks (absolute & relative errors) and dual-sheet `.xlsx` export.
class BatchComparisonPage extends ConsumerStatefulWidget {
  const BatchComparisonPage({super.key, required this.records});

  final List<SavedCalculation> records;

  @override
  ConsumerState<BatchComparisonPage> createState() =>
      _BatchComparisonPageState();
}

final class _DecodedBatch {
  const _DecodedBatch({required this.record, required this.report});
  final SavedCalculation record;
  final BatchBalanceReport report;

  String get displayName {
    final memo = record.snapshot.memo?.trim() ?? '';
    if (memo.isNotEmpty) return memo;
    return '批次 #${record.id}';
  }
}

class _BatchComparisonPageState extends ConsumerState<BatchComparisonPage> {
  late final List<_DecodedBatch> _batches;
  late final List<BatchComponentColumn> _components;
  final _measuredControllers = <String, TextEditingController>{};
  final _measuredUnits = <String, MiningUnit>{};
  String? _selectedCompKey;
  bool _checkExpanded = true;

  @override
  void initState() {
    super.initState();
    _batches = [
      for (final record in widget.records)
        if (decodeBatchBalanceReport(record.snapshot) case final report?)
          _DecodedBatch(record: record, report: report),
    ];
    _components = alignBatchComponents(_batches.map((batch) => batch.report));
    for (final comp in _components) {
      _measuredControllers[comp.key] = TextEditingController();
      _measuredUnits[comp.key] = comp.unit;
    }
  }

  @override
  void dispose() {
    for (final c in _measuredControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // Parse each field once. The export button and table use the same
  // validated values, including the unit selected for this component.
  _FeedChecks _feedChecks() {
    final grades = <String, MeasuredFeedGrade>{};
    final errors = <String, String>{};
    final comparisons = <String, Map<int, FeedGradeComparison>>{};
    for (final comp in _components) {
      final raw = _measuredControllers[comp.key]!.text.trim();
      if (raw.isEmpty) continue;
      try {
        final measured = Measurement.parse(
          raw,
          _measuredUnits[comp.key]!,
        ).inUnit(comp.unit);
        final values = <int, FeedGradeComparison>{};
        for (final batch in _batches) {
          final spec = _findComp(batch.report, comp.key);
          final metric = batch.report.totalRow.metrics[spec?.id];
          if (metric == null) continue;
          values[batch.record.id] = compareFeedGrades(
            calculated: Measurement(metric.grade, metric.gradeUnit),
            measured: measured,
          );
        }
        comparisons[comp.key] = values;
        grades[comp.key] = MeasuredFeedGrade(
          value: measured.value,
          unit: measured.unit,
        );
      } on UnitException catch (error) {
        errors[comp.key] = calculatorUnitMessage(error.code);
      }
    }
    return (grades: grades, errors: errors, comparisons: comparisons);
  }

  @override
  Widget build(BuildContext context) {
    final places = ref.watch(
      calculatorDecimalPlacesProvider('batch_test_balance'),
    );
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final checks = _feedChecks();
    final baseMassUnit =
        _batches.firstOrNull?.report.massUnit ?? MiningUnit.gram;
    final visibleComps = _selectedCompKey == null
        ? _components
        : _components
              .where((c) => c.key == _selectedCompKey)
              .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: Text('多批次对比（${_batches.length} 组）'),
        actions: [
          if (_batches.isNotEmpty)
            FilledButton.tonalIcon(
              key: const ValueKey('batch-compare-export-xlsx'),
              onPressed: checks.errors.isNotEmpty
                  ? null
                  : () => exportBatchXlsxDialog(
                      context,
                      ref.read(formulaFileServiceProvider),
                      [
                        for (final b in _batches)
                          BatchExportItem(
                            title: b.displayName,
                            calculatedAt: b.record.snapshot.calculatedAt,
                            memo: b.record.snapshot.memo,
                            report: b.report,
                          ),
                      ],
                      measuredFeedGrades: checks.grades,
                    ),
              icon: const Icon(Icons.table_view_rounded, size: 17),
              label: const Text('导出双 Sheet .xlsx'),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: _batches.isEmpty
          ? const Center(child: MiningEmptyPanel('所选记录无法解码为批次汇总数据。'))
          : SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  MiningSurface(
                    child: ExpansionTile(
                      initiallyExpanded: _checkExpanded,
                      onExpansionChanged: (v) =>
                          setState(() => _checkExpanded = v),
                      shape: const Border(),
                      collapsedShape: const Border(),
                      title: Text(
                        '实测给矿品位校核（选填）',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        checks.errors.isEmpty
                            ? '填写后自动计算各批次反算原矿相对实测给矿的绝对/相对误差，并写入导出表格'
                            : '请先修正实测给矿品位后再导出。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      children: [
                        for (final comp in _components)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: TextField(
                                    key: ValueKey(
                                      'compare-measured-${comp.key}',
                                    ),
                                    controller: _measuredControllers[comp.key]!,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    decoration:
                                        calculatorFieldDecoration(
                                          context,
                                          '实测给矿 ${comp.name} 品位',
                                          hint: '留空不校核',
                                        ).copyWith(
                                          errorText: checks.errors[comp.key],
                                          errorMaxLines: 4,
                                        ),
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 3,
                                  child: CalculatorDropdown<MiningUnit>(
                                    label: '单位',
                                    value: _measuredUnits[comp.key]!,
                                    values: calculatorUnits(
                                      QuantityKind.massFraction,
                                      includeGradeGramsPerTonne: true,
                                    ),
                                    display: (u) => u.symbol,
                                    enabled: true,
                                    onChanged: (u) => setState(
                                      () => _measuredUnits[comp.key] = u,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_components.length >= 2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              key: const ValueKey('compare-filter-all'),
                              label: const Text('全部组分'),
                              selected: _selectedCompKey == null,
                              onSelected: (selected) {
                                if (selected) {
                                  setState(() => _selectedCompKey = null);
                                }
                              },
                            ),
                            for (final comp in _components)
                              ChoiceChip(
                                key: ValueKey('compare-filter-${comp.key}'),
                                label: Text(
                                  comp.isImpurity
                                      ? '${comp.name}（杂质）'
                                      : comp.name,
                                ),
                                selected: _selectedCompKey == comp.key,
                                onSelected: (selected) {
                                  setState(
                                    () => _selectedCompKey = selected
                                        ? comp.key
                                        : null,
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  _buildComparisonTable(
                    context,
                    baseMassUnit: baseMassUnit,
                    visibleComps: visibleComps,
                    comparisons: checks.comparisons,
                    places: places,
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildComparisonTable(
    BuildContext context, {
    required MiningUnit baseMassUnit,
    required List<BatchComponentColumn> visibleComps,
    required Map<String, Map<int, FeedGradeComparison>> comparisons,
    required int places,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cols = <_CompareCol>[
      _CompareCol(
        '合计干重\n(${baseMassUnit.symbol})',
        90,
        (b) => (
          text: formatQuantity(
            Measurement(
              b.report.totalRow.dryMass,
              b.report.massUnit,
            ).inUnit(baseMassUnit).value,
            '',
            places,
          ),
          warn: false,
        ),
      ),
      _CompareCol(
        '精矿产率\n(%)',
        78,
        (b) => (
          text: b.report.concentrateRow == null
              ? '—'
              : formatQuantity(
                  b.report.concentrateRow!.yieldPercent,
                  '',
                  places,
                ),
          warn: false,
        ),
      ),
      for (final comp in visibleComps) ...[
        _CompareCol('精矿${comp.name}品位\n(${comp.unit.symbol})', 96, (b) {
          final pair = _findComp(b.report, comp.key);
          final m = pair == null
              ? null
              : b.report.concentrateRow?.metrics[pair.id];
          if (m == null) return (text: '—', warn: false);
          return (
            text: formatQuantity(
              Measurement(m.grade, m.gradeUnit).inUnit(comp.unit).value,
              '',
              places,
            ),
            warn: false,
          );
        }),
        _CompareCol('精矿${comp.name}回收率\n(%)', 92, (b) {
          final pair = _findComp(b.report, comp.key);
          final dist = pair == null
              ? null
              : b.report.concentrateRow?.metrics[pair.id]?.distributionPercent;
          return (
            text: dist == null ? '—' : formatQuantity(dist, '', places),
            warn: false,
          );
        }),
        _CompareCol('反算原矿${comp.name}\n(${comp.unit.symbol})', 96, (b) {
          final pair = _findComp(b.report, comp.key);
          final m = pair == null ? null : b.report.totalRow.metrics[pair.id];
          if (m == null) return (text: '—', warn: false);
          return (
            text: formatQuantity(
              Measurement(m.grade, m.gradeUnit).inUnit(comp.unit).value,
              '',
              places,
            ),
            warn: false,
          );
        }),
        if (comparisons[comp.key] case final values?) ...[
          _CompareCol('${comp.name}绝对误差\n(${comp.unit.symbol})', 96, (b) {
            final diff = values[b.record.id]?.difference;
            if (diff == null) return (text: '—', warn: false);
            final prefix = diff > 0 ? '+' : '';
            return (
              text: '$prefix${formatQuantity(diff, '', places)}',
              warn: false,
            );
          }),
          _CompareCol('${comp.name}相对误差\n(%)', 92, (b) {
            final check = values[b.record.id];
            if (check == null) return (text: '—', warn: false);
            final rel = check.relativePercent;
            if (rel == null) return (text: '无定义', warn: false);
            final prefix = rel > 0 ? '+' : '';
            return (
              text: '$prefix${formatQuantity(rel, '%', places)}',
              warn: check.exceedsFivePercent,
            );
          }),
        ],
      ],
    ];

    const frozenWidth = 132.0;
    const headerHeight = 46.0;
    const rowHeight = 46.0;

    return DecoratedBox(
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
            SizedBox(
              width: frozenWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: headerHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      border: Border(
                        right: BorderSide(color: colors.outlineVariant),
                      ),
                    ),
                    child: Text(
                      '批次 / 备注',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  for (final b in _batches)
                    Container(
                      height: rowHeight,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: colors.outlineVariant.withValues(alpha: 0.6),
                          ),
                          right: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                      child: Text(
                        b.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        for (final col in cols)
                          Container(
                            width: col.width,
                            height: headerHeight,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.centerRight,
                            color: colors.surfaceContainerHigh,
                            child: Text(
                              col.title,
                              textAlign: TextAlign.right,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                    for (final b in _batches)
                      Container(
                        height: rowHeight,
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: colors.outlineVariant.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            for (final col in cols)
                              () {
                                final cell = col.valueFor(b);
                                return Container(
                                  width: col.width,
                                  height: rowHeight,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  alignment: Alignment.centerRight,
                                  color: cell.warn
                                      ? colors.errorContainer.withValues(
                                          alpha: 0.6,
                                        )
                                      : null,
                                  child: Text(
                                    cell.text,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cell.warn
                                          ? colors.onErrorContainer
                                          : colors.onSurface,
                                      fontWeight: cell.warn
                                          ? FontWeight.w700
                                          : FontWeight.normal,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                );
                              }(),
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
    );
  }

  BatchComponentSpec? _findComp(BatchBalanceReport report, String lowerKey) {
    for (final c in report.components) {
      if (c.displayName.toLowerCase() == lowerKey) return c;
    }
    return null;
  }
}

typedef _FeedChecks = ({
  Map<String, MeasuredFeedGrade> grades,
  Map<String, String> errors,
  Map<String, Map<int, FeedGradeComparison>> comparisons,
});

final class _CompareCol {
  const _CompareCol(this.title, this.width, this.valueFor);
  final String title;
  final double width;
  final ({String text, bool warn}) Function(_DecodedBatch batch) valueFor;
}
