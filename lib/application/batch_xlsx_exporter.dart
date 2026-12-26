import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

import 'package:mining_core/mining_core.dart';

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
    required this.concEnrichCells,
    required this.concDecreaseCells,
    required this.feedGradeCells,
    required this.compUnits,
    required this.compDisplayNames,
    required this.compIsImpurity,
  });

  final String totalDryCell;
  final String? concYieldCell;
  final Map<String, String> concGradeCells;
  final Map<String, String> concRecoveryCells;
  final Map<String, String> concEnrichCells;
  final Map<String, String> concDecreaseCells;
  final Map<String, String> feedGradeCells;
  final Map<String, MiningUnit> compUnits;
  final Map<String, String> compDisplayNames;
  final Map<String, bool> compIsImpurity;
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
      'IF($totalDryAbs=0,0,${_cell(curRow, dryCol)}/$totalDryAbs*100)',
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
      if (m.distributionPercent != null) {
        w.setFormula(
          curRow,
          cc.dist,
          'IF($totalMassAbs=0,0,${_cell(curRow, cc.mass)}/$totalMassAbs*100)',
          cached: m.distributionPercent!,
          style: _styleNum,
        );
      } else {
        w.setFormula(
          curRow,
          cc.dist,
          'IF($totalMassAbs=0,0,${_cell(curRow, cc.mass)}/$totalMassAbs*100)',
          cached: 0,
          style: _styleNum,
        );
      }
    }
    curRow++;
  }

  // Fill summary rows.
  final concGradeCells = <String, String>{};
  final concRecoveryCells = <String, String>{};
  final concEnrichCells = <String, String>{};
  final concDecreaseCells = <String, String>{};
  final feedGradeCells = <String, String>{};
  final compUnits = <String, MiningUnit>{};
  final compDisplayNames = <String, String>{};
  final compIsImpurity = <String, bool>{};
  for (final comp in comps) {
    final key = comp.displayName.toLowerCase();
    compUnits[key] = gradeUnitOf[comp.id]!;
    compDisplayNames[key] = comp.displayName;
    compIsImpurity[key] = comp.isImpurity;
  }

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
      sRow.kind == BatchSummaryRowKind.totalFeed
          ? 'IF($totalDryAbs=0,0,${_cell(rowIdx, dryCol)}/$totalDryAbs*100)'
          : 'IF($totalDryAbs=0,0,${_cell(rowIdx, dryCol)}/$totalDryAbs*100)',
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
        'IF($totalMassAbs=0,0,${_cell(rowIdx, cc.mass)}/$totalMassAbs*100)',
        cached: m.distributionPercent ?? 0,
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
          if (comp.isImpurity) {
            if (m.impurityDecreasePercent != null) {
              w.setFormula(
                rowIdx,
                cc.extra!,
                'IF($feedG=0,0,(1-$concG/$feedG)*100)',
                cached: m.impurityDecreasePercent!,
                style: styleNum,
              );
              concDecreaseCells[key] = _cell(rowIdx, cc.extra!);
            } else if (m.enrichmentRatio != null) {
              w.setFormula(
                rowIdx,
                cc.extra!,
                'IF($feedG=0,0,(1-$concG/$feedG)*100)',
                cached: (1 - m.enrichmentRatio!) * 100,
                style: styleNum,
              );
              concDecreaseCells[key] = _cell(rowIdx, cc.extra!);
            }
          } else if (m.enrichmentRatio != null) {
            w.setFormula(
              rowIdx,
              cc.extra!,
              'IF($feedG=0,0,$concG/$feedG)',
              cached: m.enrichmentRatio!,
              style: styleNum,
            );
            concEnrichCells[key] = _cell(rowIdx, cc.extra!);
          }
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
      concEnrichCells: concEnrichCells,
      concDecreaseCells: concDecreaseCells,
      feedGradeCells: feedGradeCells,
      compUnits: compUnits,
      compDisplayNames: compDisplayNames,
      compIsImpurity: compIsImpurity,
    ),
  );
}

