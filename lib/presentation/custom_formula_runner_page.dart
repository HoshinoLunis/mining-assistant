import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../app/providers.dart';
import '../application/custom_formula_snapshot.dart';
import '../application/record_repository.dart';
import 'calculator_actions.dart'
    show
        CalculatorBottomActions,
        showCalculationStepsBottomSheet,
        showMemoBottomSheet;
import 'custom_formula_editor_page.dart';
import 'custom_formula_fields.dart';
import 'formula_math_canvas.dart';
import 'mining_widgets.dart';
import 'result_format.dart';
import 'tool_favorite_button.dart';

class CustomFormulaRunnerPage extends ConsumerStatefulWidget {
  const CustomFormulaRunnerPage(
    this.formula, {
    super.key,
    this.initialSnapshot,
    this.isTabRoot = false,
    this.onOpenGeneralCalculator,
    this.onViewHistory,
  });

  final CustomFormulaSpec formula;
  final CalculationSnapshot? initialSnapshot;
  final bool isTabRoot;
  final VoidCallback? onOpenGeneralCalculator;
  final VoidCallback? onViewHistory;

  @override
  ConsumerState<CustomFormulaRunnerPage> createState() =>
      _CustomFormulaRunnerPageState();
}

class _CustomFormulaRunnerPageState
    extends ConsumerState<CustomFormulaRunnerPage> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _inputs = <String, TextEditingController>{};
  final _retiredInputs = <TextEditingController>[];
  late CustomFormulaSpec _formula;
  late CustomFormulaEvaluation _evaluation;
  late String _memo;
  int? _savedRecordId;
  bool _saving = false;
  bool _updatingMemo = false;
  int _revision = 0;

  String get _toolId => customFormulaToolId(_formula.id);
  bool get _frozen => widget.initialSnapshot != null;

  @override
  void initState() {
    super.initState();
    _formula = widget.formula;
    final snapshot = widget.initialSnapshot;
    _memo = snapshot?.memo ?? '';
    for (final variable in _formula.variables) {
      _inputs[variable.varId] = TextEditingController(
        text: snapshot?.inputs[variable.varId]?.raw ?? variable.defaultValue,
      );
    }
    _evaluation = calculateCustomFormula(_formula, _inputs);
  }

  @override
  void dispose() {
    for (final input in [..._inputs.values, ..._retiredInputs]) {
      input.dispose();
    }
    super.dispose();
  }

  void _notify(String message) => _messenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _recalculate() {
    _revision++;
    _savedRecordId = null;
    _evaluation = calculateCustomFormula(_formula, _inputs);
  }

  void _adopt(CustomFormulaSpec formula) {
    if (_frozen || sameCustomFormulaDefinition(formula, _formula)) return;
    final active = formula.variables.map((variable) => variable.varId).toSet();
    final removed = _inputs.keys.where((id) => !active.contains(id)).toList();
    for (final key in removed) {
      _retiredInputs.add(_inputs.remove(key)!);
    }
    for (final variable in formula.variables) {
      _inputs.putIfAbsent(
        variable.varId,
        () => TextEditingController(text: variable.defaultValue),
      );
    }
    setState(() {
      _formula = formula;
      _recalculate();
    });
    if (removed.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (final input in _retiredInputs) {
          input.dispose();
        }
        _retiredInputs.clear();
      });
    }
  }

  Future<void> _edit(CustomFormulaSpec target) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final edited = await Navigator.of(context, rootNavigator: true)
        .push<CustomFormulaSpec>(
          MaterialPageRoute(
            builder: (_) => CustomFormulaEditorPage(formula: target),
          ),
        );
    if (mounted && edited != null) _adopt(edited);
  }

  CalculationSnapshot _snapshot(CustomFormulaResult result) =>
      saveCustomFormulaSnapshot(
        formula: _formula,
        inputs: {
          for (final entry in _inputs.entries) entry.key: entry.value.text,
        },
        result: result,
        calculatedAt: DateTime.now(),
        memo: _memo,
      );

  Future<void> _save(CustomFormulaResult result) async {
    if (_saving || _savedRecordId != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final snapshot = _snapshot(result);
    final revision = _revision;
    setState(() => _saving = true);
    try {
      final id = await ref.read(recordRepositoryProvider).append(snapshot);
      if (!mounted) return;
      if (_revision == revision) setState(() => _savedRecordId = id);
      _notify('已保存到试验历史');
    } catch (_) {
      if (mounted) _notify('保存失败，请重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editMemo() async {
    if (_saving || _updatingMemo) return;
    final revision = _revision;
    final updated = await showMemoBottomSheet(
      context,
      title: _memo.isEmpty ? '添加试验备注' : '编辑试验备注',
      initialMemo: _memo,
      subtitle: _formula.name,
    );
    if (mounted && updated != null && revision == _revision) {
      await _updateMemo(updated.trim());
    }
  }

  Future<void> _updateMemo(String memo) async {
    if (_saving || _updatingMemo || _memo == memo) return;
    final id = _savedRecordId;
    if (id == null) {
      setState(() => _memo = memo);
      return;
    }
    setState(() => _updatingMemo = true);
    try {
      await ref.read(recordRepositoryProvider).updateMemo(id, memo);
      if (!mounted || _savedRecordId != id) return;
      setState(() => _memo = memo);
      _notify(memo.isEmpty ? '已清除保存记录备注' : '已更新保存记录备注');
    } catch (_) {
      if (mounted) _notify('备注更新失败，请重试。');
    } finally {
      if (mounted) setState(() => _updatingMemo = false);
    }
  }

  Future<void> _setPrecision(int places) async {
    try {
      await ref
          .read(calculatorPrecisionStoreProvider)
          .setDecimalPlaces(_toolId, places);
    } catch (_) {
      if (mounted) _notify('显示精度保存失败，请重试。');
    }
  }

  CustomFormulaSpec? _live(List<CustomFormulaSpec>? formulas) =>
      formulas?.where((formula) => formula.id == _formula.id).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final liveFormulas = ref.watch(customFormulasProvider);
    ref.listen(customFormulasProvider, (_, next) {
      if (_live(next.value) case final formula?) _adopt(formula);
    });
    final live = _live(liveFormulas.value);
    final exists = live != null || (!_frozen && liveFormulas.value == null);
    final places =
        ref.watch(storedCalculatorDecimalPlacesProvider(_toolId)) ??
        _formula.defaultDecimalPlaces;
    final theme = Theme.of(context);
    final result = _evaluation.result;
    final page = ScaffoldMessenger(
      key: _messenger,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !widget.isTabRoot,
          title: Text(
            _formula.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(height: 1.2),
          ),
          actions: [
            if (widget.onOpenGeneralCalculator case final open?)
              SwitchGeneralCalculatorButton(onPressed: open),
            if (exists) ...[
              IconButton(
                key: const ValueKey('custom-formula-edit'),
                tooltip: '编辑公式',
                onPressed: _saving || _updatingMemo
                    ? null
                    : () => _edit(live ?? _formula),
                icon: const Icon(Icons.edit_outlined),
              ),
              ToolFavoriteButton(identifier: _toolId, title: _formula.name),
            ],
            if (widget.isTabRoot) const ThemeModeToggleButton(),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: MediaQuery.sizeOf(context).width >= 840
              ? _buildDesktopBody(context, result, places, exists, theme)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Builder(
                      builder: (context) => _resultCard(
                        context,
                        result,
                        places,
                        compact: KeyboardVisibilityScope.isOpenOf(context),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                        children: [
                          Text(
                            customFormulaUnitsNotice,
                            style: theme.textTheme.labelMedium,
                          ),
                          if (_frozen || !exists) ...[
                            const SizedBox(height: 4),
                            Text(
                              '当前使用冻结公式',
                              style: theme.textTheme.labelMedium,
                            ),
                          ],
                          const SizedBox(height: 8),
                          MiningSurface(
                            child: FormulaMathCanvas(
                              root: _formula.ast,
                              variables: _formula.variables,
                              resultLabel: _formula.resultLabel,
                            ),
                          ),
                          if (_formula.description.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                _formula.description,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          const SizedBox(height: 14),
                          for (final variable in _formula.variables)
                            CustomFormulaInput(
                              variable,
                              _inputs[variable.varId]!,
                              key: ValueKey(variable.varId),
                              onChanged: () => setState(_recalculate),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        bottomNavigationBar: result == null
            ? null
            : CalculatorBottomActions(
                calculator: null,
                snapshot: _snapshot(result),
                places: places,
                memo: _memo,
                saving: _saving,
                saved: _savedRecordId != null,
                updatingMemo: _updatingMemo,
                onEditMemo: _editMemo,
                onClearMemo: () => _updateMemo(''),
                onSave: () => _save(result),
                onViewHistory: widget.onViewHistory,
              ),
      ),
    );
    return KeyboardVisibilityScope.hasScope(context)
        ? page
        : KeyboardVisibilityScope(child: page);
  }

  Widget _buildDesktopBody(
    BuildContext context,
    CustomFormulaResult? result,
    int places,
    bool exists,
    ThemeData theme,
  ) {
    final colors = theme.colorScheme;
    final steps = result == null
        ? const <String>[]
        : customFormulaSteps(result, places);
    return Row(
      key: const ValueKey('custom-formula-desktop-split'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Text(
                customFormulaUnitsNotice,
                style: theme.textTheme.labelMedium,
              ),
              if (_frozen || !exists) ...[
                const SizedBox(height: 4),
                Text('当前使用冻结公式', style: theme.textTheme.labelMedium),
              ],
              if (_formula.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _formula.description,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: 14),
              for (final variable in _formula.variables)
                CustomFormulaInput(
                  variable,
                  _inputs[variable.varId]!,
                  key: ValueKey(variable.varId),
                  onChanged: () => setState(_recalculate),
                ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 5,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              _resultCard(
                context,
                result,
                places,
                compact: false,
                showStepsButton: false,
              ),
              const SizedBox(height: 12),
              MiningSurface(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: FormulaMathCanvas(
                    root: _formula.ast,
                    variables: _formula.variables,
                    resultLabel: _formula.resultLabel,
                  ),
                ),
              ),
              if (steps.isNotEmpty) ...[
                const SizedBox(height: 12),
                MiningSurface(
                  color: colors.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '实时计算推导',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final (index, step) in steps.indexed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Material(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                child: SelectableText(
                                  '${index + 1}. $step',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _resultCard(
    BuildContext context,
    CustomFormulaResult? result,
    int places, {
    required bool compact,
    bool showStepsButton = true,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final error = _evaluation.error;
    final value = result == null
        ? error ?? '输入变量后实时显示计算结果'
        : formatQuantity(result.value, _formula.resultUnit, places);
    final onSteps = result == null
        ? null
        : () {
            FocusManager.instance.primaryFocus?.unfocus();
            showCalculationStepsBottomSheet(
              context,
              customFormulaSteps(result, places),
            );
          };
    final precision = PopupMenuButton<int>(
      key: const ValueKey('custom-formula-precision'),
      tooltip: '显示小数位数',
      initialValue: places,
      onSelected: _setPrecision,
      itemBuilder: (_) => [
        for (var n = minDecimalPlaces; n <= maxDecimalPlaces; n++)
          CheckedPopupMenuItem(
            value: n,
            checked: n == places,
            child: Text('$n 位小数'),
          ),
      ],
      icon: const Icon(Icons.tune, size: 20),
    );
    final valueText = Text(
      value,
      key: const ValueKey('custom-formula-result'),
      maxLines: compact ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style:
          (compact ? theme.textTheme.titleSmall : theme.textTheme.headlineSmall)
              ?.copyWith(
                color: error == null ? colors.onSurface : colors.error,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: MiningSurface(
        color: colors.surfaceContainerLow,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 10,
            vertical: compact ? 0 : 6,
          ),
          child: Row(
            key: compact ? const ValueKey('dock-compact-bar') : null,
            children: [
              Expanded(
                child: compact
                    ? valueText
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _formula.resultLabel,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          valueText,
                        ],
                      ),
              ),
              if (showStepsButton)
                IconButton(
                  key: const ValueKey('show-steps-sheet'),
                  tooltip: '计算推导过程',
                  onPressed: onSteps,
                  icon: const Icon(Icons.receipt_long_outlined, size: 20),
                ),
              precision,
            ],
          ),
        ),
      ),
    );
  }
}
