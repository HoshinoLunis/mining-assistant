part of 'batch_xlsx_exporter.dart';

String _buildMultiBatchSummarySheet(
  List<BatchExportItem> items,
  List<_DetailAnchor> anchors,
  Map<String, MeasuredFeedGrade> measuredFeedGrades,
) {
  const detailSheetRef = "'批次明细'";
  final w = _SheetWriter();

  final columns = alignBatchComponents(items.map((item) => item.report));

  var r = 1;
  w.setString(r++, 1, '多批次试验对比总表（动态跨表引用）', style: _styleTitle);

  // Optional measured feed grade input block for absolute & relative error.
  final measuredCellRefs = <String, String>{};
  final measuredValues = <String, Measurement>{};
  for (final component in columns) {
    final key = component.key;
    final mg = measuredFeedGrades[key];
    if (mg == null) continue;
    final targetUnit = component.unit;
    final converted = Measurement(mg.value, mg.unit).inUnit(targetUnit);
    w.setString(
      r,
      1,
      '实测给矿 ${component.name} 品位 (${targetUnit.symbol})',
      style: _styleMetaBold,
    );
    w.setNumber(r, 2, converted.value, style: _styleNum);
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
  for (final component in columns) {
    final key = component.key;
    final name = component.name;
    final unitSym = component.unit.symbol;
    final cg = col++;
    w.setString(headerRow, cg, '精矿 $name 品位 ($unitSym)', style: _styleHeader);
    final cr = col++;
    w.setString(headerRow, cr, '精矿 $name 回收率 (%)', style: _styleHeader);
    final ex = col++;
    w.setString(
      headerRow,
      ex,
      component.isImpurity ? '$name 降幅 (%)' : '$name 富集比',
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
    w.setFormula(
      r,
      2,
      massRef,
      cached: Measurement(
        report.totalRow.dryMass,
        report.massUnit,
      ).inUnit(baseMassUnit).value,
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

    for (final component in columns) {
      final key = component.key;
      final cc = compCols[key]!;
      final compSpec = anchor.components[key];
      if (compSpec == null) {
        w.setString(r, cc.concGrade, '—', style: _styleTextCenter);
        w.setString(r, cc.concRec, '—', style: _styleTextCenter);
        w.setString(r, cc.extra, '—', style: _styleTextCenter);
        w.setString(r, cc.feedGrade, '—', style: _styleTextCenter);
        continue;
      }
      final targetUnit = component.unit;
      final feedMetric = report.totalRow.metrics[compSpec.id]!;
      final sourceUnit = feedMetric.gradeUnit;

      String scaleRef(String cell) =>
          _scaleFormula('$detailSheetRef!$cell', sourceUnit, targetUnit);

      final concMetric = report.concentrateRow?.metrics[compSpec.id];

      if (anchor.concGradeCells[key] case final cgCell?
          when concMetric != null) {
        w.setFormula(
          r,
          cc.concGrade,
          scaleRef(cgCell),
          cached: Measurement(
            concMetric.grade,
            sourceUnit,
          ).inUnit(targetUnit).value,
          style: _styleNum,
        );
      } else {
        w.setString(r, cc.concGrade, '—', style: _styleTextCenter);
      }
      if (anchor.concRecoveryCells[key] case final crCell?
          when concMetric != null) {
        w.setFormula(
          r,
          cc.concRec,
          '$detailSheetRef!$crCell',
          cached: concMetric.distributionPercent,
          style: _styleNum,
        );
      } else {
        w.setString(r, cc.concRec, '—', style: _styleTextCenter);
      }
      if (concMetric != null) {
        _writeEnrichment(
          w,
          r,
          cc.extra,
          feed: _cell(r, cc.feedGrade),
          concentrate: _cell(r, cc.concGrade),
          concentrateMassOrYield: _cell(r, 3),
          metric: concMetric,
          impurity: component.isImpurity,
        );
      } else {
        w.setString(r, cc.extra, '—', style: _styleTextCenter);
      }

      final fgCell = anchor.feedGradeCells[key]!;
      final feed = Measurement(feedMetric.grade, sourceUnit);
      w.setFormula(
        r,
        cc.feedGrade,
        scaleRef(fgCell),
        cached: feed.inUnit(targetUnit).value,
        style: _styleNum,
      );

      if (cc.absErr != null && cc.relErr != null) {
        final mgRef = measuredCellRefs[key]!;
        final check = compareFeedGrades(
          calculated: feed,
          measured: measuredValues[key]!,
        );
        final thisFeedCell = _cell(r, cc.feedGrade);
        w.setFormula(
          r,
          cc.absErr!,
          '$thisFeedCell-$mgRef',
          cached: check.difference,
          style: _styleNum,
        );
        w.setFormula(
          r,
          cc.relErr!,
          _ratioFormula(mgRef, '($thisFeedCell-$mgRef)/$mgRef*100'),
          cached: check.relativePercent,
          style: _styleNum,
        );
      }
    }
    r++;
  }

  return w.buildXml();
}
