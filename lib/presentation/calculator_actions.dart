import 'package:material_ui/material_ui.dart';

import '../application/record_repository.dart';
import 'calculator_catalog.dart';
import 'calculator_form_input.dart';
import 'copy_result_button.dart';

class CalculatorBottomActions extends StatelessWidget {
  const CalculatorBottomActions({
    super.key,
    required this.calculator,
    required this.snapshot,
    required this.places,
    required this.memo,
    required this.saving,
    required this.saved,
    required this.updatingMemo,
    required this.onEditMemo,
    required this.onClearMemo,
    required this.onSave,
    required this.onViewHistory,
  });

  final Calculator? calculator;
  final CalculationSnapshot snapshot;
  final int places;
  final String memo;
  final bool saving;
  final bool saved;
  final bool updatingMemo;
  final VoidCallback onEditMemo;
  final VoidCallback onClearMemo;
  final VoidCallback onSave;
  final VoidCallback? onViewHistory;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final trimmedMemo = memo.trim();
    final memoBusy = saving || updatingMemo;
    final compactStyle = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      minimumSize: const Size(0, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final filledStyle = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      minimumSize: const Size(0, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final memoButton = OutlinedButton.icon(
      key: const ValueKey('save-memo-button'),
      style: compactStyle,
      onPressed: memoBusy ? null : onEditMemo,
      icon: const Icon(Icons.label_outline_rounded, size: 17),
      label: Text(trimmedMemo.isEmpty ? '备注' : '改备注'),
    );
    final copyButton = CopyResultButton(
      snapshot: snapshot,
      calculator: calculator,
      places: places,
      compact: true,
      memoOverride: trimmedMemo,
    );
    final saveButton = FilledButton.icon(
      style: filledStyle,
      onPressed: saving || saved ? null : onSave,
      icon: Icon(
        saved ? Icons.check_rounded : Icons.bookmark_border_rounded,
        size: 18,
      ),
      label: Text(
        saved
            ? '已保存'
            : saving
            ? '保存中…'
            : '保存记录',
      ),
    );
    final historyButton = saved && onViewHistory != null
        ? TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onViewHistory,
            child: const Text(
              '查看历史',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          )
        : null;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;

    return Material(
      color: colors.surfaceContainerLow,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (trimmedMemo.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: colors.tertiaryContainer,
                        borderRadius: BorderRadius.circular(10),
                        clipBehavior: Clip.antiAlias,
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: memoBusy ? null : onEditMemo,
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    10,
                                    6,
                                    4,
                                    6,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.label_outline_rounded,
                                        size: 15,
                                        color: colors.onTertiaryContainer,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          trimmedMemo,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color:
                                                    colors.onTertiaryContainer,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.edit_outlined,
                                        size: 14,
                                        color: colors.onTertiaryContainer,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              key: const ValueKey('clear-memo-button'),
                              tooltip: '清除备注',
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.all(4),
                              constraints: const BoxConstraints(
                                minWidth: 30,
                                minHeight: 30,
                              ),
                              onPressed: memoBusy ? null : onClearMemo,
                              icon: Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: colors.onTertiaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (largeText)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        memoButton,
                        copyButton,
                        saveButton,
                        ?historyButton,
                      ],
                    )
                  else
                    Row(
                      children: [
                        memoButton,
                        const SizedBox(width: 6),
                        copyButton,
                        const SizedBox(width: 6),
                        if (!saved)
                          Expanded(child: saveButton)
                        else ...[
                          saveButton,
                          if (historyButton != null) ...[
                            const SizedBox(width: 4),
                            Flexible(child: historyButton),
                          ],
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showCalculationStepsBottomSheet(
  BuildContext context,
  List<String> steps,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.35,
        maxChildSize: 0.92,
        builder: (context, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '计算推导过程',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('关闭'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final step in steps)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: SelectableText(
                        step,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          height: 1.45,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  },
);

Future<String?> showMemoBottomSheet(
  BuildContext context, {
  required String title,
  String? initialMemo,
  String? subtitle,
}) => showModalBottomSheet<String>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => _MemoBottomSheet(
    title: title,
    initialMemo: initialMemo,
    subtitle: subtitle,
  ),
);

class _MemoBottomSheet extends StatefulWidget {
  const _MemoBottomSheet({
    required this.title,
    this.initialMemo,
    this.subtitle,
  });

  final String title;
  final String? initialMemo;
  final String? subtitle;

  @override
  State<_MemoBottomSheet> createState() => _MemoBottomSheetState();
}

class _MemoBottomSheetState extends State<_MemoBottomSheet> {
  static const _quickTags = ['粗选精矿', '扫选尾矿', '精选', '复核', 'pH 调整'];
  late final _controller = TextEditingController(
    text: widget.initialMemo ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _appendTag(String tag) {
    final current = _controller.text.trim();
    _controller.text = current.isEmpty ? tag : '$current $tag';
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
            if (widget.subtitle case final sub?) ...[
              const SizedBox(height: 2),
              Text(
                sub,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('save-memo'),
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => Navigator.pop(context, _controller.text),
              decoration: calculatorFieldDecoration(
                context,
                '试验备注／标签',
                hint: '例如 Na2SO3 条件(6) pH 6.05（留空清除）',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in _quickTags)
                  ActionChip(
                    label: Text('+ $tag'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _appendTag(tag),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => Navigator.pop(context, _controller.text),
                  child: const Text('保存备注'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
