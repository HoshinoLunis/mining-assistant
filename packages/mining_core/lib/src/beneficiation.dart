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
/// The grade may carry an optional component label as its basis.
/// The sample must use [dryMassBasis].
FormulaResult calculateContainedMass({
  required Measurement drySampleMass,
  required Measurement grade,
}) {
  final sample = ExactAmount(drySampleMass, MiningUnit.kilogram);
  final fraction = ExactAmount(grade, MiningUnit.fraction);
  final label = optionalComponentLabel(grade);
  final gradeName = label.isEmpty ? '品位' : '$label 品位';
  final componentName = label.isEmpty ? '目标组分质量' : '$label 组分质量';
  requireDryMass(drySampleMass, 'drySampleMass');
  final kilograms = sample.scaledByFraction(fraction).toDouble();
  return FormulaResult(
    formulaId: 'contained_component_mass',
    formulaVersion: '1',
    value: Measurement(kilograms, MiningUnit.kilogram, basis: label),
    steps: [
      '$gradeName以干样质量为分母。'
          '${sample.conversion('干样质量')}，${fraction.conversion(gradeName)}。',
      '$componentName = ${sample.quantity} × ${fraction.quantity} '
          '= $kilograms kg。',
    ],
  );
}

/// Returns the percentage of the denominator stream's component in one product.
/// Both masses must use [dryMassBasis]. The grades must carry the same
/// optional component label as basis after trimming with case preserved.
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
  final label = optionalComponentLabel(feedGrade);
  requireMatchingComponentLabel(productGrade, label, 'productGrade');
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
  final targetName = label.isEmpty ? '目标组分' : label;
  final componentBasis = label.isEmpty
      ? '$stream中目标组分的质量'
      : '$stream中 $label 的质量';
  final feedGradeName = label.isEmpty ? '$stream品位' : '$stream $label 品位';
  final productGradeName = label.isEmpty ? '产品品位' : '产品 $label 品位';
  final recoveryTitle = label.isEmpty ? resultLabel : '$label $resultLabel';
  return FormulaResult(
    formulaId: 'metal_recovery',
    formulaVersion: '2',
    value: Measurement(percent, MiningUnit.percent, basis: componentBasis),
    resultLabel: resultLabel,
    steps: [
      '${feed.conversion('$stream 干质量')}，${feedFraction.conversion(feedGradeName)}。',
      '${product.conversion('干产品质量')}，${productFraction.conversion(productGradeName)}。',
      '$componentBasis = ${feed.quantity} × ${feedFraction.quantity} '
          '= ${feedComponent.quantity}。',
      '产品中 $targetName 的质量 = ${product.quantity} × ${productFraction.quantity} '
          '= ${productComponent.quantity}。',
      '产品中其余组分为 ${productGangue.quantity}，$stream中其余组分为 ${feedGangue.quantity}。',
      '以$componentBasis为分母。$recoveryTitle = '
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
  final componentBasis = label.isEmpty ? '全部产品中目标组分的总质量' : '全部产品中 $label 的总质量';
  final selectedText = label.isEmpty ? '目标组分' : ' $label ';
  final selectedRows = [
    for (var index = 0; index < products.length; index++)
      if (selectedIndices.contains(index)) index + 1,
  ];
  return FormulaResult(
    formulaId: 'product_recovery',
    formulaVersion: '1',
    value: Measurement(percent, MiningUnit.percent, basis: componentBasis),
    resultLabel: '所选产品回收率',
    steps: [
      ...totals.steps,
      '所选产品行号 ${selectedRows.join('、')}，其中$selectedText的质量合计 ${totals.selectedComponent.quantity}。',
      '$componentBasis合计 ${totals.component.quantity}。',
      '所选产品回收率 = (${totals.selectedComponent.quantity} ÷ ${totals.component.quantity}) '
          '× 100% = $percent%。',
    ],
    notes: ['用同批次全部最终产品反算，包括尾矿。每股产品只录入一次。'],
  );
}

/// Weighs the combined grade by each product's dry mass.
/// Output grade unit follows the first product's grade unit.
FormulaResult calculateWeightedGrade({required List<ProductSample> products}) {
  final totals = _summarizeProducts(products);
  if (totals.mass.coefficient == BigInt.zero) {
    throw const FormulaException(FormulaError.zeroDenominator, 'products');
  }
  final outputUnit = products.first.grade.unit;
  final gradeValue = totals.component.dividedBy(
    totals.mass,
    decimalShift: -outputUnit.scaleExponent,
  );
  final label = totals.label;
  final gradeName = label.isEmpty ? '加权品位' : '$label 加权品位';
  final componentPhrase = label.isEmpty ? '目标组分总质量' : '$label 的总质量';
  final scaleText = switch (outputUnit) {
    MiningUnit.percent => ' × 100%',
    MiningUnit.gradeGramsPerTonne => ' × 10⁶ g/t',
    _ => '',
  };
  return FormulaResult(
    formulaId: 'weighted_grade',
    formulaVersion: '1',
    value: Measurement(gradeValue, outputUnit, basis: label),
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
      '干产品总质量 ${totals.mass.quantity}，$componentPhrase ${totals.component.quantity}。',
      '$gradeName = (${totals.component.quantity} ÷ ${totals.mass.quantity})$scaleText '
          '= $gradeValue ${outputUnit.symbol}。',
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
  final label = optionalComponentLabel(feedGrade);
  requireMatchingComponentLabel(concentrateGrade, label, 'concentrateGrade');
  requireMatchingComponentLabel(tailingsGrade, label, 'tailingsGrade');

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
  final feedLabel = label.isEmpty ? '给矿品位' : '给矿 $label 品位';
  final concLabel = label.isEmpty ? '精矿品位' : '精矿 $label 品位';
  final tailLabel = label.isEmpty ? '尾矿品位' : '尾矿 $label 品位';
  final recoveryBasis = label.isEmpty ? '给矿中目标组分的质量' : '给矿中 $label 的质量';
  final zeroFeedNote = label.isEmpty
      ? '给矿品位为零，精矿回收率无定义，富集比亦无定义。'
      : '给矿的 $label 品位为零，精矿回收率无定义，富集比亦无定义。';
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
          basis: recoveryBasis,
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
          '${feed.conversion(feedLabel)}，${concentrate.conversion(concLabel)}，'
          '${tailings.conversion(tailLabel)}'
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
    notes: [if (recoveryPercent == null) zeroFeedNote],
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
  final label = optionalComponentLabel(products.first.grade);
  final gradeName = label.isEmpty ? '品位' : '$label 品位';
  final componentName = label.isEmpty ? '目标组分的质量' : '$label 的质量';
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
    requireMatchingComponentLabel(product.grade, label, '$parameter.grade');
    final component = mass.scaledByFraction(grade);
    totalMass = totalMass.plus(mass);
    totalComponent = totalComponent.plus(component);
    if (selectedIndices.contains(index)) {
      selectedComponent = selectedComponent.plus(component);
    }
    steps.add(
      '产品 ${index + 1}：${mass.conversion('干质量')}，${grade.conversion(gradeName)}。'
      '$componentName = ${mass.quantity} × ${grade.quantity} = ${component.quantity}。',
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
