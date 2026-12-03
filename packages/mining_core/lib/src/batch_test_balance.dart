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
