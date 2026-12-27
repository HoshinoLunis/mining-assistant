part of 'history_page.dart';

class _HistoryDetail extends StatelessWidget {
  const _HistoryDetail(this.record, {required this.onReuse});

  final SavedCalculation record;
  final OpenSavedCalculation onReuse;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('记录详情')),
    body: SafeArea(
      top: false,
      bottom: false,
      child: _HistoryDetailBody(record, onReuse: onReuse, embedded: false),
    ),
  );
}

class _HistoryDetailBody extends ConsumerStatefulWidget {
  const _HistoryDetailBody(
    this.record, {
    required this.onReuse,
    required this.embedded,
  });

  final SavedCalculation record;
  final OpenSavedCalculation onReuse;
  final bool embedded;

  @override
  ConsumerState<_HistoryDetailBody> createState() => _HistoryDetailBodyState();
}

class _HistoryDetailBodyState extends ConsumerState<_HistoryDetailBody> {
  late String? _memo = widget.record.snapshot.memo;
  bool _savingMemo = false;

  @override
  void didUpdateWidget(covariant _HistoryDetailBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.record.id != widget.record.id ||
        oldWidget.record.snapshot.memo != widget.record.snapshot.memo) {
      _memo = widget.record.snapshot.memo;
    }
  }

  CalculationSnapshot get _snapshot {
    final original = widget.record.snapshot;
    if (_memo == original.memo) return original;
    return CalculationSnapshot(
      formulaId: original.formulaId,
      formulaVersion: original.formulaVersion,
      calculatedAt: original.calculatedAt,
      inputs: original.inputs,
      results: original.results,
      notes: original.notes,
      memo: _memo,
      metadataJson: original.metadataJson,
    );
  }

  Future<void> _editMemo() async {
    if (_savingMemo) return;
    final messenger = ScaffoldMessenger.of(context);
    final updated = await showMemoBottomSheet(
      context,
      title: _memo == null ? '添加试验备注' : '编辑试验备注',
      initialMemo: _memo,
      subtitle: _recordToolTitle(_snapshot),
    );
    if (!mounted || updated == null) return;
    setState(() => _savingMemo = true);
    try {
      await ref
          .read(recordRepositoryProvider)
          .updateMemo(widget.record.id, updated);
      final trimmed = updated.trim();
      if (mounted) {
        setState(() => _memo = trimmed.isEmpty ? null : trimmed);
      }
    } catch (_) {
      if (messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('备注保存失败，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _savingMemo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final calculator = calculatorForId(snapshot.formulaId);
    final places = _historyPlaces(ref, snapshot);
    final frozen = readFrozenCustomFormula(snapshot);
    final custom = frozen?.formula;
    final batchReport = decodeBatchBalanceReport(snapshot);
    final displayedInputs = batchReport == null
        ? snapshot.inputs
        : batchInputsForRead(snapshot, report: batchReport);
    final liveFormulas = custom == null
        ? null
        : ref.watch(customFormulasProvider).value;
    final live = liveFormulas
        ?.where((formula) => formula.id == custom?.id)
        .firstOrNull;
    final changedOrDeleted =
        liveFormulas != null && (live == null || !frozen!.matches(live));
    final recordedVariables = {
      for (final variable in custom?.variables ?? []) variable.varId: variable,
    };
    final title = _recordToolTitle(snapshot);
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        widget.embedded ? 20 : 16,
        12,
        widget.embedded ? 20 : 16,
        28,
      ),
      children: [
        MiningHeading(title),
        const SizedBox(height: 12),
        MiningSurface(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText('来源：$title'),
                if (!snapshot.formulaId.startsWith(customFormulaToolPrefix))
                  SelectableText('公式标识：${snapshot.formulaId}'),
                SelectableText('公式版本：${snapshot.formulaVersion}'),
                SelectableText('计算时间：${_time(snapshot)}'),
                if (_memo case final memo?)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.tertiaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: SelectableText(
                        '试验备注：$memo',
                        style: TextStyle(
                          color: colors.onTertiaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_canReuse(snapshot, calculator))
                      FilledButton.icon(
                        key: const ValueKey('history-detail-reuse'),
                        onPressed: () => widget.onReuse(context, snapshot),
                        icon: const Icon(Icons.input_rounded, size: 18),
                        label: const Text('带入输入'),
                      ),
                    if (batchReport != null)
                      FilledButton.tonalIcon(
                        key: const ValueKey('history-detail-export-xlsx'),
                        onPressed: () => exportBatchXlsxDialog(
                          context,
                          ref.read(formulaFileServiceProvider),
                          [
                            BatchExportItem(
                              title: '批次 #${widget.record.id}',
                              calculatedAt: snapshot.calculatedAt,
                              memo: snapshot.memo,
                              report: batchReport,
                            ),
                          ],
                        ),
                        icon: const Icon(Icons.table_view_rounded, size: 18),
                        label: const Text('导出 Excel'),
                      ),
                    CopyResultButton(
                      snapshot: snapshot,
                      calculator: calculator,
                      places: places,
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('history-detail-memo'),
                      onPressed: _savingMemo ? null : _editMemo,
                      icon: const Icon(Icons.label_outline_rounded, size: 18),
                      label: Text(_memo == null ? '添加备注' : '编辑备注'),
                    ),
                    _DeleteHistoryButton(
                      key: const ValueKey('history-detail-delete'),
                      id: widget.record.id,
                      closeDetail: !widget.embedded,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (batchReport != null) ...[
          const SizedBox(height: 12),
          BatchBalanceTableView(
            key: const ValueKey('history-batch-table'),
            report: batchReport,
            places: places,
            compact: true,
          ),
        ],
        if (custom != null) ...[
          const SizedBox(height: 12),
          MiningSurface(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const MiningHeading('保存时的公式', section: true),
                  if (changedOrDeleted) const Text('原公式已更新或已删除，当前展示历史快照版本'),
                  FormulaMathCanvas(
                    key: const ValueKey('history-frozen-formula'),
                    root: custom.ast,
                    variables: custom.variables,
                    resultLabel: custom.resultLabel,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        _HistorySection(
          title: '原始输入',
          rows: [
            for (final MapEntry(key: id, value: input)
                in displayedInputs.entries)
              _HistoryValue(
                label:
                    recordedVariables[id]?.label ??
                    (custom == null
                        ? recordedInputLabel(id, calculator)
                        : '变量'),
                value:
                    '「${input.raw}」'
                    '${_recordUnitSuffix(recordedVariables[id]?.unit ?? input.unit)}',
                basis: custom != null || input.basis.isEmpty
                    ? ''
                    : '基准：${input.basis}',
              ),
          ],
          emptyMessage: '无已保存的输入。',
        ),
        const SizedBox(height: 12),
        _HistorySection(
          title: '保存结果',
          rows: [
            for (final entry in snapshot.results.entries)
              _HistoryValue(
                label:
                    custom?.resultLabel ??
                    (snapshot.formulaId == generalCalculatorId
                        ? '结果'
                        : recordedResultLabel(
                            entry.key,
                            snapshot.inputs,
                            calculator,
                          )),
                value: _recordValueText(entry.value, snapshot, places),
                basis: entry.value.basis.isEmpty
                    ? ''
                    : '结果基准：${entry.value.basis}',
              ),
            for (final note in snapshot.notes) SelectableText(note),
          ],
          emptyMessage: '无已保存的结果。',
        ),
      ],
    );
  }
}

class _HistorySection extends StatelessWidget {
  const _HistorySection({
    required this.title,
    required this.rows,
    required this.emptyMessage,
  });

  final String title;
  final List<Widget> rows;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return MiningSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: MiningHeading(title, section: true),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Text(
                emptyMessage,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ),
          for (final row in rows) ...[
            const Divider(height: 1, indent: 14, endIndent: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: row,
            ),
          ],
        ],
      ),
    );
  }
}

class _HistoryValue extends StatelessWidget {
  const _HistoryValue({
    required this.label,
    required this.value,
    required this.basis,
  });

  final String label;
  final String value;
  final String basis;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SelectableText.rich(
      TextSpan(
        children: [
          if (label.isNotEmpty)
            TextSpan(
              text: '$label：',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          TextSpan(
            text: value,
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (basis.isNotEmpty)
            TextSpan(
              text: '\n$basis',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
