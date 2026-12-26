import 'exact_amount.dart';
import 'formula_result.dart';
import 'units.dart';
import 'validation.dart';

/// Which variable to solve for in the yield-grade-recovery mass-balance identity.
enum YieldGradeRecoveryTarget {
  recovery,
  yieldRate,
  concentrateGrade,
  feedGrade,
}

/// Solves any one variable in recovery = yield * concentrateGrade / feedGrade.
FormulaResult calculateYieldGradeRecovery({
  required YieldGradeRecoveryTarget target,
  Measurement? yieldRate,
  Measurement? feedGrade,
  Measurement? concentrateGrade,
  Measurement? recovery,
}) {
  final (y, a, b, r) = switch (target) {
    YieldGradeRecoveryTarget.recovery => (
      _requireAmount(yieldRate, 'yieldRate'),
      _requireAmount(feedGrade, 'feedGrade'),
      _requireAmount(concentrateGrade, 'concentrateGrade'),
      null,
    ),
    YieldGradeRecoveryTarget.yieldRate => (
      null,
      _requireAmount(feedGrade, 'feedGrade'),
      _requireAmount(concentrateGrade, 'concentrateGrade'),
      _requireAmount(recovery, 'recovery'),
    ),
    YieldGradeRecoveryTarget.concentrateGrade => (
      _requireAmount(yieldRate, 'yieldRate'),
      _requireAmount(feedGrade, 'feedGrade'),
      null,
      _requireAmount(recovery, 'recovery'),
    ),
    YieldGradeRecoveryTarget.feedGrade => (
      _requireAmount(yieldRate, 'yieldRate'),
      null,
      _requireAmount(concentrateGrade, 'concentrateGrade'),
      _requireAmount(recovery, 'recovery'),
    ),
  };

  final label = switch (target) {
    YieldGradeRecoveryTarget.recovery || YieldGradeRecoveryTarget.yieldRate =>
      _matchingLabel(feedGrade!, concentrateGrade!),
    YieldGradeRecoveryTarget.concentrateGrade => optionalComponentLabel(
      feedGrade!,
    ),
    YieldGradeRecoveryTarget.feedGrade => optionalComponentLabel(
      concentrateGrade!,
    ),
  };

  final outputUnit = switch (target) {
    YieldGradeRecoveryTarget.concentrateGrade => feedGrade!.unit,
    YieldGradeRecoveryTarget.feedGrade => concentrateGrade!.unit,
    _ => MiningUnit.percent,
  };

  final ExactRatio solvedY;
  final ExactRatio solvedA;
  final ExactRatio solvedB;
  final ExactRatio solvedR;
  final String overflowParam;

  switch (target) {
    case YieldGradeRecoveryTarget.recovery:
      if (a!.coefficient == BigInt.zero) {
        throw const FormulaException(FormulaError.zeroDenominator, 'feedGrade');
      }
      solvedY = ExactRatio.amount(y!);
      solvedA = ExactRatio.amount(a);
      solvedB = ExactRatio.amount(b!);
      solvedR = (solvedY * solvedB) / solvedA;
      overflowParam = 'concentrateGrade';
      if (solvedR.compareTo(ExactRatio.one) > 0) {
        throw FormulaException(
          FormulaError.componentExceedsFeed,
          overflowParam,
        );
      }
    case YieldGradeRecoveryTarget.yieldRate:
      if (b!.coefficient == BigInt.zero) {
        throw const FormulaException(
          FormulaError.zeroDenominator,
          'concentrateGrade',
        );
      }
      solvedA = ExactRatio.amount(a!);
      solvedB = ExactRatio.amount(b);
      solvedR = ExactRatio.amount(r!);
      solvedY = (solvedR * solvedA) / solvedB;
      overflowParam = 'recovery';
      if (solvedY.compareTo(ExactRatio.one) > 0) {
        throw FormulaException(FormulaError.productExceedsFeed, overflowParam);
      }
    case YieldGradeRecoveryTarget.concentrateGrade:
      if (y!.coefficient == BigInt.zero) {
        throw const FormulaException(FormulaError.zeroDenominator, 'yieldRate');
      }
      solvedY = ExactRatio.amount(y);
      solvedA = ExactRatio.amount(a!);
      solvedR = ExactRatio.amount(r!);
      solvedB = (solvedR * solvedA) / solvedY;
      overflowParam = 'recovery';
      if (solvedB.compareTo(ExactRatio.one) > 0) {
        throw FormulaException(
          FormulaError.componentExceedsSample,
          overflowParam,
        );
      }
    case YieldGradeRecoveryTarget.feedGrade:
      if (r!.coefficient == BigInt.zero) {
        throw const FormulaException(FormulaError.zeroDenominator, 'recovery');
      }
      solvedY = ExactRatio.amount(y!);
      solvedB = ExactRatio.amount(b!);
      solvedR = ExactRatio.amount(r);
      solvedA = (solvedY * solvedB) / solvedR;
      overflowParam = 'yieldRate';
      if (solvedA.compareTo(ExactRatio.one) > 0) {
        throw FormulaException(
          FormulaError.componentExceedsSample,
          overflowParam,
        );
      }
  }

  // Gangue mass in concentrate cannot exceed gangue mass in feed.
  final concentrateGangue = solvedY * (ExactRatio.one - solvedB);
  final feedGangue = ExactRatio.one - solvedA;
  if (concentrateGangue.compareTo(feedGangue) > 0) {
    throw FormulaException(FormulaError.gangueExceedsFeed, overflowParam);
  }

  final enrichmentRatio = solvedA.isZero
      ? null
      : (solvedB / solvedA).toDouble();
  final recoveryBasis = label.isEmpty ? '给矿中目标组分的质量' : '给矿中 $label 的质量';
  final (resultLabel, resultRatio, resultBasis) = switch (target) {
    YieldGradeRecoveryTarget.recovery => ('精矿回收率', solvedR, recoveryBasis),
    YieldGradeRecoveryTarget.yieldRate => ('精矿产率', solvedY, '干给矿质量'),
    YieldGradeRecoveryTarget.concentrateGrade => ('精矿品位', solvedB, label),
    YieldGradeRecoveryTarget.feedGrade => ('给矿品位', solvedA, label),
  };
  final outputScale = switch (outputUnit) {
    MiningUnit.percent => ExactRatio.hundred,
    MiningUnit.gradeGramsPerTonne => ExactRatio(
      BigInt.from(1000000),
      BigInt.one,
    ),
    _ => ExactRatio.one,
  };
  final resultValue = (resultRatio * outputScale).toDouble();
  final equationStep = switch (target) {
    YieldGradeRecoveryTarget.recovery =>
      '精矿回收率 = 精矿产率 × 精矿品位 ÷ 给矿品位 '
          '= ${y!.quantity} × ${b!.quantity} ÷ ${a!.quantity} = $resultValue ${outputUnit.symbol}。',
    YieldGradeRecoveryTarget.yieldRate =>
      '精矿产率 = 精矿回收率 × 给矿品位 ÷ 精矿品位 '
          '= ${r!.quantity} × ${a!.quantity} ÷ ${b!.quantity} = $resultValue ${outputUnit.symbol}。',
    YieldGradeRecoveryTarget.concentrateGrade =>
      '精矿品位 = 精矿回收率 × 给矿品位 ÷ 精矿产率 '
          '= ${r!.quantity} × ${a!.quantity} ÷ ${y!.quantity} = $resultValue ${outputUnit.symbol}。',
    YieldGradeRecoveryTarget.feedGrade =>
      '给矿品位 = 精矿产率 × 精矿品位 ÷ 精矿回收率 '
          '= ${y!.quantity} × ${b!.quantity} ÷ ${r!.quantity} = $resultValue ${outputUnit.symbol}。',
  };
  final introComponent = label.isEmpty ? '品位' : '$label 品位';
  final feedLabel = label.isEmpty ? '给矿品位' : '给矿 $label 品位';
  final concLabel = label.isEmpty ? '精矿品位' : '精矿 $label 品位';
  final zeroFeedNote = label.isEmpty
      ? '给矿品位为零，富集比无定义。'
      : '给矿的 $label 品位为零，富集比无定义。';

  return FormulaResult(
    formulaId: 'yield_grade_recovery',
    formulaVersion: '1',
    resultLabel: resultLabel,
    value: Measurement(resultValue, outputUnit, basis: resultBasis),
    additionalScalars: {
      if (enrichmentRatio != null)
        '富集比': (value: enrichmentRatio, unit: '', basis: '精矿品位与给矿品位之比'),
    },
    notes: [if (enrichmentRatio == null) zeroFeedNote],
    steps: [
      '以同一批次的干基产率、$introComponent和回收率恒等式 ε = γ × β ÷ α 计算。',
      if (y != null) '${y.conversion('精矿产率')}。',
      if (a != null) '${a.conversion(feedLabel)}。',
      if (b != null) '${b.conversion(concLabel)}。',
      if (r != null) '${r.conversion('精矿回收率')}。',
      equationStep,
      if (enrichmentRatio != null) '富集比 = 精矿品位 ÷ 给矿品位 = $enrichmentRatio。',
    ],
  );
}

ExactAmount _requireAmount(Measurement? value, String name) {
  if (value == null) {
    throw ArgumentError.notNull(name);
  }
  return ExactAmount(value, MiningUnit.fraction);
}

String _matchingLabel(Measurement feedGrade, Measurement concentrateGrade) {
  final label = optionalComponentLabel(feedGrade);
  requireMatchingComponentLabel(concentrateGrade, label, 'concentrateGrade');
  return label;
}
