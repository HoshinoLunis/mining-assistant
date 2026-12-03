import 'exact_amount.dart';
import 'formula_result.dart';
import 'units.dart';
import 'validation.dart';

enum RecoveryBasis { operationFeed, originalOre }

/// One dry product and the mass fraction of its target component.
typedef ProductSample = ({Measurement mass, Measurement grade});

/// Returns the mass percentage of the target component in a dry sample.
/// An optional component label is trimmed and preserved in the result basis.
/// The sample must use [dryMassBasis].
FormulaResult calculateGrade({
  required Measurement componentMass,
  required Measurement drySampleMass,
}) {
  final component = ExactAmount(componentMass, MiningUnit.kilogram);
  final sample = ExactAmount(drySampleMass, MiningUnit.kilogram);
  final label = componentMass.basis.trim();
  final componentName = label.isEmpty ? '目标组分质量' : '$label 组分质量';
  final gradeName = label.isEmpty ? '干基品位' : '$label 品位';
  requireDryMass(drySampleMass, 'drySampleMass');
  if (drySampleMass.value == 0) {
    throw const FormulaException(FormulaError.zeroDenominator, 'drySampleMass');
  }
  if (component.compareValues(sample) > 0) {
    throw const FormulaException(
      FormulaError.componentExceedsSample,
      'componentMass',
    );
  }
  final percent = component.dividedBy(sample, decimalShift: 2);
  return FormulaResult(
    formulaId: 'component_grade',
    formulaVersion: '1',
    value: Measurement(percent, MiningUnit.percent, basis: label),
    steps: [
      '以干样质量为分母。'
          '${component.conversion(componentName)}，${sample.conversion('干样质量')}。',
      '$gradeName = (${component.quantity} ÷ ${sample.quantity}) '
          '× 100% = $percent%。',
    ],
  );
}

/// Returns the mass of the target component indicated by [grade].
/// The grade must carry a nonempty component label as its basis.
/// The sample must use [dryMassBasis].
FormulaResult calculateContainedMass({
  required Measurement drySampleMass,
  required Measurement grade,
}) {
  final sample = ExactAmount(drySampleMass, MiningUnit.kilogram);
  final fraction = ExactAmount(grade, MiningUnit.fraction);
  final label = componentLabel(grade, 'grade');
  requireDryMass(drySampleMass, 'drySampleMass');
  final kilograms = sample.scaledByFraction(fraction).toDouble();
  return FormulaResult(
    formulaId: 'contained_component_mass',
    formulaVersion: '1',
    value: Measurement(kilograms, MiningUnit.kilogram, basis: label),
    steps: [
      '$label 品位以干样质量为分母。'
          '${sample.conversion('干样质量')}，${fraction.conversion('$label 品位')}。',
      '$label 组分质量 = ${sample.quantity} × ${fraction.quantity} '
          '= $kilograms kg。',
    ],
  );
}

