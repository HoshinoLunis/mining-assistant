import 'exact_amount.dart';
import 'units.dart';

typedef FeedGradeComparison = ({
  double difference,
  double? relativePercent,
  bool exceedsFivePercent,
});

/// Signed difference in the measured grade's unit. A zero reference has no
/// relative error. Compare exact decimal ratios before rounding for display.
FeedGradeComparison compareFeedGrades({
  required Measurement calculated,
  required Measurement measured,
}) {
  if (measured.unit.kind != QuantityKind.massFraction) {
    throw const UnitException(UnitError.incompatibleUnits);
  }
  final reference = ExactRatio.amount(ExactAmount(measured, measured.unit));
  final difference =
      ExactRatio.amount(ExactAmount(calculated, measured.unit)) - reference;
  final percent = reference.isZero
      ? null
      : difference * ExactRatio.hundred / reference;
  final limit = ExactRatio.scalar(5);
  return (
    difference: difference.toDouble(),
    relativePercent: percent?.toDouble(),
    exceedsFivePercent:
        percent != null &&
        (percent.compareTo(limit) > 0 ||
            percent.compareTo(ExactRatio.zero - limit) < 0),
  );
}
