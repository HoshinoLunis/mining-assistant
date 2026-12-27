import 'exact_amount.dart';
import 'formula_result.dart';
import 'units.dart';
import 'validation.dart';

typedef BatchTestProduct = ({
  String name,
  Measurement mass,
  Measurement mainGrade,
  Measurement? subGrade,
});

typedef _BatchRow = ({
  String name,
  ExactRatio dry,
  ExactRatio main,
  ExactRatio sub,
  bool selected,
});

/// Combines selected products and reconstructs feed grades from all products.
FormulaResult calculateBatchTestBalance({
  required String mainComponent,
  String? subComponent,
  Measurement? uniformTare,
  required List<BatchTestProduct> products,
  required Set<int> selectedIndices,
}) {
  final main = mainComponent.trim();
  final sub = subComponent?.trim() ?? '';
  if (main.isEmpty) {
    throw const FormulaException(FormulaError.invalidBasis, 'mainComponent');
  }
  if (main.toLowerCase() == sub.toLowerCase()) {
    throw const FormulaException(FormulaError.invalidBasis, 'subComponent');
  }
  if (products.isEmpty) {
    throw const FormulaException(FormulaError.emptyProducts, 'products');
  }
  if (selectedIndices.isEmpty ||
      selectedIndices.any((index) => index < 0 || index >= products.length)) {
    throw const FormulaException(
      FormulaError.invalidProductSelection,
      'selectedProducts',
    );
  }
  final unit = products.first.mass.unit;
  if (unit.kind != QuantityKind.mass) {
    throw const UnitException(UnitError.incompatibleUnits);
  }
  final tare = uniformTare == null ? null : ExactAmount(uniformTare, unit);
  final rows = <_BatchRow>[];
  for (final (index, product) in products.indexed) {
    final mass = ExactAmount(product.mass, unit);
    if (tare == null) requireDryMass(product.mass, 'products.$index.mass');
    if (tare != null && tare.compareValues(mass) > 0) {
      throw FormulaException(
        FormulaError.tareExceedsGross,
        'products.$index.mass',
      );
    }
    final dry = ExactRatio.amount(tare == null ? mass : mass.minus(tare));
    final mainGrade = ExactAmount(product.mainGrade, MiningUnit.fraction);
    final subGrade = product.subGrade;
    if (sub.isNotEmpty && subGrade == null) {
      throw FormulaException(
        FormulaError.invalidBasis,
        'products.$index.subGrade',
      );
    }
    rows.add((
      name: product.name.trim().isEmpty
          ? '产品 ${index + 1}'
          : product.name.trim(),
      dry: dry,
      main: dry * ExactRatio.amount(mainGrade),
      sub: sub.isEmpty
          ? ExactRatio.zero
          : dry *
                ExactRatio.amount(ExactAmount(subGrade!, MiningUnit.fraction)),
      selected: selectedIndices.contains(index),
    ));
  }

  final total = _batchTotals(rows);
  final concentrate = _batchTotals(rows.where((row) => row.selected));
  if (total.dry.isZero) {
    throw const FormulaException(FormulaError.zeroDenominator, 'products');
  }
  if (concentrate.dry.isZero) {
    throw const FormulaException(
      FormulaError.nonPositiveValue,
      'selectedProducts',
    );
  }
  const totalDryBasis = '全部产品合计干重';
  final values = <String, Measurement>{
    '合计干重': Measurement(total.dry.toDouble(), unit, basis: dryMassBasis),
    '精矿干重': Measurement(concentrate.dry.toDouble(), unit, basis: dryMassBasis),
  };
  final scalars = <String, ({double value, String unit, String basis})>{};
  final notes = <String>[];
  final stepQuantities = <({double value, String unit})>[];
  final steps = <String>[if (tare != null) '各产品毛重统一扣除 ${tare.quantity} 皮重。'];
  for (final row in rows) {
    final rowDry = row.dry.toDouble();
    final rowYield = _batchPercent(row.dry / total.dry);
    final mainMass = row.main.toDouble();
    final mainDistribution = _distributionPercent(row.main, total.main);
    final subMass = sub.isEmpty ? 0.0 : row.sub.toDouble();
    final subDistribution = sub.isEmpty
        ? null
        : _distributionPercent(row.sub, total.sub);
    steps.add(
      '${row.name}：净干重 $rowDry ${unit.symbol}，'
      '产率 $rowYield %，'
      '$main 质量 $mainMass ${unit.symbol}，'
      '$main 分配率 ${_formatDistribution(mainDistribution)}'
      '${sub.isEmpty ? '' : '，$sub 质量 $subMass ${unit.symbol}，'
                '$sub 分配率 ${_formatDistribution(subDistribution)}'}。',
    );
    stepQuantities.addAll([
      (value: rowDry, unit: unit.symbol),
      (value: rowYield, unit: '%'),
      (value: mainMass, unit: unit.symbol),
      if (mainDistribution != null) (value: mainDistribution, unit: '%'),
      if (sub.isNotEmpty) ...[
        (value: subMass, unit: unit.symbol),
        if (subDistribution != null) (value: subDistribution, unit: '%'),
      ],
    ]);
  }
  final yieldPercent = _batchPercent(concentrate.dry / total.dry);
  steps.add(
    '合计干重 = ${total.dry.toDouble()} ${unit.symbol}，'
    '精矿干重 = ${concentrate.dry.toDouble()} ${unit.symbol}。',
  );
  steps.add('精矿产率 = 精矿干重 ÷ 合计干重 × 100% = $yieldPercent %。');

  void addComponent(
    String name,
    ExactRatio recovered,
    ExactRatio all, {
    required bool impurity,
  }) {
    final concentrateGrade = recovered / concentrate.dry;
    final feedGrade = all / total.dry;
    final concentratePercent = _batchPercent(concentrateGrade);
    final feedPercent = _batchPercent(feedGrade);
    values['精矿 $name 品位'] = Measurement(
      concentratePercent,
      MiningUnit.percent,
      basis: '精矿干重',
    );
    values['反算原矿 $name 品位'] = Measurement(
      feedPercent,
      MiningUnit.percent,
      basis: totalDryBasis,
    );
    steps.add(
      '精矿 $name 品位 = 精矿 $name 质量 ÷ 精矿干重 × 100% = $concentratePercent %。',
    );
    steps.add('反算原矿 $name 品位 = 全部产品 $name 总质量 ÷ 合计干重 × 100% = $feedPercent %。');
    if (!impurity) {
      values['精矿 $name 质量'] = Measurement(
        recovered.toDouble(),
        unit,
        basis: name,
      );
      values['全部产品 $name 总质量'] = Measurement(all.toDouble(), unit, basis: name);
    }
    if (all.isZero) {
      notes.add(
        impurity
            ? '全部产品中 $name 总质量为零，精矿 $name 回收率与品位降幅无定义。'
            : '全部产品中 $name 总质量为零，精矿 $name 回收率与富集比无定义。',
      );
      return;
    }
    final recovery = _batchPercent(recovered / all);
    values['精矿 $name 回收率'] = Measurement(
      recovery,
      MiningUnit.percent,
      basis: '全部产品 $name 总质量',
    );
    steps.add(
      '精矿 $name 回收率 = 精矿 $name 质量 ÷ 全部产品 $name 总质量 × 100% = $recovery %。',
    );
    final enrichment = concentrateGrade / feedGrade;
    if (impurity && enrichment.compareTo(ExactRatio.one) <= 0) {
      final decrease = _batchPercent(ExactRatio.one - enrichment);
      values['$name 品位降幅'] = Measurement(
        decrease,
        MiningUnit.percent,
        basis: '相对反算原矿 $name 品位',
      );
      steps.add('$name 品位降幅 = (1 − 精矿品位 ÷ 反算原矿品位) × 100% = $decrease %。');
    } else {
      final ratio = enrichment.toDouble();
      scalars['$name 富集比'] = (value: ratio, unit: '', basis: '精矿品位与反算原矿品位之比');
      steps.add('$name 富集比 = 精矿品位 ÷ 反算原矿品位 = $ratio。');
      if (impurity) notes.add('精矿 $name 品位高于反算原矿，未发生品位降幅。');
    }
  }

  addComponent(main, concentrate.main, total.main, impurity: false);
  if (sub.isNotEmpty) {
    addComponent(sub, concentrate.sub, total.sub, impurity: true);
  }
  return FormulaResult(
    formulaId: 'batch_test_balance',
    formulaVersion: '1',
    resultLabel: '精矿产率',
    value: Measurement(yieldPercent, MiningUnit.percent, basis: totalDryBasis),
    additionalValues: values,
    additionalScalars: scalars,
    notes: notes,
    steps: steps,
    stepQuantities: stepQuantities,
  );
}

