import 'dart:convert';

import 'package:mining_core/mining_core.dart';

import 'record_repository.dart';

const customFormulaToolPrefix = 'custom_formula:';
const customFormulaKind = 'custom_formula';
const customFormulaResultBasis = '自定义数值公式';

String customFormulaToolId(String id) => '$customFormulaToolPrefix$id';

Map<String, Object?> _freezeDefinition(CustomFormulaSpec formula) => {
  'type': customFormulaKind,
  'customFormulaId': formula.id,
  'name': formula.name,
  'description': formula.description,
  'ast': formula.ast.toJson(),
  'variables': formula.variables.map((variable) => variable.toJson()).toList(),
  'resultLabel': formula.resultLabel,
  'resultUnit': formula.resultUnit,
  'defaultDecimalPlaces': formula.defaultDecimalPlaces,
};

bool sameCustomFormulaDefinition(
  CustomFormulaSpec first,
  CustomFormulaSpec second,
) =>
    identical(first, second) ||
    jsonEncode(_freezeDefinition(first)) ==
        jsonEncode(_freezeDefinition(second));

CalculationSnapshot saveCustomFormulaSnapshot({
  required CustomFormulaSpec formula,
  required Map<String, String> inputs,
  required CustomFormulaResult result,
  required DateTime calculatedAt,
  String? memo,
}) => CalculationSnapshot(
  formulaId: customFormulaToolId(formula.id),
  formulaVersion: '1',
  calculatedAt: calculatedAt,
  inputs: {
    for (final variable in formula.variables)
      variable.varId: (
        raw: inputs[variable.varId] ?? '',
        unit: variable.unit,
        basis: variable.label,
      ),
  },
  results: {
    'value': (
      value: result.value,
      unit: formula.resultUnit,
      basis: customFormulaResultBasis,
    ),
  },
  metadataJson: jsonEncode({
    ..._freezeDefinition(formula),
    'exactDecimal': result.exactDecimal,
  }),
  memo: memo,
);

final class FrozenCustomFormula {
  const FrozenCustomFormula._(this.formula, this.exactDecimal);

  final CustomFormulaSpec formula;
  final String? exactDecimal;

  bool matches(CustomFormulaSpec live) =>
      sameCustomFormulaDefinition(live, formula);
}

final _decoded = Expando<({FrozenCustomFormula? frozen})>();

FrozenCustomFormula? readFrozenCustomFormula(CalculationSnapshot snapshot) {
  if (!snapshot.formulaId.startsWith(customFormulaToolPrefix)) return null;
  return (_decoded[snapshot] ??= (frozen: _decodeFrozen(snapshot))).frozen;
}

FrozenCustomFormula? _decodeFrozen(CalculationSnapshot snapshot) {
  final raw = snapshot.metadataJson;
  if (raw == null || snapshot.formulaVersion != '1') return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded
        case final Map<String, Object?> fields &&
            {
              'type': customFormulaKind,
              'customFormulaId': final String id,
              'exactDecimal': final String? exact,
            }
        when customFormulaToolId(id) == snapshot.formulaId) {
      final time = snapshot.calculatedAt.toIso8601String();
      return FrozenCustomFormula._(
        CustomFormulaSpec.fromJson({
          ...fields,
          'id': id,
          'createdAt': time,
          'updatedAt': time,
        }),
        exact,
      );
    }
  } on FormatException {
    return null;
  } on ExpressionException {
    return null;
  }
  return null;
}
