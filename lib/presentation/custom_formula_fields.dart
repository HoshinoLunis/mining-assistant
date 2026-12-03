import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import 'result_format.dart';

const customFormulaUnitsNotice = '自定义数值公式 · 纯数值运算，单位仅作展示提示，不自动换算';

typedef CustomFormulaEvaluation = ({
  CustomFormulaResult? result,
  String? error,
});

CustomFormulaEvaluation calculateCustomFormula(
  CustomFormulaSpec formula,
  Map<String, TextEditingController> controllers,
) {
  final variables = <String, String>{};
  for (final variable in formula.variables) {
    final raw = controllers[variable.varId]?.text ?? '';
    if (raw.trim().isEmpty) continue;
    try {
      validateExpression(NumberLiteralNode(raw));
    } on ExpressionException catch (error) {
      return (result: null, error: '${variable.label}：${error.message}');
    }
    variables[variable.varId] = raw;
  }
  try {
    return (
      result: evaluateCustomFormula(formula, variables: variables),
      error: null,
    );
  } on ExpressionException catch (error) {
    return (
      result: null,
      error: error.code == ExpressionError.unknownVariable
          ? null
          : error.message,
    );
  } on FormatException catch (error) {
    return (result: null, error: error.message);
  }
}

List<String> customFormulaSteps(CustomFormulaResult result, int places) =>
    formatCalculationSteps(
      result.steps,
      places,
      results: [(value: result.value, unit: result.resultUnit)],
      stepQuantities: result.stepQuantities,
    );

class CustomFormulaInput extends StatelessWidget {
  const CustomFormulaInput(
    this.variable,
    this.controller, {
    super.key,
    required this.onChanged,
  });

  final CustomFormulaVariable variable;
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            key: ValueKey('custom-input-${variable.varId}'),
            controller: controller,
            decoration: InputDecoration(labelText: variable.label),
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            onChanged: (_) => onChanged(),
          ),
        ),
        if (variable.unit.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 90),
            child: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(
                variable.unit,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    ),
  );
}