({ExactRatio dry, ExactRatio main, ExactRatio sub}) _batchTotals(
  Iterable<_BatchRow> rows,
) {
  var dry = ExactRatio.zero;
  var main = ExactRatio.zero;
  var sub = ExactRatio.zero;
  for (final row in rows) {
    dry = dry + row.dry;
    main = main + row.main;
    sub = sub + row.sub;
  }
  return (dry: dry, main: main, sub: sub);
}

double _batchPercent(ExactRatio fraction) =>
    (fraction * ExactRatio.hundred).toDouble();

double? _distributionPercent(ExactRatio part, ExactRatio whole) =>
    whole.isZero ? null : _batchPercent(part / whole);

String _formatDistribution(double? percent) =>
    percent == null ? '无定义' : '$percent %';

// ---------------------------------------------------------------------------
// Batch Test Balance v2: dynamic multi-component, 3-state product roles,
// zero-selection full table, per-component grade unit inheritance.
// ---------------------------------------------------------------------------

enum BatchProductRole {
  unmarked('未标记'),
  concentrate('精矿'),
  tailings('尾矿');

  const BatchProductRole(this.label);
  final String label;
}

enum BatchSummaryRowKind {
  product,
  concentrateSubtotal,
  tailingsSubtotal,
  unmarkedSubtotal,
  totalFeed,
}

