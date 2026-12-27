import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

import 'package:mining_core/mining_core.dart';

import 'batch_comparison.dart';

part 'batch_xlsx_summary.dart';
part 'xlsx_writer.dart';

const xlsxMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const xlsxFileExtension = '.xlsx';

final class BatchExportItem {
  const BatchExportItem({
    required this.title,
    required this.calculatedAt,
    required this.report,
    this.memo,
  });

  final String title;
  final DateTime calculatedAt;
  final BatchBalanceReport report;
  final String? memo;

  String get displayLabel {
    final m = memo?.trim() ?? '';
    if (m.isNotEmpty) return m;
    return title.trim().isEmpty ? '批次试验' : title.trim();
  }
}

final class MeasuredFeedGrade {
  const MeasuredFeedGrade({required this.value, required this.unit});

  final double value;
  final MiningUnit unit;
}

/// Generates an OOXML (.xlsx) workbook using pure Dart (zero third-party deps).
///
/// - Header cells declare units; data cells store pure numbers.
/// - Derived cells store Excel `<f>` formulas and cached `<v>` values.
/// - Single batch exports to 1 sheet (`批次汇总`).
/// - Multiple batches export to 2 sheets: `批次对比总表` (Sheet1) referencing
///   `批次明细` (Sheet2) via cross-sheet formulas.
Uint8List buildBatchBalanceXlsx({
  required List<BatchExportItem> items,
  Map<String, MeasuredFeedGrade> measuredFeedGrades = const {},
}) {
  if (items.isEmpty) {
    throw ArgumentError.value(items, 'items', 'At least one batch is required');
  }
  final files = <String, Uint8List>{'_rels/.rels': _utf8(_rootRelsXml)};

  if (items.length == 1) {
    final sheetXml = _buildSingleBatchSheet(items.single);
    files['[Content_Types].xml'] = _utf8(_contentTypesXml(sheetCount: 1));
    files['xl/workbook.xml'] = _utf8(_workbookXml(['批次汇总']));
    files['xl/_rels/workbook.xml.rels'] = _utf8(
      _workbookRelsXml(sheetCount: 1),
    );
    files['xl/styles.xml'] = _utf8(_stylesXml);
    files['xl/worksheets/sheet1.xml'] = _utf8(sheetXml);
  } else {
    final detail = _buildMultiBatchDetailSheet(items);
    final summary = _buildMultiBatchSummarySheet(
      items,
      detail.anchors,
      measuredFeedGrades,
    );
    files['[Content_Types].xml'] = _utf8(_contentTypesXml(sheetCount: 2));
    files['xl/workbook.xml'] = _utf8(_workbookXml(['批次对比总表', '批次明细']));
    files['xl/_rels/workbook.xml.rels'] = _utf8(
      _workbookRelsXml(sheetCount: 2),
    );
    files['xl/styles.xml'] = _utf8(_stylesXml);
    files['xl/worksheets/sheet1.xml'] = _utf8(summary);
    files['xl/worksheets/sheet2.xml'] = _utf8(detail.xml);
  }

  return _buildZip(files);
}

// ---------------------------------------------------------------------------
// Sheet builders
// ---------------------------------------------------------------------------

final class _DetailAnchor {
  _DetailAnchor({
    required this.totalDryCell,
    required this.concYieldCell,
    required this.concGradeCells,
    required this.concRecoveryCells,
    required this.feedGradeCells,
    required this.components,
  });

  final String totalDryCell;
  final String? concYieldCell;
  final Map<String, String> concGradeCells;
  final Map<String, String> concRecoveryCells;
  final Map<String, String> feedGradeCells;
  final Map<String, BatchComponentSpec> components;
}

String _buildSingleBatchSheet(BatchExportItem item) {
  final writer = _SheetWriter();
  _writeBatchBlock(writer, item, startRow: 1, batchIndex: 1, freeze: true);
  return writer.buildXml();
}

({String xml, List<_DetailAnchor> anchors}) _buildMultiBatchDetailSheet(
  List<BatchExportItem> items,
) {
  final writer = _SheetWriter();
  final anchors = <_DetailAnchor>[];
  var row = 1;
  for (final (index, item) in items.indexed) {
    final result = _writeBatchBlock(
      writer,
      item,
      startRow: row,
      batchIndex: index + 1,
      freeze: false,
    );
    anchors.add(result.anchor);
    row = result.nextRow + 2;
  }
  return (xml: writer.buildXml(), anchors: anchors);
}

