import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../application/custom_formula_repository.dart';
import '../application/custom_formula_snapshot.dart';
import '../application/formula_import_plan.dart';
import 'formula_math_canvas.dart';
import 'mining_widgets.dart';

class FormulaImportDialog extends StatefulWidget {
  const FormulaImportDialog({
    super.key,
    required this.fileName,
    required this.formulas,
    required this.library,
    required this.repository,
  });

  final String fileName;
  final List<CustomFormulaSpec> formulas;
  final List<CustomFormulaSpec> library;
  final CustomFormulaRepository repository;

  @override
  State<FormulaImportDialog> createState() => _FormulaImportDialogState();
}

class _FormulaImportDialogState extends State<FormulaImportDialog> {
  late List<CustomFormulaSpec> _library = widget.library;
  late FormulaImportPlanner _planner = _plannerFor(_library);
  late FormulaImportPlan _preview = _planner.plan(
    _choices,
    importedAt: DateTime.now(),
  );
  final _choices = <int, FormulaConflictStrategy>{};
  bool _saving = false;
  String? _message;

  FormulaImportPlanner _plannerFor(List<CustomFormulaSpec> library) =>
      FormulaImportPlanner(incoming: widget.formulas, existing: library);

  void _choose(int index, FormulaConflictStrategy? strategy) {
    if (strategy == null) return;
    setState(() {
      final previousTargets = _preview.entries
          .map((entry) => entry.target?.id)
          .toList();
      _choices[index] = strategy;
      _preview = _planner.plan(_choices, importedAt: DateTime.now());
      // If a previous decision changes the target, return to the safe default.
      for (var next = index + 1; next < _preview.entries.length; next++) {
        final prior = previousTargets[next];
        final target = _preview.entries[next].target?.id;
        if (prior != target && _choices.remove(next) != null) {
          _preview = _planner.plan(_choices, importedAt: DateTime.now());
        }
      }
    });
  }

  bool _unchanged(List<CustomFormulaSpec> newer) {
    if (newer.length != _library.length) return false;
    final prior = {for (final recipe in _library) recipe.id: recipe};
    return newer.every((formula) {
      final saved = prior[formula.id];
      return saved != null &&
          saved.updatedAt == formula.updatedAt &&
          sameCustomFormulaDefinition(saved, formula);
    });
  }

  Future<void> _confirm() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final current = await widget.repository.readAll();
      if (!mounted) return;
      if (!_unchanged(current)) {
        setState(() {
          _library = current;
          _planner = _plannerFor(current);
          _choices.clear();
          _preview = _planner.plan(_choices, importedAt: DateTime.now());
          _message = '本地公式有变化，请复核冲突后重新确认。';
        });
        return;
      }
      final confirmed = _planner.plan(_choices, importedAt: DateTime.now());
      if (confirmed.writes.isNotEmpty) {
        await widget.repository.upsertAll(confirmed.writes);
      }
      if (mounted) Navigator.pop(context, confirmed.report);
    } catch (_) {
      if (mounted) setState(() => _message = '导入失败，未完成入库。请重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (added: added, overwritten: overwritten, skipped: skipped) =
        _preview.report;
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        key: const ValueKey('formula-import-dialog'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 640,
            maxHeight: MediaQuery.sizeOf(context).height * .85,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('预览导入公式', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  widget.fileName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '共 ${widget.formulas.length} 条公式',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _preview.entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _entry(context, index),
                  ),
                ),
                const SizedBox(height: 6),
                if (_message case final message?)
                  Text(
                    message,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                Text(
                  '新增 $added · 覆盖 $overwritten · 跳过 $skipped',
                  style: theme.textTheme.bodySmall,
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 6),
                    FilledButton(
                      key: const ValueKey('formula-import-confirm'),
                      onPressed: _saving ? null : _confirm,
                      child: Text(_saving ? '正在导入…' : '确认导入'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _entry(BuildContext context, int index) {
    final theme = Theme.of(context);
    final entry = _preview.entries[index];
    final formula = entry.incoming;
    return MiningSurface(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(formula.name, style: theme.textTheme.titleMedium),
            if (formula.description.isNotEmpty)
              Text(
                formula.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            if (formula.variables.isNotEmpty)
              Text(
                '变量：${formula.variables.map((v) => [v.label, v.unit].where((p) => p.isNotEmpty).join(' ')).join('、')}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            Text(
              '结果：${formula.resultLabel}${formula.resultUnit.isEmpty ? '' : ' ${formula.resultUnit}'}'
              ' · ${formula.defaultDecimalPlaces} 位小数',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            FormulaMathCanvas(
              root: formula.ast,
              variables: formula.variables,
              resultLabel: formula.resultLabel,
              maxHeight: 132,
            ),
            if (entry.conflict case final conflict?) ...[
              Text(
                '${conflict == FormulaConflictKind.sameId ? '同标识冲突' : '同名冲突'} · ${entry.target!.name}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.tertiary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              DropdownButton<FormulaConflictStrategy>(
                key: ValueKey('formula-import-strategy-$index'),
                isExpanded: true,
                value: entry.strategy,
                onChanged: _saving ? null : (choice) => _choose(index, choice),
                items: const [
                  DropdownMenuItem(
                    value: FormulaConflictStrategy.keepBoth,
                    child: Text('保留两者'),
                  ),
                  DropdownMenuItem(
                    value: FormulaConflictStrategy.overwrite,
                    child: Text('覆盖更新'),
                  ),
                  DropdownMenuItem(
                    value: FormulaConflictStrategy.skip,
                    child: Text('跳过'),
                  ),
                ],
              ),
              if (entry.savedName case final name? when name != formula.name)
                Text(
                  '保存名称：$name',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