final class BatchComponentSpec {
  const BatchComponentSpec({
    required this.id,
    required this.name,
    this.isImpurity = false,
  });

  final String id;
  final String name;
  final bool isImpurity;

  String get displayName => name.trim().isEmpty ? '目标组分' : name.trim();

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'isImpurity': isImpurity,
  };

  factory BatchComponentSpec.fromJson(Map<String, Object?> json) =>
      BatchComponentSpec(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        isImpurity: json['isImpurity'] as bool? ?? false,
      );
}

typedef BatchTestProductV2 = ({
  String name,
  BatchProductRole role,
  Measurement mass,
  Map<String, Measurement> grades,
});

final class BatchComponentMetrics {
  const BatchComponentMetrics({
    required this.componentId,
    required this.componentName,
    required this.isImpurity,
    required this.gradeUnit,
    required this.grade,
    required this.containedMass,
    required this.distributionPercent,
    this.enrichmentRatio,
    this.impurityDecreasePercent,
    this.impurityIncreased = false,
  });

  final String componentId;
  final String componentName;
  final bool isImpurity;
  final MiningUnit gradeUnit;
  final double grade;
  final double containedMass;
  final double? distributionPercent;
  final double? enrichmentRatio;
  final double? impurityDecreasePercent;
  final bool impurityIncreased;

  Map<String, Object?> toJson() => {
    'componentId': componentId,
    'componentName': componentName,
    'isImpurity': isImpurity,
    'gradeUnit': gradeUnit.name,
    'grade': grade,
    'containedMass': containedMass,
    'distributionPercent': distributionPercent,
    if (enrichmentRatio != null) 'enrichmentRatio': enrichmentRatio,
    if (impurityDecreasePercent != null)
      'impurityDecreasePercent': impurityDecreasePercent,
    if (impurityIncreased) 'impurityIncreased': true,
  };

  factory BatchComponentMetrics.fromJson(Map<String, Object?> json) =>
      BatchComponentMetrics(
        componentId: json['componentId'] as String,
        componentName: json['componentName'] as String,
        isImpurity: json['isImpurity'] as bool? ?? false,
        gradeUnit: MiningUnit.values.byName(json['gradeUnit'] as String),
        grade: (json['grade'] as num).toDouble(),
        containedMass: (json['containedMass'] as num).toDouble(),
        distributionPercent: (json['distributionPercent'] as num?)?.toDouble(),
        enrichmentRatio: (json['enrichmentRatio'] as num?)?.toDouble(),
        impurityDecreasePercent: (json['impurityDecreasePercent'] as num?)
            ?.toDouble(),
        impurityIncreased: json['impurityIncreased'] as bool? ?? false,
      );
}