({int nextRow, _DetailAnchor anchor}) _writeBatchBlock(
  _SheetWriter w,
  BatchExportItem item, {
  required int startRow,
  required int batchIndex,
  required bool freeze,
}) {
  final report = item.report;
  final hasTare = report.uniformTare != null;
  final hasConc = report.concentrateRow != null;
  final massUnit = report.massUnit.symbol;
  final comps = report.components;
  final gradeUnitOf = {
    for (final comp in comps)
      comp.id:
          report.productRows.firstOrNull?.metrics[comp.id]?.gradeUnit ??
          MiningUnit.percent,
  };

  var r = startRow;
  w.setString(r, 1, '批次 $batchIndex：${item.displayLabel}', style: _styleTitle);
  w.setString(
    r,
    3,
    '计算时间：${_formatIsoLocal(item.calculatedAt)}',
    style: _styleMeta,
  );
  r++;

  String? tareCellRef;
  if (hasTare) {
    w.setString(r, 1, '统一皮重 ($massUnit)', style: _styleMetaBold);
    w.setNumber(r, 2, report.uniformTare!, style: _styleNum);
    tareCellRef = _absCell(r, 2);
    r++;
  }

  final headerRow = r;
  var col = 1;
  w.setString(headerRow, col++, '产品名称', style: _styleHeader);
  w.setString(headerRow, col++, '类别', style: _styleHeader);
  final grossCol = hasTare ? col++ : null;
  if (grossCol != null) {
    w.setString(headerRow, grossCol, '毛重 ($massUnit)', style: _styleHeader);
  }
  final dryCol = col++;
  w.setString(headerRow, dryCol, '净干重 ($massUnit)', style: _styleHeader);
  final yieldCol = col++;
  w.setString(headerRow, yieldCol, '产率 (%)', style: _styleHeader);

  final compCols = <String, ({int grade, int mass, int dist, int? extra})>{};
  for (final comp in comps) {
    final name = comp.displayName;
    final gu = gradeUnitOf[comp.id]!.symbol;
    final gCol = col++;
    w.setString(headerRow, gCol, '$name 品位 ($gu)', style: _styleHeader);
    final mCol = col++;
    w.setString(headerRow, mCol, '$name 金属量 ($massUnit)', style: _styleHeader);
    final dCol = col++;
    w.setString(headerRow, dCol, '$name 分布率 (%)', style: _styleHeader);
    int? eCol;
    if (hasConc) {
      eCol = col++;
      w.setString(
        headerRow,
        eCol,
        comp.isImpurity ? '$name 降幅 (%)' : '$name 富集比',
        style: _styleHeader,
      );
    }
    compCols[comp.id] = (grade: gCol, mass: mCol, dist: dCol, extra: eCol);
  }
  final totalCols = col - 1;
  for (var c = 1; c <= totalCols; c++) {
    w.ensureColWidth(c, c == 1 ? 18 : (c == 2 ? 10 : 15));
  }
  if (freeze) {
    w.freezeRows = headerRow;
    w.freezeCols = 1;
  }

  r++;
  final firstProdRow = r;
  final prodRowByRole = <BatchProductRole, List<int>>{
    for (final role in BatchProductRole.values) role: <int>[],
  };
  for (final row in report.productRows) {
    if (row.role != null) prodRowByRole[row.role!]!.add(r);
    r++;
  }
  final lastProdRow = r - 1;

  // Locate summary row indices in advance so product yield/distribution can
  // reference the total row directly.
  final summaryRowIndex = <BatchSummaryRowKind, int>{};
  var sr = r;
  for (final sRow in report.summaryRows) {
    summaryRowIndex[sRow.kind] = sr++;
  }
  final totalRowIdx = summaryRowIndex[BatchSummaryRowKind.totalFeed]!;
  final totalDryAbs = _absCell(totalRowIdx, dryCol);

  // Fill product rows.
  var curRow = firstProdRow;
  for (final row in report.productRows) {
    w.setString(curRow, 1, row.label, style: _styleText);
    w.setString(curRow, 2, row.role?.label ?? '', style: _styleTextCenter);
    if (grossCol != null && tareCellRef != null) {
      w.setNumber(curRow, grossCol, row.grossMass ?? 0, style: _styleNum);
      w.setFormula(
        curRow,
        dryCol,
        '${_cell(curRow, grossCol)}-$tareCellRef',
        cached: row.dryMass,
        style: _styleNum,
      );
    } else {
      w.setNumber(curRow, dryCol, row.dryMass, style: _styleNum);
    }
    w.setFormula(
      curRow,
      yieldCol,
      _ratioFormula(totalDryAbs, '${_cell(curRow, dryCol)}/$totalDryAbs*100'),
      cached: row.yieldPercent,
      style: _styleNum,
    );
    for (final comp in comps) {
      final m = row.metrics[comp.id]!;
      final cc = compCols[comp.id]!;
      final divFactor = _gradeDivisor(gradeUnitOf[comp.id]!);
      final totalMassAbs = _absCell(totalRowIdx, cc.mass);
      w.setNumber(curRow, cc.grade, m.grade, style: _styleNum);
      w.setFormula(
        curRow,
        cc.mass,
        divFactor == 1
            ? '${_cell(curRow, dryCol)}*${_cell(curRow, cc.grade)}'
            : '${_cell(curRow, dryCol)}*${_cell(curRow, cc.grade)}/$divFactor',
        cached: m.containedMass,
        style: _styleNum,
      );
      w.setFormula(
        curRow,
        cc.dist,
        _ratioFormula(
          totalMassAbs,
          '${_cell(curRow, cc.mass)}/$totalMassAbs*100',
        ),
        cached: m.distributionPercent,
      );
    }
    curRow++;
  }

  // Fill summary rows.
  final concGradeCells = <String, String>{};
  final concRecoveryCells = <String, String>{};
  final feedGradeCells = <String, String>{};
  String? concYieldCell;
  for (final sRow in report.summaryRows) {
    final rowIdx = summaryRowIndex[sRow.kind]!;
    final styleText = sRow.kind == BatchSummaryRowKind.totalFeed
        ? _styleTotalText
        : _styleSummaryText;
    final styleNum = sRow.kind == BatchSummaryRowKind.totalFeed
        ? _styleTotalNum
        : _styleSummaryNum;

    w.setString(rowIdx, 1, sRow.label, style: styleText);
    w.setString(rowIdx, 2, '汇总', style: styleText);

    final memberRows = switch (sRow.kind) {
      BatchSummaryRowKind.concentrateSubtotal =>
        prodRowByRole[BatchProductRole.concentrate]!,
      BatchSummaryRowKind.tailingsSubtotal =>
        prodRowByRole[BatchProductRole.tailings]!,
      BatchSummaryRowKind.unmarkedSubtotal =>
        prodRowByRole[BatchProductRole.unmarked]!,
      BatchSummaryRowKind.totalFeed => [
        for (var i = firstProdRow; i <= lastProdRow; i++) i,
      ],
      BatchSummaryRowKind.product => const <int>[],
    };

    String sumFormula(int c) => _sumFormulaForRows(memberRows, c);
    if (grossCol != null) {
      w.setFormula(
        rowIdx,
        grossCol,
        sumFormula(grossCol),
        cached: sRow.grossMass ?? 0,
        style: styleNum,
      );
    }
    w.setFormula(
      rowIdx,
      dryCol,
      sumFormula(dryCol),
      cached: sRow.dryMass,
      style: styleNum,
    );
    w.setFormula(
      rowIdx,
      yieldCol,
      _ratioFormula(totalDryAbs, '${_cell(rowIdx, dryCol)}/$totalDryAbs*100'),
      cached: sRow.yieldPercent,
      style: styleNum,
    );
    if (sRow.kind == BatchSummaryRowKind.concentrateSubtotal) {
      concYieldCell = _cell(rowIdx, yieldCol);
    }

    for (final comp in comps) {
      final m = sRow.metrics[comp.id]!;
      final cc = compCols[comp.id]!;
      final key = comp.displayName.toLowerCase();
      final mulFactor = _gradeDivisor(gradeUnitOf[comp.id]!);
      final totalMassAbs = _absCell(totalRowIdx, cc.mass);

      w.setFormula(
        rowIdx,
        cc.mass,
        sumFormula(cc.mass),
        cached: m.containedMass,
        style: styleNum,
      );
      w.setFormula(
        rowIdx,
        cc.grade,
        mulFactor == 1
            ? 'IF(${_cell(rowIdx, dryCol)}=0,0,${_cell(rowIdx, cc.mass)}/${_cell(rowIdx, dryCol)})'
            : 'IF(${_cell(rowIdx, dryCol)}=0,0,${_cell(rowIdx, cc.mass)}/${_cell(rowIdx, dryCol)}*$mulFactor)',
        cached: m.grade,
        style: styleNum,
      );
      w.setFormula(
        rowIdx,
        cc.dist,
        _ratioFormula(
          totalMassAbs,
          '${_cell(rowIdx, cc.mass)}/$totalMassAbs*100',
        ),
        cached: m.distributionPercent,
        style: styleNum,
      );

      if (sRow.kind == BatchSummaryRowKind.totalFeed) {
        feedGradeCells[key] = _cell(rowIdx, cc.grade);
      }
      if (sRow.kind == BatchSummaryRowKind.concentrateSubtotal) {
        concGradeCells[key] = _cell(rowIdx, cc.grade);
        concRecoveryCells[key] = _cell(rowIdx, cc.dist);
        if (cc.extra != null) {
          final concG = _cell(rowIdx, cc.grade);
          final feedG = _cell(totalRowIdx, cc.grade);
          _writeEnrichment(
            w,
            rowIdx,
            cc.extra!,
            feed: feedG,
            concentrate: concG,
            concentrateMassOrYield: _cell(rowIdx, dryCol),
            metric: m,
            impurity: comp.isImpurity,
            style: styleNum,
          );
        }
      }
    }
  }

  return (
    nextRow: sr,
    anchor: _DetailAnchor(
      totalDryCell: _cell(totalRowIdx, dryCol),
      concYieldCell: concYieldCell,
      concGradeCells: concGradeCells,
      concRecoveryCells: concRecoveryCells,
      feedGradeCells: feedGradeCells,
      components: {
        for (final comp in comps) comp.displayName.toLowerCase(): comp,
      },
    ),
  );
}