/// Returns the percentage of the denominator stream's component in one product.
/// Both masses must use [dryMassBasis]. The grades must carry the same
/// nonempty component label as basis after trimming with case preserved.
FormulaResult calculateMetalRecovery({
  required Measurement feedMass,
  required Measurement feedGrade,
  required Measurement productMass,
  required Measurement productGrade,
  RecoveryBasis basis = RecoveryBasis.operationFeed,
}) {
  final feed = ExactAmount(feedMass, MiningUnit.kilogram);
  final feedFraction = ExactAmount(feedGrade, MiningUnit.fraction);
  final product = ExactAmount(productMass, MiningUnit.kilogram);
  final productFraction = ExactAmount(productGrade, MiningUnit.fraction);
  requireDryMass(feedMass, 'feedMass');
  requireDryMass(productMass, 'productMass');
  final label = componentLabel(feedGrade, 'feedGrade');
  requireComponentLabel(productGrade, label, 'productGrade');
  if (feedMass.value == 0) {
    throw const FormulaException(FormulaError.zeroFeed, 'feedMass');
  }
  if (feedGrade.value == 0) {
    throw const FormulaException(FormulaError.zeroDenominator, 'feedGrade');
  }
  if (product.compareValues(feed) > 0) {
    throw const FormulaException(
      FormulaError.productExceedsFeed,
      'productMass',
    );
  }

  final feedComponent = feed.scaledByFraction(feedFraction);
  final productComponent = product.scaledByFraction(productFraction);
  if (productComponent.compareValues(feedComponent) > 0) {
    throw const FormulaException(
      FormulaError.componentExceedsFeed,
      'productGrade',
    );
  }
  final feedGangue = feed.minus(feedComponent);
  final productGangue = product.minus(productComponent);
  if (productGangue.compareValues(feedGangue) > 0) {
    throw const FormulaException(
      FormulaError.gangueExceedsFeed,
      'productGrade',
    );
  }
  final percent = productComponent.dividedBy(feedComponent, decimalShift: 2);
  final (stream, resultLabel) = switch (basis) {
    RecoveryBasis.operationFeed => ('作业给矿', '作业回收率'),
    RecoveryBasis.originalOre => ('原矿', '原矿回收率'),
  };
  final componentBasis = '$stream中 $label 的质量';
  return FormulaResult(
    formulaId: 'metal_recovery',
    formulaVersion: '2',
    value: Measurement(percent, MiningUnit.percent, basis: componentBasis),
    resultLabel: resultLabel,
    steps: [
      '${feed.conversion('$stream 干质量')}，${feedFraction.conversion('$stream $label 品位')}。',
      '${product.conversion('干产品质量')}，${productFraction.conversion('产品 $label 品位')}。',
      '$componentBasis = ${feed.quantity} × ${feedFraction.quantity} '
          '= ${feedComponent.quantity}。',
      '产品中 $label 的质量 = ${product.quantity} × ${productFraction.quantity} '
          '= ${productComponent.quantity}。',
      '产品中其余组分为 ${productGangue.quantity}，$stream中其余组分为 ${feedGangue.quantity}。',
      '以$componentBasis为分母。$label $resultLabel = '
          '(${productComponent.quantity} ÷ ${feedComponent.quantity}) × 100% = $percent%。',
    ],
  );
}

/// Uses the component mass in all supplied dry products as the denominator.
/// [selectedIndices] indexes one or more entries in [products], starting at 0.
FormulaResult calculateProductRecovery({
  required List<ProductSample> products,
  required Set<int> selectedIndices,
}) {
  if (products.isEmpty) {
    throw const FormulaException(FormulaError.emptyProducts, 'products');
  }
  if (selectedIndices.isEmpty ||
      selectedIndices.any((index) => index < 0 || index >= products.length)) {
    throw const FormulaException(
      FormulaError.invalidProductSelection,
      'selectedIndices',
    );
  }
  final totals = _summarizeProducts(products, selectedIndices);
  if (totals.component.coefficient == BigInt.zero) {
    throw const FormulaException(FormulaError.zeroDenominator, 'products');
  }
  final percent = totals.selectedComponent.dividedBy(
    totals.component,
    decimalShift: 2,
  );
  final label = totals.label;
  final selectedRows = [
    for (var index = 0; index < products.length; index++)
      if (selectedIndices.contains(index)) index + 1,
  ];
  return FormulaResult(
    formulaId: 'product_recovery',
    formulaVersion: '1',
    value: Measurement(percent, MiningUnit.percent, basis: '全部产品中 $label 的总质量'),
    resultLabel: '所选产品回收率',
    steps: [
      ...totals.steps,
      '所选产品行号 ${selectedRows.join('、')}，其中 $label 的质量合计 ${totals.selectedComponent.quantity}。',
      '全部产品中 $label 的质量合计 ${totals.component.quantity}。',
      '所选产品回收率 = (${totals.selectedComponent.quantity} ÷ ${totals.component.quantity}) '
          '× 100% = $percent%。',
    ],
    notes: ['用同批次全部最终产品反算，包括尾矿。每股产品只录入一次。'],
  );
}