final class BatchBalanceRow {
  const BatchBalanceRow({
    required this.kind,
    required this.label,
    this.role,
    this.productIndex,
    this.grossMass,
    required this.dryMass,
    required this.yieldPercent,
    required this.metrics,
  });

  final BatchSummaryRowKind kind;
  final String label;
  final BatchProductRole? role;
  final int? productIndex;
  final double? grossMass;
  final double dryMass;
  final double yieldPercent;
  final Map<String, BatchComponentMetrics> metrics;

  bool get isSummary => kind != BatchSummaryRowKind.product;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'label': label,
    if (role != null) 'role': role!.name,
    if (productIndex != null) 'productIndex': productIndex,
    if (grossMass != null) 'grossMass': grossMass,
    'dryMass': dryMass,
    'yieldPercent': yieldPercent,
    'metrics': {
      for (final entry in metrics.entries) entry.key: entry.value.toJson(),
    },
  };

  factory BatchBalanceRow.fromJson(Map<String, Object?> json) {
    final rawMetrics = json['metrics'] as Map<String, Object?>;
    return BatchBalanceRow(
      kind: BatchSummaryRowKind.values.byName(json['kind'] as String),
      label: json['label'] as String,
      role: json['role'] is String
          ? BatchProductRole.values.byName(json['role'] as String)
          : null,
      productIndex: json['productIndex'] as int?,
      grossMass: (json['grossMass'] as num?)?.toDouble(),
      dryMass: (json['dryMass'] as num).toDouble(),
      yieldPercent: (json['yieldPercent'] as num).toDouble(),
      metrics: Map.unmodifiable({
        for (final entry in rawMetrics.entries)
          entry.key: BatchComponentMetrics.fromJson(
            entry.value! as Map<String, Object?>,
          ),
      }),
    );
  }
}

final class BatchBalanceReport {
  BatchBalanceReport({
    required this.massUnit,
    required this.uniformTare,
    required List<BatchComponentSpec> components,
    required List<BatchBalanceRow> productRows,
    required List<BatchBalanceRow> summaryRows,
    required List<String> notes,
    required this.formulaResult,
  }) : components = List.unmodifiable(components),
       productRows = List.unmodifiable(productRows),
       summaryRows = List.unmodifiable(summaryRows),
       notes = List.unmodifiable(notes);

  final MiningUnit massUnit;
  final double? uniformTare;
  final List<BatchComponentSpec> components;
  final List<BatchBalanceRow> productRows;
  final List<BatchBalanceRow> summaryRows;
  final List<String> notes;
  final FormulaResult formulaResult;

  BatchBalanceRow get totalRow =>
      summaryRows.firstWhere((r) => r.kind == BatchSummaryRowKind.totalFeed);

  BatchBalanceRow? get concentrateRow => summaryRows
      .where((r) => r.kind == BatchSummaryRowKind.concentrateSubtotal)
      .firstOrNull;

  BatchBalanceRow? get tailingsRow => summaryRows
      .where((r) => r.kind == BatchSummaryRowKind.tailingsSubtotal)
      .firstOrNull;

  BatchBalanceRow? get unmarkedSubtotalRow => summaryRows
      .where((r) => r.kind == BatchSummaryRowKind.unmarkedSubtotal)
      .firstOrNull;

  Map<String, Object?> toJson() => {
    'type': 'batch_test_balance_v2',
    'massUnit': massUnit.name,
    if (uniformTare != null) 'uniformTare': uniformTare,
    'components': [for (final comp in components) comp.toJson()],
    'productRows': [for (final row in productRows) row.toJson()],
    'summaryRows': [for (final row in summaryRows) row.toJson()],
    'notes': notes,
  };

