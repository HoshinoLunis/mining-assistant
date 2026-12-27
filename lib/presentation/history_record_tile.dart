part of 'history_page.dart';

class _HistoryRecordTile extends ConsumerWidget {
  const _HistoryRecordTile({
    super.key,
    required this.record,
    required this.onReuse,
    this.selectable = false,
    this.selected = false,
    this.highlighted = false,
    this.onOpenDetail,
    this.onToggleSelect,
  });

  final SavedCalculation record;
  final OpenSavedCalculation onReuse;
  final bool selectable;
  final bool selected;
  final bool highlighted;
  final VoidCallback? onOpenDetail;
  final VoidCallback? onToggleSelect;

  Future<void> _editMemo(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final updated = await showMemoBottomSheet(
      context,
      title: record.snapshot.memo == null ? '添加试验备注' : '编辑试验备注',
      initialMemo: record.snapshot.memo,
      subtitle: _recordToolTitle(record.snapshot),
    );
    if (!context.mounted || updated == null) return;
    try {
      await ref.read(recordRepositoryProvider).updateMemo(record.id, updated);
    } catch (_) {
      if (messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('备注保存失败，请重试。')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final snapshot = record.snapshot;
    final calculator = calculatorForId(snapshot.formulaId);
    final places = _historyPlaces(ref, snapshot);
    final custom = readFrozenCustomFormula(snapshot)?.formula;
    final summary = switch (custom) {
      final formula? => [
        for (final variable in formula.variables)
          if (snapshot.inputs[variable.varId]?.raw case final raw?
              when raw.trim().isNotEmpty)
            '${variable.label} = ${_displayInputNumber(raw)}${_recordUnitSuffix(variable.unit)}',
      ].take(3).join(' · '),
      null when snapshot.formulaId == generalCalculatorId =>
        snapshot.inputs['expression']?.raw ?? '',
      null =>
        snapshot.inputs.values
            .where(
              (input) => input.raw.trim().isNotEmpty && input.unit.isNotEmpty,
            )
            .take(2)
            .map((input) => '${_displayInputNumber(input.raw)} ${input.unit}')
            .join(' · '),
    };
    final preview = _previewResults(snapshot);
    final theme = Theme.of(context);
    return MiningSurface(
      color: highlighted
          ? colors.primaryContainer.withValues(alpha: 0.42)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: ValueKey('history-detail-${record.id}'),
            onTap: selectable
                ? onToggleSelect
                : onOpenDetail ??
                      () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              _HistoryDetail(record, onReuse: onReuse),
                        ),
                      ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 12, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (selectable)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Checkbox(
                        key: ValueKey('batch-select-${record.id}'),
                        value: selected,
                        onChanged: (_) => onToggleSelect?.call(),
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _recordToolTitle(snapshot),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Text(
                              _time(snapshot, full: false),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.outline,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        if (preview.shown.isNotEmpty)
                          Text(
                            _resultText(
                              preview.shown.first,
                              snapshot,
                              calculator,
                              places,
                            ),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        for (final result in preview.shown.skip(1))
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              _resultText(result, snapshot, calculator, places),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        if (preview.hiddenCount > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Container(
                              key: ValueKey(
                                'history-more-results-${record.id}',
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colors.secondaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '+${preview.hiddenCount} 项结果',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSecondaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        if (summary.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            summary,
                            maxLines:
                                snapshot.formulaId == generalCalculatorId ||
                                    custom != null
                                ? 2
                                : null,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (snapshot.memo case final memo?)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: colors.tertiaryContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.label_outline_rounded,
                                    size: 14,
                                    color: colors.onTertiaryContainer,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      memo,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: colors.onTertiaryContainer,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1, indent: 14, endIndent: 14),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
            child: Wrap(
              spacing: 4,
              children: [
                if (_canReuse(snapshot, calculator))
                  TextButton.icon(
                    key: ValueKey('history-reuse-${record.id}'),
                    onPressed: () => onReuse(context, snapshot),
                    icon: const Icon(Icons.input_rounded, size: 17),
                    label: const Text('带入输入'),
                  ),
                TextButton.icon(
                  key: ValueKey('history-memo-${record.id}'),
                  onPressed: () => _editMemo(context, ref),
                  icon: const Icon(Icons.label_outline_rounded, size: 17),
                  label: Text(snapshot.memo == null ? '加备注' : '改备注'),
                ),
                _DeleteHistoryButton(
                  key: ValueKey('history-delete-${record.id}'),
                  id: record.id,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DeleteHistoryButton extends ConsumerStatefulWidget {
  const _DeleteHistoryButton({
    super.key,
    required this.id,
    this.closeDetail = false,
  });

  final int id;
  final bool closeDetail;

  @override
  ConsumerState<_DeleteHistoryButton> createState() =>
      _DeleteHistoryButtonState();
}

class _DeleteHistoryButtonState extends ConsumerState<_DeleteHistoryButton> {
  bool _busy = false;

  Future<void> _confirmDelete() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final route = widget.closeDetail ? ModalRoute.of(context) : null;
    try {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('删除记录'),
          content: const Text('删除后无法恢复。'),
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
      if (!mounted || confirm != true) return;
      await ref.read(recordRepositoryProvider).deleteById(widget.id);
      if (route != null && route.isActive) {
        final navigator = route.navigator!;
        if (route.isCurrent) {
          navigator.pop();
        } else {
          navigator.removeRoute(route);
        }
      }
    } catch (_) {
      if (messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('删除失败，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: _busy ? null : _confirmDelete,
    style: TextButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.error,
    ),
    icon: const Icon(Icons.delete_outline_rounded, size: 17),
    label: const Text('删除'),
  );
}
