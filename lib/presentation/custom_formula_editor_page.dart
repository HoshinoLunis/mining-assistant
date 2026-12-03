import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../app/providers.dart';
import '../application/custom_formula_repository.dart';
import 'custom_formula_fields.dart';
import 'formula_editor_state.dart';
import 'formula_export_dialog.dart';
import 'formula_math_canvas.dart';
import 'mining_widgets.dart';
import 'result_format.dart';

class CustomFormulaEditorPage extends ConsumerStatefulWidget {
  const CustomFormulaEditorPage({super.key, this.formula});

  final CustomFormulaSpec? formula;

  @override
  ConsumerState<CustomFormulaEditorPage> createState() =>
      _CustomFormulaEditorPageState();
}

class _CustomFormulaEditorPageState
    extends ConsumerState<CustomFormulaEditorPage> {
  late final _editor = FormulaEditorState(
    root: widget.formula?.ast ?? const PlaceholderNode(),
    variables: widget.formula?.variables ?? const [],
  );
  late final _id = widget.formula?.id ?? newCustomFormulaId();
  late final _name = TextEditingController(text: widget.formula?.name);
  late final _description = TextEditingController(
    text: widget.formula?.description,
  );
  late final _resultName = TextEditingController(
    text: widget.formula?.resultLabel,
  );
  late final _resultUnit = TextEditingController(
    text: widget.formula?.resultUnit,
  );
  late int _places =
      widget.formula?.defaultDecimalPlaces ?? defaultDecimalPlaces;
  bool _metadata = false;
  bool _functions = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final controller in [_name, _description, _resultName, _resultUnit]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _notify(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _change(VoidCallback action, {bool unfocus = true}) {
    if (_saving) return;
    if (unfocus) FocusManager.instance.primaryFocus?.unfocus();
    try {
      setState(action);
    } on ExpressionException catch (error) {
      _notify(error.message);
    } on FormatException catch (error) {
      _notify(error.message);
    }
  }

  CustomFormulaSpec? _validatedFormula() {
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now();
    try {
      final formula = CustomFormulaSpec(
        id: _id,
        name: _name.text.trim(),
        description: _description.text.trim(),
        ast: _editor.buildAst(),
        variables: _editor.variables,
        resultLabel: _resultName.text.trim(),
        resultUnit: _resultUnit.text.trim(),
        defaultDecimalPlaces: _places,
        createdAt: widget.formula?.createdAt ?? now,
        updatedAt: now,
      );
      formula.validate();
      return formula;
    } on FormatException catch (error) {
      if (_name.text.trim().isEmpty || _resultName.text.trim().isEmpty) {
        setState(() => _metadata = true);
      }
      _notify(error.message);
    } on ExpressionException catch (error) {
      _notify(error.message);
    }
    return null;
  }

  Future<void> _save() async {
    final formula = _validatedFormula();
    if (formula == null) return;
    setState(() => _saving = true);
    try {
      final repository = ref.read(customFormulaRepositoryProvider);
      if (widget.formula != null &&
          await repository.readById(formula.id) == null) {
        if (mounted) _notify('原公式已删除，无法更新。');
        return;
      }
      await repository.upsert(formula);
      if (mounted) Navigator.of(context).pop(formula);
    } catch (_) {
      if (mounted) _notify('公式保存失败，请重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _preview() {
    final formula = _validatedFormula();
    if (formula == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _FormulaPreview(formula),
    );
  }

  Future<void> _export() async {
    final formula = _validatedFormula();
    if (formula != null) {
      await exportFormulaFiles(context, ref.read(formulaFileServiceProvider), [
        formula,
      ]);
    }
  }

  String _newVariableId() {
    final ids = _editor.variables.map((v) => v.varId).toSet();
    var index = 1;
    while (ids.contains('v$index')) {
      index++;
    }
    return 'v$index';
  }

  Future<void> _editVariable([CustomFormulaVariable? variable]) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showModalBottomSheet<CustomFormulaVariable>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _VariableSheet(
        id: variable?.varId ?? _newVariableId(),
        initial: variable,
      ),
    );
    if (mounted && result != null) _change(() => _editor.saveVariable(result));
  }

  Future<void> _deleteVariable(CustomFormulaVariable variable) async {
    if (_editor.references(variable.varId)) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('删除变量'),
          content: Text('删除「${variable.label}」后，公式中引用它的位置会变为占位框。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('删除'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    _change(() => _editor.deleteVariable(variable.varId));
  }

  Future<void> _clear() async {
    if (_editor.document.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空算式'),
        content: const Text('清空当前算式后，可用撤销恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) _change(_editor.clear);
  }

  void _press(String label) {
    if (label == '清空') {
      _clear();
      return;
    }
    _change(() {
      switch (label) {
        case '←':
          _editor.move(forward: false);
        case '→':
          _editor.move(forward: true);
        case '⌫':
          _editor.backspace();
        case '+/-':
          _editor.unary(UnaryOp.negate);
        case '%':
          _editor.unary(UnaryOp.percent);
        case '分式':
          _editor.binary(BinaryOp.fraction);
        case '幂':
          _editor.binary(BinaryOp.pow);
        case '√x':
          _editor.function(MathFunction.sqrt);
        case 'ⁿ√x':
          _editor.function(MathFunction.nthRoot);
        case '(...)':
          _editor.group();
        case '函数':
          _functions = !_functions;
        case '+':
          _editor.binary(BinaryOp.add);
        case '−':
          _editor.binary(BinaryOp.sub);
        case '×':
          _editor.binary(BinaryOp.mul);
        case '÷':
          _editor.binary(BinaryOp.div);
        case 'π':
          _editor.insertConstant(MathConstant.pi);
        case 'e':
          _editor.insertConstant(MathConstant.e);
        default:
          final fn = MathFunction.values
              .where((fn) => fn.label == label)
              .firstOrNull;
          if (fn == null) {
            _editor.digit(label);
          } else {
            _editor.function(fn);
          }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.formula == null ? '新建自定义公式' : '编辑自定义公式',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (widget.formula != null ||
              (_name.text.trim().isNotEmpty &&
                  _resultName.text.trim().isNotEmpty))
            IconButton(
              key: const ValueKey('formula-editor-export'),
              tooltip: '导出公式',
              onPressed: _saving ? null : _export,
              icon: const Icon(Icons.ios_share),
            ),
          IconButton(
            key: const ValueKey('formula-editor-undo'),
            tooltip: '撤销',
            onPressed: !_saving && _editor.canUndo
                ? () => _change(_editor.undo)
                : null,
            icon: const Icon(Icons.undo),
          ),
          TextButton(
            key: const ValueKey('formula-editor-preview'),
            onPressed: _saving ? null : _preview,
            child: const Text('试算'),
          ),
          TextButton(
            key: const ValueKey('formula-editor-save'),
            onPressed: _saving ? null : _save,
            child: const Text('保存'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('formula-editor-metadata'),
                  onPressed: () => _change(() => _metadata = !_metadata),
                  icon: Icon(_metadata ? Icons.expand_less : Icons.expand_more),
                  label: Text(
                    _name.text.trim().isEmpty ? '公式信息' : _name.text.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                children: [
                  if (_metadata) _metadataFields(),
                  MiningSurface(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _editor.focusDescription == null
                                      ? '自定义数值公式'
                                      : '自定义数值公式 · ${_editor.focusDescription}',
                                  key: const ValueKey(
                                    'formula-editor-focus-hint',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium,
                                ),
                              ),
                              if (_editor.canUnwrap)
                                TextButton.icon(
                                  key: const ValueKey('formula-key-unwrap'),
                                  onPressed: _saving
                                      ? null
                                      : () => _change(_editor.unwrap),
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(0, 28),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  icon: const Icon(
                                    Icons.layers_clear_outlined,
                                    size: 15,
                                  ),
                                  label: Text(_editor.unwrapLabel!),
                                ),
                              if (_editor.canMoveOut)
                                TextButton.icon(
                                  key: const ValueKey('formula-key-move-out'),
                                  onPressed: _saving
                                      ? null
                                      : () => _change(_editor.moveOut),
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(0, 28),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  icon: const Icon(Icons.north_east, size: 15),
                                  label: const Text('跳出'),
                                ),
                            ],
                          ),
                          if (_editor.document.exceedsEditBudget)
                            const Text('公式超出编辑上限，可先退格或去壳缩短公式，再添加内容。'),
                          FormulaEditCanvas(
                            document: _editor.document,
                            cursor: _editor.cursor,
                            variables: _editor.variables,
                            resultLabel: _resultName.text.trim().isEmpty
                                ? '结果'
                                : _resultName.text.trim(),
                            onCursorChanged: (cursor) =>
                                _change(() => _editor.setCursor(cursor)),
                            maxHeight: 145,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _variableStrip(),
                  if (_functions) _functionPanel(),
                ],
              ),
            ),
            if (!keyboard)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 7),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _keyRow([
                      '分式',
                      '幂',
                      '√x',
                      'ⁿ√x',
                      '(...)',
                      '函数',
                    ], compact: true),
                    _keyRow(['←', '→', '⌫', '清空']),
                    _keyRow(['7', '8', '9', '÷']),
                    _keyRow(['4', '5', '6', '×']),
                    _keyRow(['1', '2', '3', '−']),
                    _keyRow(['+/-', '0', '.', '+']),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _metadataFields() => Column(
    children: [
      _editorField(_name, '公式名称', 'name', onChanged: (_) => setState(() {})),
      _editorField(_description, '说明备注（选填）', 'description'),
      _editorField(
        _resultName,
        '结果名称',
        'result-name',
        onChanged: (_) => setState(() {}),
      ),
      _editorField(_resultUnit, '结果单位（选填）', 'result-unit'),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('默认小数位数'),
        trailing: DropdownButton<int>(
          key: const ValueKey('formula-default-places'),
          value: _places,
          items: [
            for (var n = minDecimalPlaces; n <= maxDecimalPlaces; n++)
              DropdownMenuItem(value: n, child: Text('$n')),
          ],
          onChanged: (n) {
            if (n != null) setState(() => _places = n);
          },
        ),
      ),
    ],
  );

  Widget _variableStrip() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        TextButton.icon(
          key: const ValueKey('formula-add-variable'),
          onPressed: _editor.variables.length < FormulaEditorState.maxVariables
              ? () => _editVariable()
              : null,
          icon: const Icon(Icons.add, size: 17),
          label: const Text('新建变量'),
        ),
        for (final variable in _editor.variables) ...[
          const SizedBox(width: 4),
          ActionChip(
            key: ValueKey('formula-variable-${variable.varId}'),
            label: Text(variable.label),
            onPressed: () =>
                _change(() => _editor.insertVariable(variable.varId)),
          ),
          PopupMenuButton<String>(
            key: ValueKey('formula-variable-menu-${variable.varId}'),
            tooltip: '管理变量 ${variable.label}',
            onSelected: (value) {
              if (value == 'edit') {
                _editVariable(variable);
              } else {
                _deleteVariable(variable);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('编辑变量')),
              PopupMenuItem(value: 'delete', child: Text('删除变量')),
            ],
          ),
        ],
      ],
    ),
  );

  Widget _functionPanel() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _functionGroup('对数／指数', ['ln', 'lg', 'exp']),
      _functionGroup('三角函数默认弧度制，角度请用 rad() 转换', ['sin', 'cos', 'tan', 'rad']),
      _functionGroup('数值与常量', ['abs', 'min', 'max', 'round', 'π', 'e', '%']),
    ],
  );

  Widget _functionGroup(String title, List<String> labels) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelMedium),
        _keyRow(labels, compact: true),
      ],
    ),
  );

  Widget _keyRow(List<String> labels, {bool compact = false}) => Row(
    children: [
      for (final label in labels)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 1),
            child: FilledButton.tonal(
              key: ValueKey('formula-key-$label'),
              onPressed: _saving ? null : () => _press(label),
              style: FilledButton.styleFrom(
                minimumSize: Size(0, compact ? 31 : 38),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            ),
          ),
        ),
    ],
  );
}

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
    final formula = widget.formula;
    final evaluation = calculateCustomFormula(formula, _inputs);
    final result = evaluation.result;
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
        for (final variable in formula.variables)
          CustomFormulaInput(
            variable,
            _inputs[variable.varId]!,
            onChanged: () => setState(() {}),
          ),
        if (result != null) ...[
          Text(
            formatQuantity(
              result.value,
              formula.resultUnit,
              formula.defaultDecimalPlaces,
            ),
            key: const ValueKey('formula-preview-result'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          for (final step in customFormulaSteps(
            result,
            formula.defaultDecimalPlaces,
          ))
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(step)),
        ] else
          Text(evaluation.error ?? '输入变量后实时显示结果。'),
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