  factory BatchBalanceReport.fromJson(
    Map<String, Object?> json, {
    FormulaResult? formulaResult,
  }) {
    final massUnit = MiningUnit.values.byName(json['massUnit'] as String);
    final uniformTare = (json['uniformTare'] as num?)?.toDouble();
    final components = [
      for (final item in json['components'] as List<Object?>)
        BatchComponentSpec.fromJson(item! as Map<String, Object?>),
    ];
    final productRows = [
      for (final item in json['productRows'] as List<Object?>)
        BatchBalanceRow.fromJson(item! as Map<String, Object?>),
    ];
    final summaryRows = [
      for (final item in json['summaryRows'] as List<Object?>)
        BatchBalanceRow.fromJson(item! as Map<String, Object?>),
    ];
    final notes = [
      for (final item in (json['notes'] as List<Object?>?) ?? const [])
        item as String,
    ];
    return BatchBalanceReport(
      massUnit: massUnit,
      uniformTare: uniformTare,
      components: components,
      productRows: productRows,
      summaryRows: summaryRows,
      notes: notes,
      formulaResult:
          formulaResult ??
          FormulaResult(
            formulaId: 'batch_test_balance',
            formulaVersion: '2',
            resultLabel: '合计干重',
            value: Measurement(
              summaryRows
                  .firstWhere((r) => r.kind == BatchSummaryRowKind.totalFeed)
                  .dryMass,
              massUnit,
              basis: dryMassBasis,
            ),
            steps: const [],
          ),
    );
  }
}

typedef _BatchRowV2 = ({
  String name,
  BatchProductRole role,
  int productIndex,
  ExactRatio? gross,
  ExactRatio dry,
  Map<String, ExactRatio> contained,
});

