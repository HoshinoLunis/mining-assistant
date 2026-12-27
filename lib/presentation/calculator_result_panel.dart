part of 'calculator_page.dart';

class _CalculatorResultDock extends StatefulWidget {
  const _CalculatorResultDock({
    required this.resultAnchor,
    required this.calculator,
    required this.calculated,
    required this.snapshot,
    required this.resultOverrides,
    required this.places,
    required this.isGrade,
    required this.error,
    required this.saving,
    required this.compact,
    this.expanded = false,
    required this.onPrecisionChanged,
    required this.onUnitChanged,
    required this.onShowSteps,
    this.onFillExample,
  });

  final GlobalKey resultAnchor;
  final Calculator calculator;
  final _Calculated? calculated;
  final CalculationSnapshot? snapshot;
  final Map<String, Measurement> resultOverrides;
  final int places;
  final bool isGrade;
  final String? error;
  final bool saving;
  final bool compact;
  final bool expanded;
  final ValueChanged<int> onPrecisionChanged;
  final void Function(String key, MiningUnit unit) onUnitChanged;
  final VoidCallback onShowSteps;
  final VoidCallback? onFillExample;

  @override
  State<_CalculatorResultDock> createState() => _CalculatorResultDockState();
}

class _CalculatorResultDockState extends State<_CalculatorResultDock> {
  final _scrollController = ScrollController();
  final _lastOverrideUnits = <String, MiningUnit>{};
  bool _isScrollable = false;
  bool _hasMoreBelow = false;
  bool _scrollSyncScheduled = false;

  @override
  void initState() {
    super.initState();
    _syncOverrideUnits();
    _scheduleScrollSync();
  }

