import 'package:mining_core/mining_core.dart';

import '../application/calculator_precision.dart';

export '../application/calculator_precision.dart'
    show defaultDecimalPlaces, maxDecimalPlaces, minDecimalPlaces;

final _fractionalZeros = RegExp(r'(\.\d*?[1-9])0+(?=e|$)|\.0+(?=e|$)');
final _stepClause = RegExp(r'[^，；。]+[，；。]?');

String formatQuantity(double value, String unit, int places) {
  final number = _formatNumber(value, places);
  return unit.isEmpty ? number : '$number $unit';
}

String formatUnitConversionStep(
  String label,
  Measurement original,
  Measurement converted,
  int places,
) {
  final source = _formatNumber(original.value, places);
  final targetUnit = converted.unit.symbol;
  final prefix = '$label单位换算：';
  final shownSource = '$source ${original.unit.symbol}';
  if (source.startsWith('<')) {
    final shownTarget = formatQuantity(converted.value, targetUnit, places);
    return '$prefix原结果 $shownSource，换算后 $shownTarget。';
  }
  final relation = double.tryParse(source) == original.value ? '=' : '≈';
  return formatCalculationStep(
    '$prefix$shownSource $relation ${converted.value} $targetUnit。',
    places,
    results: [(value: converted.value, unit: targetUnit)],
  );
}

String formatCalculationStep(
  String step,
  int places, {
  required Iterable<({double value, String unit})> results,
  Iterable<({double value, String unit})> stepQuantities = const [],
}) => _StepFormatter(
  places,
  results: results,
  stepQuantities: stepQuantities,
).format(step);

List<String> formatCalculationSteps(
  Iterable<String> steps,
  int places, {
  required Iterable<({double value, String unit})> results,
  Iterable<({double value, String unit})> stepQuantities = const [],
}) {
  final formatter = _StepFormatter(
    places,
    results: results,
    stepQuantities: stepQuantities,
  );
  return [for (final step in steps) formatter.format(step)];
}

final class _StepFormatter {
  factory _StepFormatter(
    int places, {
    required Iterable<({double value, String unit})> results,
    required Iterable<({double value, String unit})> stepQuantities,
  }) {
    final stepQuantitySet = stepQuantities.toSet();
    final registered = <(double, String)>{
      for (final result in results) (result.value, result.unit),
      for (final quantity in stepQuantitySet) (quantity.value, quantity.unit),
    };
    if (registered.isEmpty) {
      return _StepFormatter._empty(places);
    }

    final resultUnits =
        registered.map((item) => item.$2).toSet().toList(growable: false)
          ..sort((a, b) => b.length.compareTo(a.length));
    final rightHandQuantity = RegExp(
      '([=≈])( *)'
      r'([+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)'
      '( *)(${resultUnits.map(RegExp.escape).join('|')})(?= *(?:[。；，]|\$))',
    );

    final intermediateUnits =
        stepQuantitySet
            .map((quantity) => quantity.unit)
            .where((unit) => unit.isNotEmpty)
            .toSet()
            .toList(growable: false)
          ..sort((a, b) => b.length.compareTo(a.length));
    final embeddedQuantity = intermediateUnits.isEmpty
        ? null
        : RegExp(
            r'(?<![\d.])'
            r'([+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)'
            '( *)(${intermediateUnits.map(RegExp.escape).join('|')})'
            r'(?![A-Za-z0-9])',
          );

    final dimensionlessRewrites = <({RegExp pattern, String shown})>[];
    final seenLiterals = <String>{};
    for (final quantity in stepQuantitySet) {
      if (quantity.unit.isNotEmpty || !quantity.value.isFinite) continue;
      final literal = quantity.value.toString();
      if (!seenLiterals.add(literal)) continue;
      final shown = _formatNumber(quantity.value, places);
      if (literal == shown) continue;
      dimensionlessRewrites.add((
        pattern: RegExp(r'(?<![\d.])' + RegExp.escape(literal) + r'(?![\d.])'),
        shown: shown,
      ));
    }

    return _StepFormatter._(
      places: places,
      registered: registered,
      stepQuantitySet: stepQuantitySet,
      rightHandQuantity: rightHandQuantity,
      embeddedQuantity: embeddedQuantity,
      dimensionlessRewrites: dimensionlessRewrites,
    );
  }

  const _StepFormatter._empty(this.places)
    : registered = const {},
      stepQuantitySet = const {},
      rightHandQuantity = null,
      embeddedQuantity = null,
      dimensionlessRewrites = const [];

  const _StepFormatter._({
    required this.places,
    required this.registered,
    required this.stepQuantitySet,
    required this.rightHandQuantity,
    required this.embeddedQuantity,
    required this.dimensionlessRewrites,
  });

  final int places;
  final Set<(double, String)> registered;
  final Set<({double value, String unit})> stepQuantitySet;
  final RegExp? rightHandQuantity;
  final RegExp? embeddedQuantity;
  final List<({RegExp pattern, String shown})> dimensionlessRewrites;

  String format(String step) {
    final rightPattern = rightHandQuantity;
    if (rightPattern == null) return step;

    var formatted = step.replaceAllMapped(rightPattern, (match) {
      final value = double.parse(match[3]!);
      final unit = match[5]!;
      if (!registered.contains((value, unit))) return match[0]!;

      final number = _formatNumber(value, places);
      final first = number[0];
      final isBound = first == '<' || first == '>';
      final relation = isBound
          ? first
          : double.tryParse(number) == value
          ? match[1]!
          : '≈';
      return '$relation${match[2]}${isBound ? number.substring(1) : number}'
          '${match[4]}$unit';
    });

    // Intermediate quantities may appear mid-sentence without a leading relation.
    final embeddedPattern = embeddedQuantity;
    if (embeddedPattern != null) {
      // Only rewrite clauses without an equation; the left side of an equation
      // is raw user input and the right side was handled above.
      formatted = formatted.replaceAllMapped(_stepClause, (clauseMatch) {
        final clause = clauseMatch[0]!;
        if (clause.contains('=') || clause.contains('≈')) return clause;
        return clause.replaceAllMapped(embeddedPattern, (match) {
          final value = double.parse(match[1]!);
          final unit = match[3]!;
          if (!stepQuantitySet.contains((value: value, unit: unit))) {
            return match[0]!;
          }
          return '${_formatNumber(value, places)}${match[2]}$unit';
        });
      });
    }

    // Dimensionless intermediate values can appear inside an equation. Match
    // their exact literal so unregistered numbers elsewhere stay untouched.
    for (final rewrite in dimensionlessRewrites) {
      formatted = formatted.replaceAll(rewrite.pattern, rewrite.shown);
    }
    return formatted;
  }
}

String _formatNumber(double value, int places) {
  if (!value.isFinite) return value.toString();
  if (value == 0) return '0';
  places = places.clamp(minDecimalPlaces, maxDecimalPlaces);
  final digits = value.abs() >= 1e21
      ? value.toStringAsExponential(places)
      : value.toStringAsFixed(places);
  final trimmed = digits.replaceFirstMapped(
    _fractionalZeros,
    (match) => match[1] ?? '',
  );
  if (trimmed == '0' || trimmed == '-0') {
    final resolution = places == 0 ? '1' : '0.${'1'.padLeft(places, '0')}';
    return value.isNegative ? '>-$resolution' : '<$resolution';
  }
  return trimmed;
}
