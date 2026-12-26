import 'decimal_parts.dart';

enum QuantityKind {
  mass('质量', '样品或物料的质量，干基与湿基应分别注明。'),
  volume('体积', '物料或溶液占据的体积。'),
  particleSize('粒径', '颗粒尺寸或筛孔尺寸。'),
  massFraction(
    '质量分数',
    '指定组分质量除以约定的总质量。品位、含水率和药剂含量应分别注明分母。品位场景支持 g/t（1% = 10000 g/t）。',
  ),
  density('密度', '物料总质量除以该物料的体积。'),
  massConcentration(
    '质量浓度',
    '指定组分的质量除以混合物或溶液总体积。% (m/V) 表示每 100 mL 最终溶液中所含组分的克数。',
  ),
  dryOreDosage('干矿药剂单耗', '药剂质量除以干矿质量，分母统一按干矿计。');

  const QuantityKind(this.label, this.definition);
  final String label;
  final String definition;
}

enum MiningUnit {
  milligram(QuantityKind.mass, 'mg', -6),
  gram(QuantityKind.mass, 'g', -3),
  kilogram(QuantityKind.mass, 'kg', 0),
  tonne(QuantityKind.mass, 't', 3),
  millilitre(QuantityKind.volume, 'mL', -3),
  litre(QuantityKind.volume, 'L', 0),
  cubicMetre(QuantityKind.volume, 'm³', 3),
  micrometre(QuantityKind.particleSize, 'μm', -3),
  millimetre(QuantityKind.particleSize, 'mm', 0),
  fraction(QuantityKind.massFraction, 'kg/kg', 0),
  percent(QuantityKind.massFraction, '%', -2),
  gradeGramsPerTonne(QuantityKind.massFraction, 'g/t', -6),
  densityKgM3(QuantityKind.density, 'kg/m³', 0),
  densityGcm3(QuantityKind.density, 'g/cm³', 3),
  densityKgL(QuantityKind.density, 'kg/L', 3),
  concentrationMgL(QuantityKind.massConcentration, 'mg/L', -3),
  concentrationGL(QuantityKind.massConcentration, 'g/L', 0),
  concentrationKgM3(QuantityKind.massConcentration, 'kg/m³', 0),
  gramsPerDryTonne(QuantityKind.dryOreDosage, 'g/t', 0),
  milligramsPerDryKg(QuantityKind.dryOreDosage, 'mg/kg', 0),
  kilogramsPerDryTonne(QuantityKind.dryOreDosage, 'kg/t', 3),

  /// Grams of the component in 100 millilitres of final solution.
  percentMassVolume(QuantityKind.massConcentration, '% (m/V)', 1);

  const MiningUnit(this.kind, this.symbol, this.scaleExponent);
  final QuantityKind kind;
  final String symbol;
  final int scaleExponent;
}

enum UnitError {
  invalidNumber,
  negativeValue,
  fractionOutOfRange,
  incompatibleUnits,
  outOfRange,
}

final _nonZeroDigit = RegExp('[1-9]');
final _exponentMarker = RegExp('[eE]');

class UnitException implements Exception {
  const UnitException(this.code);
  final UnitError code;

  @override
  String toString() => 'UnitException(${code.name})';
}

/// Basis identifies the material or denominator and travels with the value.
final class Measurement {
  Measurement(this.value, this.unit, {this.basis = ''}) {
    if (!value.isFinite) throw const UnitException(UnitError.invalidNumber);
    if (value < 0) throw const UnitException(UnitError.negativeValue);
    final maxFraction = switch (unit) {
      MiningUnit.fraction => 1.0,
      MiningUnit.percent => 100.0,
      MiningUnit.gradeGramsPerTonne => 1000000.0,
      _ => double.infinity,
    };
    if (unit.kind == QuantityKind.massFraction && value > maxFraction) {
      throw const UnitException(UnitError.fractionOutOfRange);
    }
  }

  factory Measurement.parse(String raw, MiningUnit unit, {String basis = ''}) {
    final value = double.tryParse(raw.trim());
    if (value == null) throw const UnitException(UnitError.invalidNumber);
    if (value == 0 &&
        _nonZeroDigit.hasMatch(raw.split(_exponentMarker).first)) {
      throw const UnitException(UnitError.outOfRange);
    }
    return Measurement(value, unit, basis: basis);
  }

  final double value;
  final MiningUnit unit;
  final String basis;

  @override
  bool operator ==(Object other) =>
      other is Measurement &&
      value == other.value &&
      unit == other.unit &&
      basis == other.basis;

  @override
  int get hashCode => Object.hash(value == 0 ? 0.0 : value, unit, basis);

  Measurement inUnit(MiningUnit target) {
    if (unit.kind != target.kind) {
      throw const UnitException(UnitError.incompatibleUnits);
    }
    if (unit == target || value == 0) {
      return Measurement(value == 0 ? 0.0 : value, target, basis: basis);
    }
    final (digits, exponent) = decimalParts(value);
    final shiftedExponent =
        exponent + unit.scaleExponent - target.scaleExponent;
    final converted = double.parse('${digits}e$shiftedExponent');
    if (!converted.isFinite || converted == 0) {
      throw const UnitException(UnitError.outOfRange);
    }
    return Measurement(converted, target, basis: basis);
  }
}
