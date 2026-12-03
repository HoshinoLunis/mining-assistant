import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../app/providers.dart';
import '../application/custom_formula_repository.dart';
import 'mining_widgets.dart';
import 'tool_directory.dart';

enum _FormulaAction { edit, duplicate, delete, export }

class CustomFormulaDirectory extends ConsumerStatefulWidget {
  const CustomFormulaDirectory({
    super.key,
    required this.formulas,
    required this.onOpen,
    required this.onCreate,
    required this.onEdit,
    this.onImport,
    this.onExport,
    this.onExportSelected,
  });

  final AsyncValue<List<CustomFormulaSpec>> formulas;
  final OpenMiningTool onOpen;
  final VoidCallback? onCreate;
  final ValueChanged<CustomFormulaSpec>? onEdit;
  final VoidCallback? onImport;
  final ValueChanged<CustomFormulaSpec>? onExport;
  final ValueChanged<List<CustomFormulaSpec>>? onExportSelected;

  @override
  ConsumerState<CustomFormulaDirectory> createState() =>
      _CustomFormulaDirectoryState();
}

class _CustomFormulaDirectoryState
    extends ConsumerState<CustomFormulaDirectory> {
  final _selection = <String>{};
  bool _managing = false;
  bool _busy = false;

  @override
  void didUpdateWidget(CustomFormulaDirectory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.formulas.value case final formulas?) {
      final ids = formulas.map((formula) => formula.id).toSet();
      _selection.retainAll(ids);
    }
  }

  void _notify(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _copy(CustomFormulaSpec original) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final now = DateTime.now();
      await ref
          .read(customFormulaRepositoryProvider)
          .upsert(
            CustomFormulaSpec(
              id: newCustomFormulaId(),
              name: '${original.name}（副本）',
              description: original.description,
              ast: original.ast,
              variables: original.variables,
              resultLabel: original.resultLabel,
              resultUnit: original.resultUnit,
              defaultDecimalPlaces: original.defaultDecimalPlaces,
              createdAt: now,
              updatedAt: now,
            ),
          );
      if (mounted) _notify('已复制公式');
    } catch (_) {
      if (mounted) _notify('复制公式失败，请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(List<CustomFormulaSpec> formulas) async {
    if (_busy || formulas.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(formulas.length == 1 ? '删除自定义公式' : '批量删除自定义公式'),
        content: Text(
          formulas.length == 1
              ? '删除「${formulas.single.name}」？既有计算历史会继续保留。'
              : '删除选中的 ${formulas.length} 条公式？既有计算历史会继续保留。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const ValueKey('custom-formula-confirm-delete'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _busy) return;
    setState(() => _busy = true);
    try {
      final ids = formulas.map((formula) => formula.id).toList();
      await ref.read(customFormulaRepositoryProvider).deleteByIds(ids);
      if (!mounted) return;
      setState(() {
        _selection.removeAll(ids);
        _managing = false;
      });
      _notify('已删除 ${ids.length} 条公式');
    } catch (_) {
      if (mounted) _notify('删除公式失败，请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final formulas = widget.formulas.value ?? const <CustomFormulaSpec>[];
    final selected = formulas
        .where((formula) => _selection.contains(formula.id))
        .toList();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const MiningHeading('自定义公式', section: true),
            const SizedBox(width: 6),
            Badge(
              key: const ValueKey('custom-formula-count'),
              label: Text('${formulas.length}'),
              backgroundColor: theme.colorScheme.secondaryContainer,
              textColor: theme.colorScheme.onSecondaryContainer,
            ),
            const Spacer(),
            if (widget.onCreate case final create?)
              TextButton.icon(
                key: const ValueKey('create-custom-formula-category'),
                onPressed: _busy ? null : create,
                icon: const Icon(Icons.add, size: 17),
                label: const Text('新建公式'),
              ),
          ],
        ),
        if (widget.onImport case final import?)
          TextButton(
            key: const ValueKey('import-custom-formulas'),
            onPressed: _busy ? null : import,
            child: const Text('导入公式'),
          ),
        if (widget.formulas.hasError && formulas.isEmpty)
          TextButton(
            onPressed: () => ref.invalidate(customFormulasProvider),
            child: const Text('读取自定义公式失败，点击重试'),
          )
        else if (formulas.isEmpty)
          const MiningEmptyPanel('将常用算式保存为公式，之后只需填入变量。')
        else ...[
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                key: const ValueKey('custom-formula-manage'),
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _managing = !_managing;
                        _selection.clear();
                      }),
                child: Text(_managing ? '结束管理' : '多选管理'),
              ),
              if (_managing) ...[
                TextButton(
                  key: const ValueKey('custom-formula-delete-selected'),
                  onPressed: _busy || selected.isEmpty
                      ? null
                      : () => _delete(selected),
                  child: Text('删除所选（${selected.length}）'),
                ),
                if (widget.onExportSelected case final export?)
                  TextButton(
                    onPressed: _busy || selected.isEmpty
                        ? null
                        : () => export(selected),
                    child: const Text('导出所选'),
                  ),
              ],
            ],
          ),
          MiningToolList(
            children: [
              for (final formula in formulas)
                if (_managing)
                  CheckboxListTile(
                    key: ValueKey('custom-formula-select-${formula.id}'),
                    value: _selection.contains(formula.id),
                    title: Text(formula.name),
                    onChanged: _busy
                        ? null
                        : (checked) => setState(() {
                            if (checked == true) {
                              _selection.add(formula.id);
                            } else {
                              _selection.remove(formula.id);
                            }
                          }),
                  )
                else
                  _row(formula),
            ],
          ),
        ],
      ],
    );
  }

  Widget _row(CustomFormulaSpec formula) {
    final tool = MiningTool.custom(formula);
    return MiningToolRow(
      tool,
      section: 'custom',
      description: tool.description,
      onOpenTool: widget.onOpen,
      trailing: PopupMenuButton<_FormulaAction>(
        key: ValueKey('custom-formula-menu-${formula.id}'),
        tooltip: '管理公式 ${formula.name}',
        enabled: !_busy,
        onSelected: (action) {
          switch (action) {
            case _FormulaAction.edit:
              widget.onEdit?.call(formula);
            case _FormulaAction.duplicate:
              _copy(formula);
            case _FormulaAction.delete:
              _delete([formula]);
            case _FormulaAction.export:
              widget.onExport?.call(formula);
          }
        },
        itemBuilder: (_) => [
          if (widget.onEdit != null)
            const PopupMenuItem(value: _FormulaAction.edit, child: Text('编辑')),
          const PopupMenuItem(
            value: _FormulaAction.duplicate,
            child: Text('复制副本'),
          ),
          if (widget.onExport != null)
            const PopupMenuItem(
              value: _FormulaAction.export,
              child: Text('导出公式'),
            ),
          const PopupMenuItem(value: _FormulaAction.delete, child: Text('删除')),
        ],
      ),
    );
  }
}