// A numeric zero is valid when the numerator alone is zero. Leave the
// formula live even for an initially undefined ratio so later edits work.
String _ratioFormula(String denominator, String expression) =>
    'IF($denominator=0,"无定义",$expression)';

void _writeEnrichment(
  _SheetWriter writer,
  int row,
  int col, {
  required String feed,
  required String concentrate,
  required String concentrateMassOrYield,
  required BatchComponentMetrics metric,
  required bool impurity,
  int style = _styleNum,
}) {
  final ratio = '$concentrate/$feed';
  final expression = impurity ? '(1-$ratio)*100' : ratio;
  final enrichment = metric.enrichmentRatio;
  final decrease = metric.impurityDecreasePercent;
  // A component can be marked differently across batches. The comparison
  // sheet uses the first batch's column semantics for the whole column.
  final cached = impurity
      ? decrease ?? (enrichment == null ? null : (1 - enrichment) * 100)
      : enrichment ?? (decrease == null ? null : 1 - decrease / 100);
  writer.setFormula(
    row,
    col,
    'IF(OR($feed=0,$concentrateMassOrYield=0),"无定义",$expression)',
    cached: cached,
    style: style,
  );
}

double _gradeDivisor(MiningUnit unit) => switch (unit) {
  MiningUnit.percent => 100,
  MiningUnit.gradeGramsPerTonne => 1000000,
  _ => 1,
};

String _pow10Int(int exp) => '1${'0' * exp}';

String _scaleFormula(String expr, MiningUnit from, MiningUnit to) {
  if (from == to) return expr;
  final diff = from.scaleExponent - to.scaleExponent;
  if (diff == 0) return expr;
  return diff > 0 ? '$expr*${_pow10Int(diff)}' : '$expr/${_pow10Int(-diff)}';
}

String _formatIsoLocal(DateTime time) {
  final t = time.toLocal();
  String p(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${p(t.month)}-${p(t.day)} ${p(t.hour)}:${p(t.minute)}:${p(t.second)}';
}