  @override
  void didUpdateWidget(covariant _CalculatorResultDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.compact ||
        widget.expanded ||
        widget.error != null ||
        widget.calculated == null ||
        widget.snapshot == null) {
      _isScrollable = false;
      _hasMoreBelow = false;
      _lastOverrideUnits.clear();
      return;
    }
    final overridesChanged = _syncOverrideUnits();
    final contentChanged =
        oldWidget.compact != widget.compact ||
        oldWidget.error != widget.error ||
        !identical(oldWidget.calculated, widget.calculated) ||
        oldWidget.places != widget.places ||
        oldWidget.calculator.id != widget.calculator.id ||
        oldWidget.isGrade != widget.isGrade ||
        overridesChanged;
    if (contentChanged) {
      _scheduleScrollSync();
    }
  }

  bool _syncOverrideUnits() {
    var changed = _lastOverrideUnits.length != widget.resultOverrides.length;
    if (!changed) {
      for (final entry in widget.resultOverrides.entries) {
        if (_lastOverrideUnits[entry.key] != entry.value.unit) {
          changed = true;
          break;
        }
      }
    }
    if (!changed) return false;
    _lastOverrideUnits
      ..clear()
      ..addEntries(
        widget.resultOverrides.entries.map(
          (entry) => MapEntry(entry.key, entry.value.unit),
        ),
      );
    return true;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleScrollSync() {
    if (_scrollSyncScheduled) return;
    _scrollSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollSyncScheduled = false;
      if (!mounted || !_scrollController.hasClients) return;
      _updateScrollMetrics(_scrollController.position);
    });
  }

  void _updateScrollMetrics(ScrollMetrics metrics) {
    final scrollable = metrics.maxScrollExtent > 2;
    final moreBelow =
        metrics.maxScrollExtent > 4 &&
        metrics.pixels < metrics.maxScrollExtent - 4;
    if (scrollable == _isScrollable && moreBelow == _hasMoreBelow) return;
    if (!mounted) return;
    setState(() {
      _isScrollable = scrollable;
      _hasMoreBelow = moreBelow;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (widget.error case final message?) {
      if (widget.compact) {
        return Material(
          key: widget.resultAnchor,
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 18,
                  color: colors.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return Material(
        key: widget.resultAnchor,
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 20,
                color: colors.onErrorContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onErrorContainer,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (widget.calculated == null || widget.snapshot == null) {
      return Material(
        key: widget.resultAnchor,
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(widget.compact ? 14 : 18),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.compact ? 12 : 14,
            vertical: widget.compact ? 8 : 12,
          ),
          child: Row(
            children: [
              Icon(
                Icons.bolt_rounded,
                size: widget.compact ? 18 : 20,
                color: colors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '输入参数后实时显示计算结果',
                  maxLines: widget.compact ? 1 : null,
                  overflow: widget.compact ? TextOverflow.ellipsis : null,
                  style:
                      (widget.compact
                              ? theme.textTheme.bodySmall
                              : theme.textTheme.bodyMedium)
                          ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ),
              if (widget.onFillExample case final fill?)
                FilledButton.tonal(
                  key: const ValueKey('dock-fill-example'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.compact ? 10 : 12,
                    ),
                    minimumSize: widget.compact ? const Size(0, 32) : null,
                    tapTargetSize: widget.compact
                        ? MaterialTapTargetSize.shrinkWrap
                        : null,
                  ),
                  onPressed: widget.saving ? null : fill,
                  child: const Text('带入算例'),
                ),
            ],
          ),
        ),
      );
    }

    final activeSnapshot = widget.snapshot!;
    final primary = activeSnapshot.results.entries.first;
    final label = primaryResultLabel(
      primary,
      activeSnapshot,
      widget.calculator,
    );
    final onHero = colors.onPrimaryContainer;

    if (widget.compact) {
      final extraCount = activeSnapshot.results.length - 1;
      return Material(
        key: widget.resultAnchor,
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          key: const ValueKey('dock-compact-bar'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: onHero.withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        flex: 2,
                        child: Text(
                          formatQuantity(
                            primary.value.value,
                            primary.value.unit,
                            widget.places,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: onHero,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (extraCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: onHero.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '+$extraCount',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: onHero,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton.icon(
                key: const ValueKey('show-steps-sheet'),
                style: TextButton.styleFrom(
                  foregroundColor: onHero,
                  backgroundColor: onHero.withValues(alpha: 0.1),
                  visualDensity: VisualDensity.compact,
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: widget.onShowSteps,
                icon: const Icon(Icons.functions_rounded, size: 15),
                label: const Text('步骤'),
              ),
            ],
          ),
        ),
      );
    }

    if (widget.expanded) {
      final secondary = activeSnapshot.results.entries.skip(1).toList();
      return Material(
        key: widget.resultAnchor,
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: onHero.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  _precisionMenu(context, widget.places, onHero),
                ],
              ),
              _resultValue(context, primary, label, primary: true),
              if (widget.isGrade)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '分母为干样总质量',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: onHero.withValues(alpha: 0.78),
                    ),
                  ),
                ),
              if (secondary.isNotEmpty) ...[
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final tileWidth = constraints.maxWidth >= 340
                        ? (constraints.maxWidth - 10) / 2
                        : constraints.maxWidth;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final entry in secondary)
                          SizedBox(
                            width: tileWidth,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: onHero.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  8,
                                  12,
                                  10,
                                ),
                                child: _resultValue(
                                  context,
                                  entry,
                                  recordedResultLabel(
                                    entry.key,
                                    activeSnapshot.inputs,
                                    widget.calculator,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
              for (final note in activeSnapshot.notes)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    note,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: onHero.withValues(alpha: 0.85),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Material(
      key: widget.resultAnchor,
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 248),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  _updateScrollMetrics(notification.metrics);
                  return false;
                },
                child: NotificationListener<ScrollMetricsNotification>(
                  onNotification: (notification) {
                    _updateScrollMetrics(notification.metrics);
                    return false;
                  },
                  child: Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: _isScrollable,
                    thickness: 3,
                    radius: const Radius.circular(999),
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  label,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: onHero.withValues(alpha: 0.85),
                                  ),
                                ),
                              ),
                              _precisionMenu(context, widget.places, onHero),
                              const SizedBox(width: 4),
                              TextButton.icon(
                                key: const ValueKey('show-steps-sheet'),
                                style: TextButton.styleFrom(
                                  foregroundColor: onHero,
                                  backgroundColor: onHero.withValues(
                                    alpha: 0.1,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                onPressed: widget.onShowSteps,
                                icon: const Icon(
                                  Icons.functions_rounded,
                                  size: 16,
                                ),
                                label: const Text('步骤'),
                              ),
                            ],
                          ),
                          _resultValue(context, primary, label, primary: true),
                          if (widget.isGrade)
                            Text(
                              '分母为干样总质量',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: onHero.withValues(alpha: 0.78),
                              ),
                            ),
                          for (final entry
                              in activeSnapshot.results.entries.skip(1))
                            _resultValue(
                              context,
                              entry,
                              recordedResultLabel(
                                entry.key,
                                activeSnapshot.inputs,
                                widget.calculator,
                              ),
                            ),
                          for (final note in activeSnapshot.notes)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                note,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: onHero.withValues(alpha: 0.85),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_hasMoreBelow)
              InkWell(
                key: const ValueKey('dock-more-results-hint'),
                onTap: () {
                  if (!_scrollController.hasClients) return;
                  final pos = _scrollController.position;
                  final target = (pos.pixels + 120).clamp(
                    0.0,
                    pos.maxScrollExtent,
                  );
                  _scrollController.animateTo(
                    target,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                  );
                },
                child: Container(
                  height: 26,
                  decoration: BoxDecoration(
                    color: onHero.withValues(alpha: 0.06),
                    border: Border(
                      top: BorderSide(color: onHero.withValues(alpha: 0.12)),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: onHero.withValues(alpha: 0.8),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '共 ${activeSnapshot.results.length} 项结果，向下滑动查看更多',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: onHero.withValues(alpha: 0.82),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _precisionMenu(BuildContext context, int places, Color fg) =>
      PopupMenuButton<int>(
        tooltip: '显示小数位数',
        initialValue: places,
        onSelected: widget.onPrecisionChanged,
        itemBuilder: (context) => [
          for (var count = minDecimalPlaces; count <= maxDecimalPlaces; count++)
            PopupMenuItem(value: count, child: Text('$count 位小数')),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: fg.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '小数位 $places',
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: fg, fontWeight: FontWeight.w600),
              ),
              Icon(Icons.arrow_drop_down_rounded, size: 18, color: fg),
            ],
          ),
        ),
      );

  Widget _resultValue(
    BuildContext context,
    MapEntry<String, RecordedResult> entry,
    String label, {
    bool primary = false,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final onHero = colors.onPrimaryContainer;
    final result = entry.value;
    final measurement = widget.calculated!.measurements[entry.key];
    final allowGradeUnits =
        measurement != null &&
        (measurement.unit == MiningUnit.gradeGramsPerTonne ||
            widget.isGrade ||
            (widget.calculator.id == 'weighted_grade' && entry.key == '加权品位') ||
            (widget.calculator.id == 'yield_grade_recovery' &&
                (entry.key == '精矿品位' || entry.key == '给矿品位')) ||
            (widget.calculator.id == 'batch_test_balance' &&
                entry.key.endsWith('品位')));
    final units =
        widget.calculator.type != CalculatorType.conversion &&
            measurement != null
        ? calculatorUnits(
            measurement.unit.kind,
            includeGradeGramsPerTonne: allowGradeUnits,
          )
        : const <MiningUnit>[];
    final selectedUnit = measurement == null
        ? null
        : widget.resultOverrides[entry.key]?.unit ?? measurement.unit;
    if (primary) {
      return Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: Semantics(
                    liveRegion: true,
                    child: SelectableText(
                      formatQuantity(result.value, result.unit, widget.places),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: onHero,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                if (units.length > 1 && selectedUnit != null) ...[
                  const SizedBox(width: 8),
                  _unitMenu(
                    context,
                    entry.key,
                    label,
                    units,
                    selectedUnit,
                    primary: true,
                  ),
                ],
              ],
            ),
            if (result.basis.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '结果基准：${result.basis}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: onHero.withValues(alpha: 0.78),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 1, color: onHero.withValues(alpha: 0.12)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (label.isNotEmpty)
                      Text(
                        label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: onHero.withValues(alpha: 0.84),
                        ),
                      ),
                    if (result.basis.isNotEmpty)
                      Text(
                        '结果基准：${result.basis}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: onHero.withValues(alpha: 0.74),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SelectableText(
                    formatQuantity(result.value, result.unit, widget.places),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: onHero,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (units.length > 1 && selectedUnit != null) ...[
                    const SizedBox(width: 4),
                    _unitMenu(
                      context,
                      entry.key,
                      label,
                      units,
                      selectedUnit,
                      primary: false,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _unitMenu(
    BuildContext context,
    String key,
    String label,
    List<MiningUnit> units,
    MiningUnit selectedUnit, {
    required bool primary,
  }) {
    final theme = Theme.of(context);
    final onHero = theme.colorScheme.onPrimaryContainer;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '$label输出单位',
      child: PopupMenuButton<MiningUnit>(
        key: ValueKey('result-unit-menu-$key'),
        enabled: !widget.saving,
        tooltip: '切换$label输出单位',
        initialValue: selectedUnit,
        onSelected: (unit) => widget.onUnitChanged(key, unit),
        itemBuilder: (context) => [
          for (final unit in units)
            CheckedPopupMenuItem<MiningUnit>(
              key: ValueKey(('result-unit-$key', unit)),
              value: unit,
              checked: unit == selectedUnit,
              child: Text(unit.symbol),
            ),
        ],
        child: Container(
          height: primary ? 28 : 26,
          padding: EdgeInsets.symmetric(horizontal: primary ? 8 : 5),
          decoration: BoxDecoration(
            color: onHero.withValues(alpha: widget.saving ? 0.05 : 0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (primary) ...[
                Text(
                  selectedUnit.symbol,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: onHero.withValues(alpha: widget.saving ? 0.45 : 1.0),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 2),
              ],
              Icon(
                Icons.arrow_drop_down_rounded,
                size: 18,
                color: onHero.withValues(alpha: widget.saving ? 0.45 : 0.9),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

List<String> _formatResultSteps({
  required Calculator calculator,
  required _Calculated calculated,
  required CalculationSnapshot snapshot,
  required Map<String, Measurement> resultOverrides,
  required int places,
}) {
  final primary = snapshot.results.entries.first;
  final label = primaryResultLabel(primary, snapshot, calculator);
  final quantities = calculated.snapshot.results.values.map(
    (result) => (value: result.value, unit: result.unit),
  );
  return [
    ...formatCalculationSteps(
      calculated.steps,
      places,
      results: quantities,
      stepQuantities: calculated.stepQuantities,
    ),
    for (final key in snapshot.results.keys)
      if (resultOverrides[key] case final converted?)
        formatUnitConversionStep(
          snapshot.results.length == 1
              ? ''
              : key == primary.key
              ? label
              : recordedResultLabel(key, snapshot.inputs, calculator),
          calculated.measurements[key]!,
          converted,
          places,
        ),
  ];
}

void _showCalculationStepsSheet(
  BuildContext context, {
  required Calculator calculator,
  required _Calculated calculated,
  required CalculationSnapshot snapshot,
  required Map<String, Measurement> resultOverrides,
  required int places,
}) {
  final steps = _formatResultSteps(
    calculator: calculator,
    calculated: calculated,
    snapshot: snapshot,
    resultOverrides: resultOverrides,
    places: places,
  );
  showCalculationStepsBottomSheet(context, steps);
}