String _buildMultiBatchSummarySheet(
  List<BatchExportItem> items,
  List<_DetailAnchor> anchors,
  Map<String, MeasuredFeedGrade> measuredFeedGrades,
) {
  const detailSheetRef = "'批次明细'";
  final w = _SheetWriter();

  // Union all components case-insensitively, keeping the first occurrence unit.
  final compOrder = <String>[];
  final compName = <String, String>{};
  final compUnit = <String, MiningUnit>{};
  final compImpurity = <String, bool>{};
  for (final anchor in anchors) {
    for (final key in anchor.compUnits.keys) {
      if (!compUnit.containsKey(key)) {
        compOrder.add(key);
        compUnit[key] = anchor.compUnits[key]!;
        compName[key] = anchor.compDisplayNames[key]!;
        compImpurity[key] = anchor.compIsImpurity[key] ?? false;
      }
    }
  }

  var r = 1;
  w.setString(r++, 1, '多批次试验对比总表（动态跨表引用）', style: _styleTitle);

  // Optional measured feed grade input block for absolute & relative error.
  final measuredCellRefs = <String, String>{};
  final measuredValues = <String, double>{};
  for (final key in compOrder) {
    final mg = measuredFeedGrades[key];
    if (mg == null) continue;
    final targetUnit = compUnit[key]!;
    final converted = Measurement(mg.value, mg.unit).inUnit(targetUnit).value;
    w.setString(
      r,
      1,
      '实测给矿 ${compName[key]} 品位 (${targetUnit.symbol})',
      style: _styleMetaBold,
    );
    w.setNumber(r, 2, converted, style: _styleNum);
    measuredCellRefs[key] = _absCell(r, 2);
    measuredValues[key] = converted;
    r++;
  }
  if (measuredCellRefs.isNotEmpty) r++;

  final headerRow = r;
  final baseMassUnit = items.first.report.massUnit;
  var col = 1;
  w.setString(headerRow, col++, '批次 / 备注', style: _styleHeader);
  w.setString(
    headerRow,
    col++,
    '合计干重 (${baseMassUnit.symbol})',
    style: _styleHeader,
  );
  w.setString(headerRow, col++, '精矿产率 (%)', style: _styleHeader);
  final compCols =
      <
        String,
        ({
          int concGrade,
          int concRec,
          int extra,
          int feedGrade,
          int? absErr,
          int? relErr,
        })
      >{};
  for (final key in compOrder) {
    final name = compName[key]!;
    final unitSym = compUnit[key]!.symbol;
    final cg = col++;
    w.setString(headerRow, cg, '精矿 $name 品位 ($unitSym)', style: _styleHeader);
    final cr = col++;
    w.setString(headerRow, cr, '精矿 $name 回收率 (%)', style: _styleHeader);
    final ex = col++;
    w.setString(
      headerRow,
      ex,
      compImpurity[key]! ? '$name 降幅 (%)' : '$name 富集比',
      style: _styleHeader,
    );
    final fg = col++;
    w.setString(headerRow, fg, '反算原矿 $name ($unitSym)', style: _styleHeader);
    int? ae;
    int? re;
    if (measuredCellRefs.containsKey(key)) {
      ae = col++;
      w.setString(headerRow, ae, '$name 绝对误差 ($unitSym)', style: _styleHeader);
      re = col++;
      w.setString(headerRow, re, '$name 相对误差 (%)', style: _styleHeader);
    }
    compCols[key] = (
      concGrade: cg,
      concRec: cr,
      extra: ex,
      feedGrade: fg,
      absErr: ae,
      relErr: re,
    );
  }
  for (var c = 1; c < col; c++) {
    w.ensureColWidth(c, c == 1 ? 22 : 16);
  }
  w.freezeRows = headerRow;
  w.freezeCols = 1;

  r++;
  for (final (idx, item) in items.indexed) {
    final anchor = anchors[idx];
    final report = item.report;
    w.setString(r, 1, item.displayLabel, style: _styleText);

    final massRef = _scaleFormula(
      '$detailSheetRef!${anchor.totalDryCell}',
      report.massUnit,
      baseMassUnit,
    );
    final massFactor = _unitScaleFactor(report.massUnit, baseMassUnit);
    w.setFormula(
      r,
      2,
      massRef,
      cached: report.totalRow.dryMass * massFactor,
      style: _styleNum,
    );

    if (anchor.concYieldCell != null && report.concentrateRow != null) {
      w.setFormula(
        r,
        3,
        '$detailSheetRef!${anchor.concYieldCell}',
        cached: report.concentrateRow!.yieldPercent,
        style: _styleNum,
      );
    } else {
      w.setString(r, 3, '—', style: _styleTextCenter);
    }

    for (final key in compOrder) {
      final cc = compCols[key]!;
      final sourceUnit = anchor.compUnits[key];
      if (sourceUnit == null) {
        w.setString(r, cc.concGrade, '—', style: _styleTextCenter);
        w.setString(r, cc.concRec, '—', style: _styleTextCenter);
        w.setString(r, cc.extra, '—', style: _styleTextCenter);
        w.setString(r, cc.feedGrade, '—', style: _styleTextCenter);
        continue;
      }
      final targetUnit = compUnit[key]!;
      final gFactor = _unitScaleFactor(sourceUnit, targetUnit);
      final compSpec = report.components
          .where((c) => c.displayName.toLowerCase() == key)
          .first;

      String scaleRef(String cell) =>
          _scaleFormula('$detailSheetRef!$cell', sourceUnit, targetUnit);

      final concMetric = report.concentrateRow?.metrics[compSpec.id];
      final feedMetric = report.totalRow.metrics[compSpec.id]!;

      if (anchor.concGradeCells[key] case final cgCell?
          when concMetric != null) {
        w.setFormula(
          r,
          cc.concGrade,
          scaleRef(cgCell),
          cached: concMetric.grade * gFactor,
          style: _styleNum,
        );
      } else {
        w.setString(r, cc.concGrade, '—', style: _styleTextCenter);
      }
      if (anchor.concRecoveryCells[key] case final crCell?
          when concMetric?.distributionPercent != null) {
        w.setFormula(
          r,
          cc.concRec,
          '$detailSheetRef!$crCell',
          cached: concMetric!.distributionPercent!,
          style: _styleNum,
        );
      } else {
        w.setString(r, cc.concRec, '—', style: _styleTextCenter);
      }
      if (compImpurity[key]!) {
        if (anchor.concDecreaseCells[key] case final decCell?
            when concMetric != null) {
          final cached =
              concMetric.impurityDecreasePercent ??
              (concMetric.enrichmentRatio == null
                  ? 0
                  : (1 - concMetric.enrichmentRatio!) * 100);
          w.setFormula(
            r,
            cc.extra,
            '$detailSheetRef!$decCell',
            cached: cached,
            style: _styleNum,
          );
        } else if (concMetric != null &&
            anchor.concGradeCells.containsKey(key)) {
          final thisConc = _cell(r, cc.concGrade);
          final thisFeed = _cell(r, cc.feedGrade);
          final concG = concMetric.grade * gFactor;
          final feedG = feedMetric.grade * gFactor;
          w.setFormula(
            r,
            cc.extra,
            'IF($thisFeed=0,0,(1-$thisConc/$thisFeed)*100)',
            cached: feedG == 0 ? 0 : (1 - concG / feedG) * 100,
            style: _styleNum,
          );
        } else {
          w.setString(r, cc.extra, '—', style: _styleTextCenter);
        }
      } else {
        if (anchor.concEnrichCells[key] case final enrCell?
            when concMetric?.enrichmentRatio != null) {
          w.setFormula(
            r,
            cc.extra,
            '$detailSheetRef!$enrCell',
            cached: concMetric!.enrichmentRatio!,
            style: _styleNum,
          );
        } else if (concMetric != null &&
            anchor.concGradeCells.containsKey(key)) {
          final thisConc = _cell(r, cc.concGrade);
          final thisFeed = _cell(r, cc.feedGrade);
          final concG = concMetric.grade * gFactor;
          final feedG = feedMetric.grade * gFactor;
          w.setFormula(
            r,
            cc.extra,
            'IF($thisFeed=0,0,$thisConc/$thisFeed)',
            cached: feedG == 0 ? 0 : concG / feedG,
            style: _styleNum,
          );
        } else {
          w.setString(r, cc.extra, '—', style: _styleTextCenter);
        }
      }

      final fgCell = anchor.feedGradeCells[key]!;
      final convertedFeed = feedMetric.grade * gFactor;
      w.setFormula(
        r,
        cc.feedGrade,
        scaleRef(fgCell),
        cached: convertedFeed,
        style: _styleNum,
      );

      if (cc.absErr != null && cc.relErr != null) {
        final mgRef = measuredCellRefs[key]!;
        final mgVal = measuredValues[key]!;
        final thisFeedCell = _cell(r, cc.feedGrade);
        w.setFormula(
          r,
          cc.absErr!,
          '$thisFeedCell-$mgRef',
          cached: convertedFeed - mgVal,
          style: _styleNum,
        );
        w.setFormula(
          r,
          cc.relErr!,
          'IF($mgRef=0,0,($thisFeedCell-$mgRef)/$mgRef*100)',
          cached: mgVal == 0 ? 0 : (convertedFeed - mgVal) / mgVal * 100,
          style: _styleNum,
        );
      }
    }
    r++;
  }

  return w.buildXml();
}