/// Dynamic multi-component, 3-state role batch balance calculator (v2).
///
/// Zero marked products (all [BatchProductRole.unmarked]) is valid and outputs
/// the per-product breakdown plus the reconstructed total feed row.
/// Unmarked subtotal is emitted only when >= 2 unmarked products exist alongside
/// at least one concentrate or tailings product.
BatchBalanceReport calculateBatchTestBalanceV2({
  required List<BatchComponentSpec> components,
  Measurement? uniformTare,
  required List<BatchTestProductV2> products,
}) {
  if (components.isEmpty) {
    throw const FormulaException(FormulaError.invalidBasis, 'components');
  }
  final seenNames = <String>{};
  final normalizedComponents = <BatchComponentSpec>[];
  for (final (index, comp) in components.indexed) {
    final trimmed = comp.name.trim();
    if (components.length >= 2 && trimmed.isEmpty) {
      throw FormulaException(
        FormulaError.invalidBasis,
        'components.$index.name',
      );
    }
    if (trimmed.isNotEmpty) {
      final lower = trimmed.toLowerCase();
      if (!seenNames.add(lower)) {
        throw FormulaException(
          FormulaError.invalidBasis,
          'components.$index.duplicate',
        );
      }
    }
    normalizedComponents.add(
      BatchComponentSpec(
        id: comp.id,
        name: trimmed,
        isImpurity: comp.isImpurity,
      ),
    );
  }
  if (products.isEmpty) {
    throw const FormulaException(FormulaError.emptyProducts, 'products');
  }
  final massUnit = products.first.mass.unit;
  if (massUnit.kind != QuantityKind.mass) {
    throw const UnitException(UnitError.incompatibleUnits);
  }
  final tareAmount = uniformTare == null
      ? null
      : ExactAmount(uniformTare, massUnit);
  final tareRatio = tareAmount == null ? null : ExactRatio.amount(tareAmount);

  // Per-component output grade unit follows the first product's grade unit.
  final gradeUnits = <String, MiningUnit>{};
  for (final comp in normalizedComponents) {
    final firstGrade = products.first.grades[comp.id];
    if (firstGrade == null) {
      throw FormulaException(
        FormulaError.invalidBasis,
        'products.0.grade.${comp.id}',
      );
    }
    if (firstGrade.unit.kind != QuantityKind.massFraction) {
      throw const UnitException(UnitError.incompatibleUnits);
    }
    gradeUnits[comp.id] = firstGrade.unit;
  }

  final rows = <_BatchRowV2>[];
  for (final (index, product) in products.indexed) {
    final mass = ExactAmount(product.mass, massUnit);
    if (tareAmount == null) {
      requireDryMass(product.mass, 'products.$index.mass');
    } else if (tareAmount.compareValues(mass) > 0) {
      throw FormulaException(
        FormulaError.tareExceedsGross,
        'products.$index.mass',
      );
    }
    final grossRatio = tareAmount == null ? null : ExactRatio.amount(mass);
    final dryRatio = ExactRatio.amount(
      tareAmount == null ? mass : mass.minus(tareAmount),
    );
    final contained = <String, ExactRatio>{};
    for (final comp in normalizedComponents) {
      final grade = product.grades[comp.id];
      if (grade == null) {
        throw FormulaException(
          FormulaError.invalidBasis,
          'products.$index.grade.${comp.id}',
        );
      }
      final fraction = ExactAmount(grade, MiningUnit.fraction);
      contained[comp.id] = dryRatio * ExactRatio.amount(fraction);
    }
    rows.add((
      name: product.name.trim().isEmpty
          ? '产品 ${index + 1}'
          : product.name.trim(),
      role: product.role,
      productIndex: index,
      gross: grossRatio,
      dry: dryRatio,
      contained: contained,
    ));
  }

  final totalDry = _sumRatios(rows.map((r) => r.dry));
  if (totalDry.isZero) {
    throw const FormulaException(FormulaError.zeroDenominator, 'products');
  }
  final totalContained = {
    for (final comp in normalizedComponents)
      comp.id: _sumRatios(rows.map((r) => r.contained[comp.id]!)),
  };

  ExactRatio gradeScale(MiningUnit unit) => switch (unit) {
    MiningUnit.percent => ExactRatio.hundred,
    MiningUnit.gradeGramsPerTonne => ExactRatio(
      BigInt.from(1000000),
      BigInt.one,
    ),
    _ => ExactRatio.one,
  };

  final notes = <String>[];
  final stepQuantities = <({double value, String unit})>[];
  final steps = <String>[
    if (tareAmount != null) '各产品毛重统一扣除 ${tareAmount.quantity} 皮重。',
  ];

  BatchBalanceRow buildRow({
    required BatchSummaryRowKind kind,
    required String label,
    BatchProductRole? role,
    int? productIndex,
    ExactRatio? gross,
    required ExactRatio dry,
    required Map<String, ExactRatio> contained,
    required bool isConcentrate,
  }) {
    final yieldPercent = _batchPercent(dry / totalDry);
    final metrics = <String, BatchComponentMetrics>{};
    for (final comp in normalizedComponents) {
      final compUnit = gradeUnits[comp.id]!;
      final scale = gradeScale(compUnit);
      final compMass = contained[comp.id]!;
      final compTotal = totalContained[comp.id]!;
      final fraction = dry.isZero ? ExactRatio.zero : compMass / dry;
      // Product grades are measured inputs, even if gross equals tare.
      // Aggregates alone derive grade from contained mass and dry mass.
      final gradeValue = productIndex == null
          ? (fraction * scale).toDouble()
          : products[productIndex].grades[comp.id]!.inUnit(compUnit).value;
      final distribution = _distributionPercent(compMass, compTotal);
      double? enrichmentRatio;
      double? impurityDecrease;
      var impurityIncreased = false;
      if (isConcentrate) {
        if (dry.isZero) {
          notes.add('精矿合计干重为零，无法计算精矿 ${comp.displayName} 品位与富集指标。');
        } else if (compTotal.isZero) {
          notes.add(
            comp.isImpurity
                ? '全部产品中 ${comp.displayName} 总质量为零，精矿 ${comp.displayName} 回收率与品位降幅无定义。'
                : '全部产品中 ${comp.displayName} 总质量为零，精矿 ${comp.displayName} 回收率与富集比无定义。',
          );
        } else {
          final feedFraction = compTotal / totalDry;
          final enrichment = fraction / feedFraction;
          if (comp.isImpurity && enrichment.compareTo(ExactRatio.one) <= 0) {
            impurityDecrease = _batchPercent(ExactRatio.one - enrichment);
          } else {
            enrichmentRatio = enrichment.toDouble();
            if (comp.isImpurity) {
              impurityIncreased = true;
              notes.add('精矿 ${comp.displayName} 品位高于反算原矿，未发生品位降幅。');
            }
          }
        }
      }
      metrics[comp.id] = BatchComponentMetrics(
        componentId: comp.id,
        componentName: comp.displayName,
        isImpurity: comp.isImpurity,
        gradeUnit: compUnit,
        grade: gradeValue,
        containedMass: compMass.toDouble(),
        distributionPercent: distribution,
        enrichmentRatio: enrichmentRatio,
        impurityDecreasePercent: impurityDecrease,
        impurityIncreased: impurityIncreased,
      );
    }
    return BatchBalanceRow(
      kind: kind,
      label: label,
      role: role,
      productIndex: productIndex,
      grossMass: gross?.toDouble(),
      dryMass: dry.toDouble(),
      yieldPercent: yieldPercent,
      metrics: Map.unmodifiable(metrics),
    );
  }

  final productRows = <BatchBalanceRow>[];
  for (final row in rows) {
    final built = buildRow(
      kind: BatchSummaryRowKind.product,
      label: row.name,
      role: row.role,
      productIndex: row.productIndex,
      gross: row.gross,
      dry: row.dry,
      contained: row.contained,
      isConcentrate: false,
    );
    productRows.add(built);
    final compDetails = [
      for (final comp in normalizedComponents)
        () {
          final m = built.metrics[comp.id]!;
          final unit = m.gradeUnit.symbol;
          return '${comp.displayName} 品位 ${m.grade} $unit，'
              '质量 ${m.containedMass} ${massUnit.symbol}，'
              '分配率 ${_formatDistribution(m.distributionPercent)}';
        }(),
    ].join('，');
    steps.add(
      '${row.name}（${row.role.label}）：净干重 ${built.dryMass} ${massUnit.symbol}，'
      '产率 ${built.yieldPercent} %，$compDetails。',
    );
    stepQuantities.addAll([
      (value: built.dryMass, unit: massUnit.symbol),
      (value: built.yieldPercent, unit: '%'),
      for (final comp in normalizedComponents) ...[
        (
          value: built.metrics[comp.id]!.grade,
          unit: built.metrics[comp.id]!.gradeUnit.symbol,
        ),
        (value: built.metrics[comp.id]!.containedMass, unit: massUnit.symbol),
        if (built.metrics[comp.id]!.distributionPercent case final dist?)
          (value: dist, unit: '%'),
      ],
    ]);
  }

  final concentrateInputs = rows
      .where((r) => r.role == BatchProductRole.concentrate)
      .toList();
  final tailingsInputs = rows
      .where((r) => r.role == BatchProductRole.tailings)
      .toList();
  final unmarkedInputs = rows
      .where((r) => r.role == BatchProductRole.unmarked)
      .toList();
  final hasMarked = concentrateInputs.isNotEmpty || tailingsInputs.isNotEmpty;

  BatchBalanceRow aggregate(
    List<_BatchRowV2> subset,
    BatchSummaryRowKind kind,
    String label, {
    bool isConcentrate = false,
  }) {
    final dry = _sumRatios(subset.map((r) => r.dry));
    final gross = tareRatio == null
        ? null
        : _sumRatios(subset.map((r) => r.gross!));
    if (dry.isZero && kind != BatchSummaryRowKind.concentrateSubtotal) {
      notes.add('$label干重为零，品位按 0 计。');
    }
    return buildRow(
      kind: kind,
      label: label,
      gross: gross,
      dry: dry,
      contained: {
        for (final comp in normalizedComponents)
          comp.id: _sumRatios(subset.map((r) => r.contained[comp.id]!)),
      },
      isConcentrate: isConcentrate,
    );
  }

  final summaryRows = <BatchBalanceRow>[
    if (concentrateInputs.isNotEmpty)
      aggregate(
        concentrateInputs,
        BatchSummaryRowKind.concentrateSubtotal,
        '精矿合计',
        isConcentrate: true,
      ),
    if (tailingsInputs.isNotEmpty)
      aggregate(tailingsInputs, BatchSummaryRowKind.tailingsSubtotal, '尾矿合计'),
    if (hasMarked && unmarkedInputs.length >= 2)
      aggregate(unmarkedInputs, BatchSummaryRowKind.unmarkedSubtotal, '未标记小计'),
    buildRow(
      kind: BatchSummaryRowKind.totalFeed,
      label: '合计（反算原矿）',
      gross: tareRatio == null ? null : _sumRatios(rows.map((r) => r.gross!)),
      dry: totalDry,
      contained: totalContained,
      isConcentrate: false,
    ),
  ];

  final concRow = summaryRows
      .where((r) => r.kind == BatchSummaryRowKind.concentrateSubtotal)
      .firstOrNull;
  final tailRow = summaryRows
      .where((r) => r.kind == BatchSummaryRowKind.tailingsSubtotal)
      .firstOrNull;
  final totalRow = summaryRows.last;
  const totalDryBasis = '全部产品合计干重';
  final values = <String, Measurement>{
    if (concRow != null) ...{
      '合计干重': Measurement(totalRow.dryMass, massUnit, basis: dryMassBasis),
      '精矿干重': Measurement(concRow.dryMass, massUnit, basis: dryMassBasis),
    },
    if (tailRow != null)
      '尾矿干重': Measurement(tailRow.dryMass, massUnit, basis: dryMassBasis),
  };
  final scalars = <String, ({double value, String unit, String basis})>{};

  for (final comp in normalizedComponents) {
    final compUnit = gradeUnits[comp.id]!;
    final totalMetric = totalRow.metrics[comp.id]!;
    values['反算原矿 ${comp.displayName} 品位'] = Measurement(
      totalMetric.grade,
      compUnit,
      basis: totalDryBasis,
    );
    steps.add(
      '反算原矿 ${comp.displayName} 品位 = ${totalMetric.grade} ${compUnit.symbol}。',
    );
    if (concRow != null) {
      final m = concRow.metrics[comp.id]!;
      values['精矿 ${comp.displayName} 品位'] = Measurement(
        m.grade,
        compUnit,
        basis: '精矿干重',
      );
      if (!comp.isImpurity) {
        values['精矿 ${comp.displayName} 质量'] = Measurement(
          m.containedMass,
          massUnit,
          basis: comp.displayName,
        );
        values['全部产品 ${comp.displayName} 总质量'] = Measurement(
          totalMetric.containedMass,
          massUnit,
          basis: comp.displayName,
        );
      }
      if (m.distributionPercent case final rec?) {
        values['精矿 ${comp.displayName} 回收率'] = Measurement(
          rec,
          MiningUnit.percent,
          basis: '全部产品 ${comp.displayName} 总质量',
        );
        steps.add('精矿 ${comp.displayName} 回收率 = $rec %。');
      }
      if (m.impurityDecreasePercent case final dec?) {
        values['${comp.displayName} 品位降幅'] = Measurement(
          dec,
          MiningUnit.percent,
          basis: '相对反算原矿 ${comp.displayName} 品位',
        );
        steps.add('${comp.displayName} 品位降幅 = $dec %。');
      } else if (m.enrichmentRatio case final ratio?) {
        scalars['${comp.displayName} 富集比'] = (
          value: ratio,
          unit: '',
          basis: '精矿品位与反算原矿品位之比',
        );
        steps.add('${comp.displayName} 富集比 = $ratio。');
      }
    }
    if (tailRow != null) {
      final m = tailRow.metrics[comp.id]!;
      values['尾矿 ${comp.displayName} 品位'] = Measurement(
        m.grade,
        compUnit,
        basis: '尾矿干重',
      );
    }
  }

  final hasConc = concRow != null;
  final formulaResult = FormulaResult(
    formulaId: 'batch_test_balance',
    formulaVersion: '2',
    resultLabel: hasConc ? '精矿产率' : '合计干重',
    value: hasConc
        ? Measurement(
            concRow.yieldPercent,
            MiningUnit.percent,
            basis: totalDryBasis,
          )
        : Measurement(totalRow.dryMass, massUnit, basis: dryMassBasis),
    additionalValues: values,
    additionalScalars: scalars,
    notes: notes,
    steps: steps,
    stepQuantities: stepQuantities,
  );

  return BatchBalanceReport(
    massUnit: massUnit,
    uniformTare: tareRatio?.toDouble(),
    components: normalizedComponents,
    productRows: productRows,
    summaryRows: summaryRows,
    notes: notes,
    formulaResult: formulaResult,
  );
}

ExactRatio _sumRatios(Iterable<ExactRatio> values) {
  var total = ExactRatio.zero;
  for (final value in values) {
    total = total + value;
  }
  return total;
}