/// Weighs the combined grade by each product's dry mass.
FormulaResult calculateWeightedGrade({required List<ProductSample> products}) {
  final totals = _summarizeProducts(products);
  if (totals.mass.coefficient == BigInt.zero) {
    throw const FormulaException(FormulaError.zeroDenominator, 'products');
  }
  final percent = totals.component.dividedBy(totals.mass, decimalShift: 2);
  final label = totals.label;
  return FormulaResult(
    formulaId: 'weighted_grade',
    formulaVersion: '1',
    value: Measurement(percent, MiningUnit.percent, basis: label),
    resultLabel: '加权品位',
    additionalValues: {
      '干产品总质量': Measurement(
        totals.mass.toDouble(),
        MiningUnit.kilogram,
        basis: dryMassBasis,
      ),
      '目标组分总质量': Measurement(
        totals.component.toDouble(),
        MiningUnit.kilogram,
        basis: label,
      ),
    },
    steps: [
      ...totals.steps,
      '干产品总质量 ${totals.mass.quantity}，$label 的总质量 ${totals.component.quantity}。',
      '$label 加权品位 = (${totals.component.quantity} ÷ ${totals.mass.quantity}) '
          '× 100% = $percent%。',
    ],
  );
}

/// Calculates concentrate yield and recovery for one concentrate and one tailing.
/// For zero feed grade, the yield remains available when the grades define it.
/// When [feedYieldToOriginal] is supplied, also computes yield relative to raw ore.
FormulaResult calculateThreeGrade({
  required Measurement feedGrade,
  required Measurement concentrateGrade,
  required Measurement tailingsGrade,
  Measurement? feedYieldToOriginal,
}) {
  final feed = ExactAmount(feedGrade, MiningUnit.fraction);
  final concentrate = ExactAmount(concentrateGrade, MiningUnit.fraction);
  final tailings = ExactAmount(tailingsGrade, MiningUnit.fraction);
  final feedYield = feedYieldToOriginal == null
      ? null
      : ExactAmount(feedYieldToOriginal, MiningUnit.fraction);
  final label = componentLabel(feedGrade, 'feedGrade');
  requireComponentLabel(concentrateGrade, label, 'concentrateGrade');
  requireComponentLabel(tailingsGrade, label, 'tailingsGrade');

  final gradeOrder = concentrate.compareValues(tailings);
  if (gradeOrder == 0) {
    throw const FormulaException(
      FormulaError.zeroDenominator,
      'concentrateGrade',
    );
  }
  final (upper, lower) = gradeOrder > 0
      ? (concentrate, tailings)
      : (tailings, concentrate);
  if (feed.compareValues(lower) < 0 || feed.compareValues(upper) > 0) {
    throw const FormulaException(FormulaError.invalidGradeOrder, 'feedGrade');
  }

  final feedTailingsGap = gradeOrder > 0
      ? feed.minus(tailings)
      : tailings.minus(feed);
  final gradeSpan = upper.minus(lower);
  final yieldPercent = feedTailingsGap.dividedBy(gradeSpan, decimalShift: 2);
  final recoveryPercent = feedGrade.value == 0
      ? null
      : feedTailingsGap
            .scaledByFraction(concentrate)
            .dividedBy(gradeSpan.scaledByFraction(feed), decimalShift: 2);
  final enrichmentRatio = feedGrade.value == 0
      ? null
      : concentrate.dividedBy(feed);
  final originalYieldPercent = feedYield == null
      ? null
      : (ExactRatio.amount(feedTailingsGap) /
                ExactRatio.amount(gradeSpan) *
                ExactRatio.amount(feedYield) *
                ExactRatio.hundred)
            .toDouble();
  return FormulaResult(
    formulaId: 'three_grade',
    formulaVersion: feedYield == null ? '1' : '2',
    value: Measurement(yieldPercent, MiningUnit.percent, basis: '干给矿质量'),
    resultLabel: '精矿产率',
    additionalValues: {
      if (recoveryPercent != null)
        '精矿回收率': Measurement(
          recoveryPercent,
          MiningUnit.percent,
          basis: '给矿中 $label 的质量',
        ),
      if (originalYieldPercent != null)
        '精矿对原矿产率': Measurement(
          originalYieldPercent,
          MiningUnit.percent,
          basis: '干原矿质量',
        ),
    },
    additionalScalars: {
      if (enrichmentRatio != null)
        '富集比': (value: enrichmentRatio, unit: '', basis: '精矿品位与给矿品位之比'),
    },
    steps: [
      '以一个精矿和一个尾矿的干基质量平衡为前提。'
          '${feed.conversion('给矿 $label 品位')}，${concentrate.conversion('精矿 $label 品位')}，'
          '${tailings.conversion('尾矿 $label 品位')}'
          '${feedYield == null ? '' : '，${feedYield.conversion('给矿对原矿产率')}'}。',
      '精矿产率 = (给矿品位 − 尾矿品位) ÷ (精矿品位 − 尾矿品位) × 100% '
          '= (${feed.quantity} − ${tailings.quantity}) ÷ (${concentrate.quantity} − ${tailings.quantity}) '
          '× 100% = $yieldPercent %。',
      if (recoveryPercent != null)
        '精矿回收率 = 精矿产率 × 精矿品位 ÷ 给矿品位 '
            '= (${feedTailingsGap.quantity} ÷ ${gradeSpan.quantity}) '
            '× (${concentrate.quantity} ÷ ${feed.quantity}) × 100% = $recoveryPercent %。',
      if (enrichmentRatio != null)
        '富集比 = 精矿品位 ÷ 给矿品位 = ${concentrate.quantity} ÷ ${feed.quantity} = $enrichmentRatio。',
      if (originalYieldPercent != null)
        '精矿对原矿产率 = 精矿产率 × 给矿对原矿产率 = $originalYieldPercent %。',
    ],
    notes: [if (recoveryPercent == null) '给矿的 $label 品位为零，精矿回收率无定义，富集比亦无定义。'],
  );
}