// ---------------------------------------------------------------------------
// Worksheet XML writer
// ---------------------------------------------------------------------------

const _styleDefault = 0;
const _styleTitle = 1;
const _styleHeader = 2;
const _styleText = 3;
const _styleTextCenter = 4;
const _styleNum = 5;
const _styleSummaryText = 6;
const _styleSummaryNum = 7;
const _styleTotalText = 8;
const _styleTotalNum = 9;
const _styleMeta = 10;
const _styleMetaBold = 11;

final class _SheetCell {
  const _SheetCell.string(this.value, this.style)
    : formula = null,
      numeric = null;
  const _SheetCell.number(this.numeric, this.style)
    : formula = null,
      value = null;
  const _SheetCell.formula(this.formula, this.numeric, this.style)
    : value = null;

  final String? value;
  final String? formula;
  final double? numeric;
  final int style;
}

final class _SheetWriter {
  final _rows = <int, Map<int, _SheetCell>>{};
  final _colWidths = <int, double>{};
  int freezeRows = 0;
  int freezeCols = 0;

  void ensureColWidth(int col, double width) {
    final prev = _colWidths[col] ?? 0;
    if (width > prev) _colWidths[col] = width;
  }

  void setString(int row, int col, String value, {int style = _styleDefault}) {
    (_rows[row] ??= {})[col] = _SheetCell.string(value, style);
  }

