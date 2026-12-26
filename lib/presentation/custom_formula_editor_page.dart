import 'package:flutter/services.dart';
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
  final _canvasFocusNode = FocusNode(debugLabel: 'formula-editor-canvas');
  final _desktopPreviewInputs = <String, TextEditingController>{};
  bool _metadata = false;
  bool _functions = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKeyEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isTextInputFocused()) {
        _canvasFocusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKeyEvent);
    _canvasFocusNode.dispose();
    for (final controller in _desktopPreviewInputs.values) {
      controller.dispose();
    }
    for (final controller in [_name, _description, _resultName, _resultUnit]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncDesktopPreviewInputs() {
    final ids = _editor.variables.map((v) => v.varId).toSet();
    final removed = _desktopPreviewInputs.keys
        .where((id) => !ids.contains(id))
        .toList();
    for (final id in removed) {
      _desktopPreviewInputs.remove(id)?.dispose();
    }
    for (final variable in _editor.variables) {
      _desktopPreviewInputs.putIfAbsent(
        variable.varId,
        () => TextEditingController(text: variable.defaultValue),
      );
    }
  }

  bool _isTextInputFocused() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    return focusContext.widget is EditableText;
  }

  bool _onHardwareKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }
    if (!mounted ||
        _saving ||
        ModalRoute.of(context)?.isCurrent != true ||
        _isTextInputFocused()) {
      return false;
    }

    final hardware = HardwareKeyboard.instance;
    final ctrl = hardware.isControlPressed || hardware.isMetaPressed;
    final shift = hardware.isShiftPressed;
    final key = event.logicalKey;

    if (ctrl) {
      if (key == LogicalKeyboardKey.keyZ) {
        _change(shift ? _editor.redo : _editor.undo, unfocus: false);
        return true;
      }
      if (key == LogicalKeyboardKey.keyY) {
        _change(_editor.redo, unfocus: false);
        return true;
      }
      if (key == LogicalKeyboardKey.keyS) {
        _save();
        return true;
      }
      return false;
    }

    if (key == LogicalKeyboardKey.arrowLeft) {
      _change(() => _editor.move(forward: false), unfocus: false);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _change(() => _editor.move(forward: true), unfocus: false);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _change(() => _editor.moveVertical(up: true), unfocus: false);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _change(() => _editor.moveVertical(up: false), unfocus: false);
      return true;
    }
    if (key == LogicalKeyboardKey.home) {
      _change(() => _editor.moveToBoundary(end: false), unfocus: false);
      return true;
    }
    if (key == LogicalKeyboardKey.end) {
      _change(() => _editor.moveToBoundary(end: true), unfocus: false);
      return true;
    }
    if (key == LogicalKeyboardKey.tab) {
      _change(() => _editor.moveTab(reverse: shift), unfocus: false);
      return true;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _change(_editor.backspace, unfocus: false);
      return true;
    }
    if (key == LogicalKeyboardKey.delete) {
      _change(_editor.deleteForward, unfocus: false);
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      _change(_editor.moveOut, unfocus: false);
      return true;
    }

    final char = event.character;
    if (char != null && char.length == 1) {
      if (_applyFormulaSymbol(char)) return true;
    }

    // Fallback by LogicalKeyboardKey (covers numpad, Windows IME quirks,
    // and synthetic KeyEvents without character payloads).
    if (shift) {
      final shifted = switch (key) {
        LogicalKeyboardKey.equal => '+',
        LogicalKeyboardKey.digit8 => '*',
        LogicalKeyboardKey.digit6 => '^',
        LogicalKeyboardKey.digit5 => '%',
        LogicalKeyboardKey.digit9 => '(',
        LogicalKeyboardKey.digit0 => ')',
        _ => null,
      };
      if (shifted != null) return _applyFormulaSymbol(shifted);
    }
    final mapped = switch (key) {
      LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0 => '0',
      LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => '1',
      LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => '2',
      LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => '3',
      LogicalKeyboardKey.digit4 || LogicalKeyboardKey.numpad4 => '4',
      LogicalKeyboardKey.digit5 || LogicalKeyboardKey.numpad5 => '5',
      LogicalKeyboardKey.digit6 || LogicalKeyboardKey.numpad6 => '6',
      LogicalKeyboardKey.digit7 || LogicalKeyboardKey.numpad7 => '7',
      LogicalKeyboardKey.digit8 || LogicalKeyboardKey.numpad8 => '8',
      LogicalKeyboardKey.digit9 || LogicalKeyboardKey.numpad9 => '9',
      LogicalKeyboardKey.period || LogicalKeyboardKey.numpadDecimal => '.',
      LogicalKeyboardKey.add || LogicalKeyboardKey.numpadAdd => '+',
      LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract => '-',
      LogicalKeyboardKey.asterisk || LogicalKeyboardKey.numpadMultiply => '*',
      LogicalKeyboardKey.slash || LogicalKeyboardKey.numpadDivide => '/',
      LogicalKeyboardKey.caret => '^',
      LogicalKeyboardKey.percent => '%',
      LogicalKeyboardKey.parenthesisLeft => '(',
      LogicalKeyboardKey.parenthesisRight => ')',
      LogicalKeyboardKey.keyP when !shift => 'p',
      LogicalKeyboardKey.keyE when !shift => 'e',
      LogicalKeyboardKey.keyR when !shift => 'r',
      _ => null,
    };
    if (mapped != null) return _applyFormulaSymbol(mapped);
    return false;
  }

  bool _applyFormulaSymbol(String raw) {
    final ch = switch (raw) {
      '。' => '.',
      '（' => '(',
      '）' => ')',
      '＋' => '+',
      '－' || '−' => '-',
      '×' => '*',
      '÷' => '/',
      _ => raw,
    };
    if (RegExp(r'^[0-9.]$').hasMatch(ch)) {
      _change(() => _editor.digit(ch), unfocus: false);
      return true;
    }
    switch (ch) {
      case '+':
        _change(() => _editor.binary(BinaryOp.add), unfocus: false);
        return true;
      case '-':
        _change(() => _editor.binary(BinaryOp.sub), unfocus: false);
        return true;
      case '*':
        _change(() => _editor.binary(BinaryOp.mul), unfocus: false);
        return true;
      case '/':
        _change(() => _editor.binary(BinaryOp.fraction), unfocus: false);
        return true;
      case '^':
        _change(() => _editor.binary(BinaryOp.pow), unfocus: false);
        return true;
      case '%':
        _change(() => _editor.unary(UnaryOp.percent), unfocus: false);
        return true;
      case '(':
        _change(_editor.group, unfocus: false);
        return true;
      case ')':
        if (_editor.canMoveOut) {
          _change(_editor.moveOut, unfocus: false);
          return true;
        }
        return false;
      case 'p':
        _change(() => _editor.insertConstant(MathConstant.pi), unfocus: false);
        return true;
      case 'e':
        _change(() => _editor.insertConstant(MathConstant.e), unfocus: false);
        return true;
      case 'r':
        _change(() => _editor.function(MathFunction.sqrt), unfocus: false);
        return true;
      default:
        return false;
    }
  }

  void _notify(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _change(VoidCallback action, {bool unfocus = true}) {
    if (_saving) return;
    if (unfocus && _isTextInputFocused()) {
      _canvasFocusNode.requestFocus();
    }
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
    final isWide = MediaQuery.sizeOf(context).width >= 840;
    if (isWide) _syncDesktopPreviewInputs();
    return Focus(
      focusNode: _canvasFocusNode,
      autofocus: true,
      child: Scaffold(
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
              tooltip: '撤销 (Ctrl+Z)',
              onPressed: !_saving && _editor.canUndo
                  ? () => _change(_editor.undo)
                  : null,
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              key: const ValueKey('formula-editor-redo'),
              tooltip: '重做 (Ctrl+Y)',
              onPressed: !_saving && _editor.canRedo
                  ? () => _change(_editor.redo)
                  : null,
              icon: const Icon(Icons.redo),
            ),
            if (!isWide)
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
          child: isWide
              ? _buildDesktopBody(context)
              : _buildMobileBody(keyboard),
        ),
      ),
    );
  }

  Widget _buildDesktopBody(BuildContext context) {
    return Column(
      children: [
        _desktopToolbar(),
        const Divider(height: 1),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 3,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const ValueKey('formula-editor-metadata'),
                        onPressed: () => _change(() => _metadata = !_metadata),
                        icon: Icon(
                          _metadata ? Icons.expand_less : Icons.expand_more,
                        ),
                        label: Text(
                          _name.text.trim().isEmpty
                              ? '公式信息'
                              : _name.text.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (_metadata) _metadataFields(),
                    const SizedBox(height: 6),
                    _canvasCard(maxHeight: 260),
                    const SizedBox(height: 6),
                    Text(
                      '快捷键：0–9 输入 · / 分式 · ^ 幂 · ↑↓←→ / Tab 移动 · '
                      'p→π · e→e · r→√ · Ctrl+Z/Y 撤销重做 · Ctrl+S 保存',
                      key: const ValueKey('formula-desktop-shortcut-hint'),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _variableStrip(),
                    if (_functions) _functionPanel(),
                  ],
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                flex: 2,
                child: SingleChildScrollView(
                  key: const ValueKey('formula-desktop-preview-pane'),
                  padding: const EdgeInsets.all(16),
                  child: _buildDesktopPreviewPanel(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _desktopToolbar() {
    final blocks = <String>[
      '分式',
      '幂',
      '√x',
      'ⁿ√x',
      '(...)',
      '+',
      '−',
      '×',
      '÷',
      '%',
      'π',
      'e',
      '函数',
      '清空',
    ];
    return Material(
      key: const ValueKey('formula-desktop-toolbar'),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 6,
            children: [
              for (final label in blocks)
                FilledButton.tonal(
                  key: ValueKey('formula-key-$label'),
                  onPressed: _saving
                      ? null
                      : () {
                          _press(label);
                          _canvasFocusNode.requestFocus();
                        },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(label),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopPreviewPanel() {
    final ast = _editor.tryBuildAst();
    if (ast == null) {
      return const MiningEmptyPanel('补全公式占位框后，在此实时试算。');
    }
    final now = DateTime.now();
    final spec = CustomFormulaSpec(
      id: _id,
      name: _name.text.trim().isEmpty ? '未命名公式' : _name.text.trim(),
      description: _description.text.trim(),
      ast: ast,
      variables: _editor.variables,
      resultLabel: _resultName.text.trim().isEmpty
          ? '结果'
          : _resultName.text.trim(),
      resultUnit: _resultUnit.text.trim(),
      defaultDecimalPlaces: _places,
      createdAt: widget.formula?.createdAt ?? now,
      updatedAt: now,
    );
    return _LiveFormulaPreviewPanel(
      formula: spec,
      inputs: _desktopPreviewInputs,
      onInputChanged: () => setState(() {}),
    );
  }

  Widget _buildMobileBody(bool keyboard) => Column(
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
            _canvasCard(maxHeight: 145),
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
              _keyRow(['分式', '幂', '√x', 'ⁿ√x', '(...)', '函数'], compact: true),
              _keyRow(['←', '→', '⌫', '清空']),
              _keyRow(['7', '8', '9', '÷']),
              _keyRow(['4', '5', '6', '×']),
              _keyRow(['1', '2', '3', '−']),
              _keyRow(['+/-', '0', '.', '+']),
            ],
          ),
        ),
    ],
  );

  Widget _canvasCard({required double maxHeight}) => MiningSurface(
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
                  key: const ValueKey('formula-editor-focus-hint'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
              if (_editor.canUnwrap)
                TextButton.icon(
                  key: const ValueKey('formula-key-unwrap'),
                  onPressed: _saving ? null : () => _change(_editor.unwrap),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.layers_clear_outlined, size: 15),
                  label: Text(_editor.unwrapLabel!),
                ),
              if (_editor.canMoveOut)
                TextButton.icon(
                  key: const ValueKey('formula-key-move-out'),
                  onPressed: _saving ? null : () => _change(_editor.moveOut),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
            onCursorChanged: (cursor) {
              _change(() => _editor.setCursor(cursor));
              _canvasFocusNode.requestFocus();
            },
            maxHeight: maxHeight,
          ),
        ],
      ),
    ),
  );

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
