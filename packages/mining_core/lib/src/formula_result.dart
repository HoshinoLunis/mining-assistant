import 'units.dart';

enum FormulaError {
  invalidBasis,
  zeroFeed,
  productExceedsFeed,
  zeroDenominator,
  nonPositiveValue,
  solidsExceedSlurry,
  componentExceedsSample,
  componentExceedsFeed,
  emptySieveData,
  duplicateAperture,
  nonMonotonicPassing,
  d80OutOfRange,
  gangueExceedsFeed,
  emptyProducts,
  invalidProductSelection,
  invalidGradeOrder,
  tareExceedsGross,
  unknownSieveMesh,
  fixedSieveAperture,
  solidNotDenserThanLiquid,
  slurryDensityOutOfRange,
  invalidTargetPassing,
  targetPassingOutOfRange,
  belowWaterReference,
}

final class FormulaException implements Exception {
  const FormulaException(this.code, this.parameter);

  final FormulaError code;
  final String parameter;

  @override
  String toString() => 'FormulaException(${code.name}, $parameter)';
}

final class FormulaResult {
  FormulaResult({
    required this.formulaId,
    required this.formulaVersion,
    required this.value,
    required List<String> steps,
    this.resultLabel = 'value',
    Map<String, Measurement> additionalValues = const {},
    Map<String, ({double value, String unit, String basis})> additionalScalars =
        const {},
    List<({double value, String unit})> stepQuantities = const [],
    List<String> notes = const [],
  }) : steps = List.unmodifiable(steps),
       additionalValues = Map.unmodifiable(additionalValues),
       additionalScalars = Map.unmodifiable(additionalScalars),
       stepQuantities = List.unmodifiable(stepQuantities),
       notes = List.unmodifiable(notes);

  final String formulaId;
  final String formulaVersion;
  final Measurement value;
  final List<String> steps;
  final String resultLabel;
  final Map<String, Measurement> additionalValues;
  final Map<String, ({double value, String unit, String basis})>
  additionalScalars;

  /// Intermediate values that appear in [steps] but are not final results.
  ///
  /// Display code may round these quantities without touching raw user input.
  final List<({double value, String unit})> stepQuantities;
  final List<String> notes;
}