  void setNumber(int row, int col, double value, {int style = _styleNum}) {
    final safe = value.isFinite ? value : 0.0;
    (_rows[row] ??= {})[col] = _SheetCell.number(safe, style);
  }

  void setFormula(
    int row,
    int col,
    String formula, {
    required double cached,
    int style = _styleNum,
  }) {
    final safe = cached.isFinite ? cached : 0.0;
    (_rows[row] ??= {})[col] = _SheetCell.formula(formula, safe, style);
  }

  String buildXml() {
    final buf = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
      );
    if (freezeRows > 0 || freezeCols > 0) {
      final topLeft = _cell(freezeRows + 1, freezeCols + 1);
      buf
        ..write('<sheetViews><sheetView workbookViewId="0">')
        ..write(
          '<pane ${freezeCols > 0 ? 'xSplit="$freezeCols" ' : ''}'
          '${freezeRows > 0 ? 'ySplit="$freezeRows" ' : ''}'
          'topLeftCell="$topLeft" activePane="bottomRight" state="frozen"/>',
        )
        ..write('</sheetView></sheetViews>');
    }
    if (_colWidths.isNotEmpty) {
      final sortedCols = _colWidths.keys.toList()..sort();
      buf.write('<cols>');
      for (final c in sortedCols) {
        buf.write(
          '<col min="$c" max="$c" width="${_colWidths[c]}" customWidth="1"/>',
        );
      }
      buf.write('</cols>');
    }
    buf.write('<sheetData>');
    final sortedRows = _rows.keys.toList()..sort();
    for (final r in sortedRows) {
      final rowMap = _rows[r]!;
      final sortedCols = rowMap.keys.toList()..sort();
      buf.write('<row r="$r">');
      for (final c in sortedCols) {
        final ref = _cell(r, c);
        final cell = rowMap[c]!;
        if (cell.formula != null) {
          buf.write(
            '<c r="$ref" s="${cell.style}">'
            '<f>${_xmlEscape(cell.formula!)}</f>'
            '<v>${_formatXmlNumber(cell.numeric!)}</v>'
            '</c>',
          );
        } else if (cell.numeric != null) {
          buf.write(
            '<c r="$ref" s="${cell.style}">'
            '<v>${_formatXmlNumber(cell.numeric!)}</v>'
            '</c>',
          );
        } else {
          buf.write(
            '<c r="$ref" t="inlineStr" s="${cell.style}">'
            '<is><t xml:space="preserve">${_xmlEscape(cell.value ?? '')}</t></is>'
            '</c>',
          );
        }
      }
      buf.write('</row>');
    }
    buf
      ..write('</sheetData>')
      ..write('</worksheet>');
    return buf.toString();
  }
}