({
  String label,
  ExactAmount mass,
  ExactAmount component,
  ExactAmount selectedComponent,
  List<String> steps,
})
_summarizeProducts(
  List<ProductSample> products, [
  Set<int> selectedIndices = const {},
]) {
  if (products.isEmpty) {
    throw const FormulaException(FormulaError.emptyProducts, 'products');
  }
  final label = componentLabel(products.first.grade, 'products.0.grade');
  final zeroMass = ExactAmount(
    Measurement(0, MiningUnit.kilogram),
    MiningUnit.kilogram,
  );
  var totalMass = zeroMass;
  var totalComponent = zeroMass;
  var selectedComponent = zeroMass;
  final steps = <String>[];
  for (final (index, product) in products.indexed) {
    final parameter = 'products.$index';
    final mass = ExactAmount(product.mass, MiningUnit.kilogram);
    final grade = ExactAmount(product.grade, MiningUnit.fraction);
    requireDryMass(product.mass, '$parameter.mass');
    requireComponentLabel(product.grade, label, '$parameter.grade');
    final component = mass.scaledByFraction(grade);
    totalMass = totalMass.plus(mass);
    totalComponent = totalComponent.plus(component);
    if (selectedIndices.contains(index)) {
      selectedComponent = selectedComponent.plus(component);
    }
    steps.add(
      '产品 ${index + 1}：${mass.conversion('干质量')}，${grade.conversion('$label 品位')}。'
      '$label 的质量 = ${mass.quantity} × ${grade.quantity} = ${component.quantity}。',
    );
  }
  return (
    label: label,
    mass: totalMass,
    component: totalComponent,
    selectedComponent: selectedComponent,
    steps: steps,
  );
}
