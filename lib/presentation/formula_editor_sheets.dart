part of 'custom_formula_editor_page.dart';

Widget _editorField(
  TextEditingController controller,
  String label,
  String key, {
  ValueChanged<String>? onChanged,
  TextInputType? keyboardType,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: TextField(
    key: ValueKey('formula-field-$key'),
    controller: controller,
    keyboardType: keyboardType,
    onChanged: onChanged,
    decoration: InputDecoration(labelText: label),
  ),
);

class _VariableSheet extends StatefulWidget {
  const _VariableSheet({required this.id, this.initial});

  final String id;
  final CustomFormulaVariable? initial;

  @override
  State<_VariableSheet> createState() => _VariableSheetState();
}

class _VariableSheetState extends State<_VariableSheet> {
  late final _label = TextEditingController(text: widget.initial?.label);
  late final _unit = TextEditingController(text: widget.initial?.unit);
  late final _value = TextEditingController(text: widget.initial?.defaultValue);
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _unit.dispose();
    _value.dispose();
    super.dispose();
  }

  void _submit() {
    final label = _label.text.trim();
    if (label.isEmpty) {
      setState(() => _error = '变量显示名不能为空。');
      return;
    }
    try {
      if (_value.text.trim().isNotEmpty) {
        validateExpression(NumberLiteralNode(_value.text));
      }
      Navigator.pop(
        context,
        CustomFormulaVariable(
          varId: widget.id,
          label: label,
          unit: _unit.text.trim(),
          defaultValue: _value.text,
        ),
      );
    } on ExpressionException catch (error) {
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => _sheet(
    context,
    children: [
      Text(
        widget.initial == null ? '新建变量' : '编辑变量',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 12),
      _editorField(_label, '变量显示名', 'variable-label'),
      _editorField(_unit, '单位提示（选填）', 'variable-unit'),
      _editorField(
        _value,
        '默认值（选填）',
        'variable-default',
        keyboardType: const TextInputType.numberWithOptions(
          signed: true,
          decimal: true,
        ),
      ),
      if (_error case final error?)
        Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      FilledButton(
        key: const ValueKey('formula-variable-save'),
        onPressed: _submit,
        child: const Text('保存变量'),
      ),
    ],
  );
}

class _FormulaPreview extends StatefulWidget {
  const _FormulaPreview(this.formula);

  final CustomFormulaSpec formula;

  @override
  State<_FormulaPreview> createState() => _FormulaPreviewState();
}

class _FormulaPreviewState extends State<_FormulaPreview> {
  late final _inputs = {
    for (final variable in widget.formula.variables)
      variable.varId: TextEditingController(text: variable.defaultValue),
  };

  @override
  void dispose() {
    for (final controller in _inputs.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _sheet(
      context,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '公式试算',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _LiveFormulaPreviewPanel(
          formula: widget.formula,
          inputs: _inputs,
          onInputChanged: () => setState(() {}),
        ),
      ],
    );
  }
}

class _LiveFormulaPreviewPanel extends StatelessWidget {
  const _LiveFormulaPreviewPanel({
    required this.formula,
    required this.inputs,
    required this.onInputChanged,
  });

  final CustomFormulaSpec formula;
  final Map<String, TextEditingController> inputs;
  final VoidCallback onInputChanged;

  @override
  Widget build(BuildContext context) {
    final evaluation = calculateCustomFormula(formula, inputs);
    final result = evaluation.result;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('实时试算', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        for (final variable in formula.variables)
          CustomFormulaInput(
            variable,
            inputs[variable.varId]!,
            onChanged: onInputChanged,
          ),
        if (result != null) ...[
          const SizedBox(height: 6),
          Text(
            formatQuantity(
              result.value,
              formula.resultUnit,
              formula.defaultDecimalPlaces,
            ),
            key: const ValueKey('formula-preview-result'),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          for (final step in customFormulaSteps(
            result,
            formula.defaultDecimalPlaces,
          ))
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(step)),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(evaluation.error ?? '输入变量后实时显示结果。'),
          ),
      ],
    );
  }
}

Widget _sheet(BuildContext context, {required List<Widget> children}) =>
    SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