// ---------------------------------------------------------------------------
// Helpers & static OOXML templates
// ---------------------------------------------------------------------------

String _colLetter(int colIndex) {
  var n = colIndex;
  final buf = StringBuffer();
  while (n > 0) {
    final rem = (n - 1) % 26;
    buf.writeCharCode(65 + rem);
    n = (n - 1) ~/ 26;
  }
  return buf.toString().split('').reversed.join();
}

String _cell(int row, int col) => '${_colLetter(col)}$row';
String _absCell(int row, int col) => '\$${_colLetter(col)}\$$row';

String _sumFormulaForRows(List<int> rows, int col) {
  if (rows.isEmpty) return '0';
  final colStr = _colLetter(col);
  // Compress contiguous runs into ranges like A5:A7.
  final parts = <String>[];
  var start = rows.first;
  var prev = rows.first;
  for (final r in rows.skip(1)) {
    if (r == prev + 1) {
      prev = r;
    } else {
      parts.add(start == prev ? '$colStr$start' : '$colStr$start:$colStr$prev');
      start = prev = r;
    }
  }
  parts.add(start == prev ? '$colStr$start' : '$colStr$start:$colStr$prev');
  return 'SUM(${parts.join(',')})';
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

double _unitScaleFactor(MiningUnit from, MiningUnit to) {
  if (from == to) return 1;
  final diff = from.scaleExponent - to.scaleExponent;
  return double.parse('1e$diff');
}

String _formatXmlNumber(double value) {
  if (value == 0) return '0';
  if (value == value.roundToDouble() && value.abs() < 1e15) {
    return value.toInt().toString();
  }
  return value.toString();
}

String _formatIsoLocal(DateTime time) {
  final t = time.toLocal();
  String p(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${p(t.month)}-${p(t.day)} ${p(t.hour)}:${p(t.minute)}:${p(t.second)}';
}

String _xmlEscape(String input) => input
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

Uint8List _utf8(String value) => Uint8List.fromList(utf8.encode(value));

const _rootRelsXml =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
    '</Relationships>';

String _contentTypesXml({required int sheetCount}) {
  final sheets = [
    for (var i = 1; i <= sheetCount; i++)
      '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
  ].join();
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '$sheets'
      '</Types>';
}

String _workbookXml(List<String> sheetNames) {
  final sheets = [
    for (final (i, name) in sheetNames.indexed)
      '<sheet name="${_xmlEscape(name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>',
  ].join();
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets>$sheets</sheets>'
      '<calcPr calcId="191029" fullCalcOnLoad="1"/>'
      '</workbook>';
}

String _workbookRelsXml({required int sheetCount}) {
  final sheetRels = [
    for (var i = 1; i <= sheetCount; i++)
      '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>',
  ].join();
  final styleId = sheetCount + 1;
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '$sheetRels'
      '<Relationship Id="rId$styleId" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>';
}

const _stylesXml =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="1">'
    '<numFmt numFmtId="164" formatCode="0.000"/>'
    '</numFmts>'
    '<fonts count="4">'
    '<font><sz val="11"/><name val="Microsoft YaHei"/></font>'
    '<font><b/><sz val="13"/><color rgb="FF1B4D7E"/><name val="Microsoft YaHei"/></font>'
    '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Microsoft YaHei"/></font>'
    '<font><b/><sz val="11"/><color rgb="FF1A1C1E"/><name val="Microsoft YaHei"/></font>'
    '</fonts>'
    '<fills count="6">'
    '<fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FF1B4D7E"/></patternFill></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFD6E4F2"/></patternFill></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFFCE7C8"/></patternFill></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFF2F5F8"/></patternFill></fill>'
    '</fills>'
    '<borders count="2">'
    '<border><left/><right/><top/><bottom/><diagonal/></border>'
    '<border>'
    '<left style="thin"><color rgb="FFC7D0DA"/></left>'
    '<right style="thin"><color rgb="FFC7D0DA"/></right>'
    '<top style="thin"><color rgb="FFC7D0DA"/></top>'
    '<bottom style="thin"><color rgb="FFC7D0DA"/></bottom>'
    '<diagonal/>'
    '</border>'
    '</borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="12">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>' // 0 default
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>' // 1 title
    '<xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>' // 2 header
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 3 text
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>' // 4 text center
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>' // 5 num
    '<xf numFmtId="0" fontId="3" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 6 summary text
    '<xf numFmtId="164" fontId="3" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>' // 7 summary num
    '<xf numFmtId="0" fontId="3" fillId="4" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 8 total text
    '<xf numFmtId="164" fontId="3" fillId="4" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>' // 9 total num
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>' // 10 meta
    '<xf numFmtId="0" fontId="3" fillId="5" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>' // 11 meta bold
    '</cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '</styleSheet>';

// ---------------------------------------------------------------------------
// Minimal PKZIP writer (Deflate via dart:io ZLibCodec + IEEE CRC-32)
// ---------------------------------------------------------------------------

final List<int> _crc32Table = List<int>.generate(256, (i) {
  var c = i;
  for (var j = 0; j < 8; j++) {
    c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
  }
  return c;
}, growable: false);

int _crc32(Uint8List bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc = _crc32Table[(crc ^ byte) & 0xFF] ^ (crc >>> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

Uint8List _buildZip(Map<String, Uint8List> entries) {
  final codec = ZLibCodec(raw: true);
  final out = BytesBuilder(copy: false);
  final central = BytesBuilder(copy: false);
  var offset = 0;

  for (final entry in entries.entries) {
    final nameBytes = utf8.encode(entry.key);
    final data = entry.value;
    final crc = _crc32(data);
    final compressed = Uint8List.fromList(codec.encode(data));

    final localHeader = ByteData(30)
      ..setUint32(0, 0x04034B50, Endian.little)
      ..setUint16(4, 20, Endian.little) // version needed
      ..setUint16(6, 0x0800, Endian.little) // UTF-8 filename flag
      ..setUint16(8, 8, Endian.little) // DEFLATE
      ..setUint16(10, 0, Endian.little)
      ..setUint16(12, 0x5421, Endian.little) // fixed DOS date 2022-01-01
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, compressed.length, Endian.little)
      ..setUint32(22, data.length, Endian.little)
      ..setUint16(26, nameBytes.length, Endian.little)
      ..setUint16(28, 0, Endian.little);
    out
      ..add(localHeader.buffer.asUint8List())
      ..add(nameBytes)
      ..add(compressed);

    final cdHeader = ByteData(46)
      ..setUint32(0, 0x02014B50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(8, 0x0800, Endian.little)
      ..setUint16(10, 8, Endian.little)
      ..setUint16(12, 0, Endian.little)
      ..setUint16(14, 0x5421, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, compressed.length, Endian.little)
      ..setUint32(24, data.length, Endian.little)
      ..setUint16(28, nameBytes.length, Endian.little)
      ..setUint16(30, 0, Endian.little)
      ..setUint16(32, 0, Endian.little)
      ..setUint16(34, 0, Endian.little)
      ..setUint16(36, 0, Endian.little)
      ..setUint32(38, 0, Endian.little)
      ..setUint32(42, offset, Endian.little);
    central
      ..add(cdHeader.buffer.asUint8List())
      ..add(nameBytes);

    offset += 30 + nameBytes.length + compressed.length;
  }

  final cdBytes = central.toBytes();
  final eocd = ByteData(22)
    ..setUint32(0, 0x06054B50, Endian.little)
    ..setUint16(4, 0, Endian.little)
    ..setUint16(6, 0, Endian.little)
    ..setUint16(8, entries.length, Endian.little)
    ..setUint16(10, entries.length, Endian.little)
    ..setUint32(12, cdBytes.length, Endian.little)
    ..setUint32(16, offset, Endian.little)
    ..setUint16(20, 0, Endian.little);
  out
    ..add(cdBytes)
    ..add(eocd.buffer.asUint8List());
  return out.toBytes();
}
