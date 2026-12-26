part of 'calculator_page.dart';

final _batchRowPattern = RegExp(
  r'^batch(?:Name|Mass|MainGrade|SubGrade|Selected|Role)(\d+)$',
);
final _batchCompPattern = RegExp(r'^batchComp(?:Name|Impurity)(\d+)$');
final _batchGradeV2Pattern = RegExp(r'^batchGrade_p(\d+)_(c\d+)$');

extension _CalculatorBatchBalance on _CalculatorPageState {
  bool get _hasTare => _entry('uniformTare').number.text.trim().isNotEmpty;

  Widget _buildBatchBody(
    BuildContext context, {
    required _Calculated? calculated,
    required CalculationSnapshot? snapshot,
    required int places,
    required CalculatorGuide? guide,
    required List<Widget> intro,
    required List<Widget> footer,
  }) {
    final isWide = MediaQuery.sizeOf(context).width >= 840;
    final formPane = _batchForm(intro, footer);
    final tablePane = _batchTablePane(
      context,
      calculated: calculated,
      snapshot: snapshot,
      places: places,
      guide: guide,
    );
    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 5, child: formPane),
          const VerticalDivider(width: 1),
          Expanded(
            flex: 6,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              child: tablePane,
            ),
          ),
        ],
      );
    }

    final isKeyboardOpen =
        widget.keyboardOpen || KeyboardVisibilityScope.isOpenOf(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ModeSegmentedSelector<bool>(
                key: const ValueKey('batch-view-toggle'),
                modes: const [
                  (value: false, label: '录入'),
                  (value: true, label: '汇总表'),
                ],
                selected: _batchShowTable,
                onChanged: (showTable) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  _setBatchShowTable(showTable);
                },
              ),
            ),
          ),
        ),
        if (!_batchShowTable) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, isKeyboardOpen ? 6 : 8),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: _CalculatorResultDock(
                  resultAnchor: _resultAnchor,
                  calculator: _calculator,
                  calculated: calculated,
                  snapshot: snapshot,
                  resultOverrides: _resultOverrides,
                  places: places,
                  isGrade: false,
                  error: _error,
                  saving: _saving,
                  compact: true,
                  onPrecisionChanged: _setPrecision,
                  onUnitChanged: _setResultUnit,
                  onFillExample:
                      !_saving && guide?.example != null && !_hasExampleInputs
                      ? () => _fillExample(guide!.example!)
                      : null,
                  onShowSteps: () {
                    if (calculated == null || snapshot == null) return;
                    _showCalculationStepsSheet(
                      context,
                      calculator: _calculator,
                      calculated: calculated,
                      snapshot: snapshot,
                      resultOverrides: _resultOverrides,
                      places: places,
                    );
                  },
                ),
              ),
            ),
          ),
          Expanded(child: formPane),
        ] else
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              child: tablePane,
            ),
          ),
      ],
    );
  }

  Widget _batchTablePane(
    BuildContext context, {
    required _Calculated? calculated,
    required CalculationSnapshot? snapshot,
    required int places,
    required CalculatorGuide? guide,
  }) {
    final colors = Theme.of(context).colorScheme;
    if (_error case final message?) {
      return Material(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.error_outline_rounded, color: colors.onErrorContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(color: colors.onErrorContainer),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final report = calculated?.batchReport;
    if (report == null || calculated == null || snapshot == null) {
      return MiningEmptyPanel(
        '录入产品干重和品位后，实时显示批次平衡汇总表。',
        action: guide?.example == null
            ? null
            : FilledButton.tonal(
                onPressed: _saving ? null : () => _fillExample(guide!.example!),
                child: const Text('带入算例'),
              ),
      );
    }
    return BatchBalanceTableView(
      report: report,
      places: places,
      onPrecisionChanged: _setPrecision,
      onShowSteps: () => _showCalculationStepsSheet(
        context,
        calculator: _calculator,
        calculated: calculated,
        snapshot: snapshot,
        resultOverrides: _resultOverrides,
        places: places,
      ),
      onExportXlsx: () =>
          exportBatchXlsxDialog(context, ref.read(formulaFileServiceProvider), [
            BatchExportItem(
              title: _memo.text.trim().isEmpty ? '批次试验汇总' : _memo.text.trim(),
              calculatedAt: snapshot.calculatedAt,
              memo: snapshot.memo,
              report: report,
            ),
          ]),
    );
  }

  Widget _batchForm(List<Widget> intro, List<Widget> footer) {
    final rows = _lab.products;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 712),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 2),
                    ...intro,
                    ..._batchHeader(),
                  ],
                ),
              ),
              SliverList.builder(
                itemCount: rows.length,
                findChildIndexCallback: (key) {
                  final index = rows.indexOf(
                    (key as ObjectKey).value! as _BalanceProductRow,
                  );
                  return index < 0 ? null : index;
                },
                itemBuilder: (context, index) =>
                    _batchProduct(rows[index], index),
              ),
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _labAddButton('添加产品', () => _lab.addProduct()),
                    const SizedBox(height: 12),
                    ...footer,
                    const SizedBox(height: 28),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _batchHeader() {
    final multiComp = _lab.components.length >= 2;
    return [
      _batchComponentsSection(multiComp),
      const SizedBox(height: 12),
      _batchOption(
        '统一皮重',
        _entry('uniformTare').hasInput,
        _inputField(_entry('uniformTare')),
        activeSummary: _entrySummary(_entry('uniformTare')),
        clearKey: const ValueKey('clear-optional-uniformTare'),
        onClear: () => _edit(() => _entry('uniformTare').reset()),
      ),
      const SizedBox(height: 12),
    ];
  }

  Widget _batchComponentsSection(bool multiComp) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (!multiComp && _lab.components.length == 1) {
      final only = _lab.components.single;
      return MiningSurface(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '计算组分（单组分名称选填）',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('batch-add-component'),
                    onPressed: _saving
                        ? null
                        : () => _edit(() => _lab.addComponent()),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('添加组分'),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: _batchText(
                      'batchCompName_${only.id}',
                      '组分名称（选填）',
                      only.name,
                      hint: '例如 Cu 或 S',
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    key: ValueKey('batch-comp-impurity-${only.id}'),
                    label: const Text('杂质'),
                    selected: only.isImpurity,
                    onSelected: _saving
                        ? null
                        : (selected) => _edit(() => only.isImpurity = selected),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return MiningSurface(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '多组分管理（≥2 个组分全员必填且不区分大小写判重）',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('batch-add-component'),
                  onPressed: _saving
                      ? null
                      : () => _edit(() => _lab.addComponent()),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('添加组分'),
                ),
              ],
            ),
            for (final (idx, comp) in _lab.components.indexed)
              Row(
                key: ValueKey('batch-comp-row-${comp.id}'),
                children: [
                  Expanded(
                    child: _batchText(
                      'batchCompName_${comp.id}',
                      '组分 ${idx + 1} 名称',
                      comp.name,
                      hint: idx == 0 ? '例如 S' : '例如 Zn',
                    ),
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    key: ValueKey('batch-comp-impurity-${comp.id}'),
                    label: const Text('杂质'),
                    selected: comp.isImpurity,
                    onSelected: _saving
                        ? null
                        : (selected) => _edit(() => comp.isImpurity = selected),
                  ),
                  IconButton(
                    key: ValueKey('batch-comp-remove-${comp.id}'),
                    tooltip: '删除组分 ${idx + 1}',
                    onPressed: _saving
                        ? null
                        : () => _edit(() => _lab.removeComponent(comp)),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _batchProduct(_BalanceProductRow row, int index) {
    final compSignature = _lab.components
        .map(
          (c) =>
              '${c.id}:${c.name.text}:${c.isImpurity}:${row.ensureGrade(c.id).unit.name}',
        )
        .join('|');
    final configuration = (
      index,
      _lab.products.length == 1,
      _saving,
      _hasTare,
      row.role,
      row.mass.unit,
      compSignature,
      Theme.of(context),
    );
    final cached = row.card;
    if (cached != null && cached.configuration == configuration) {
      return cached.widget;
    }
    final widget = Padding(
      key: ObjectKey(row),
      padding: const EdgeInsets.only(bottom: 12),
      child: _labCard(
        id: row.id,
        title: '产品 ${index + 1}',
        remove: _lab.products.length == 1
            ? null
            : () => _removeRow(() => _lab.products.remove(row), row.dispose),
        fields: [
          _batchText(
            'batchName${row.id}',
            '产品名称（选填）',
            row.name,
            hint: '例如 粗Ⅰk',
          ),
          ModeSegmentedSelector<BatchProductRole>(
            key: ValueKey('batch-role-${row.id}'),
            modes: [
              for (final role in BatchProductRole.values)
                (value: role, label: role.label),
            ],
            selected: row.role,
            onChanged: _saving ? null : (role) => _edit(() => row.role = role),
          ),
          _inputField(
            row.mass,
            label: '产品 ${index + 1} ${_hasTare ? '毛重' : '干质量'}',
          ),
          for (final comp in _lab.components)
            _inputField(
              row.ensureGrade(comp.id),
              label: '${comp.displayName}${comp.isImpurity ? '（杂质）' : ''} 品位',
              allowGradeUnits: true,
            ),
        ],
      ),
    );
    row.card = (configuration: configuration, widget: widget);
    return widget;
  }

  Widget _batchText(
    String id,
    String label,
    TextEditingController controller, {
    String? hint,
  }) => TextField(
    key: ValueKey('text-$id'),
    controller: controller,
    enabled: !_saving,
    decoration: calculatorFieldDecoration(context, label, hint: hint),
    onChanged: (_) => _edit(),
  );

  Widget _batchOption(
    String label,
    bool expanded,
    Widget input, {
    String? activeSummary,
    VoidCallback? onClear,
    Key? clearKey,
  }) => _OptionalSectionTile(
    key: ValueKey((label, _lab.generation)),
    initiallyExpanded: expanded,
    title: Text('$label（选填）', overflow: TextOverflow.ellipsis),
    activeSummary: activeSummary,
    onClear: onClear,
    clearKey: clearKey,
    enabled: !_saving,
    childrenPadding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
    child: input,
  );

  _Evaluation _calculateBatch(Map<String, RecordedInput> inputs) {
    final compSpecs = <BatchComponentSpec>[];
    final seenNames = <String>{};
    final multiComp = _lab.components.length >= 2;
    for (final (idx, comp) in _lab.components.indexed) {
      final trimmed = comp.name.text.trim();
      if (multiComp && trimmed.isEmpty) {
        throw CalculatorInputException(
          '有多个组分时，请填写第 ${idx + 1} 个组分名称。',
          incomplete: true,
        );
      }
      if (trimmed.isNotEmpty && !seenNames.add(trimmed.toLowerCase())) {
        throw CalculatorInputException('第 ${idx + 1} 个组分名称与其他组分重复（不区分大小写）。');
      }
      compSpecs.add(
        BatchComponentSpec(
          id: comp.id,
          name: trimmed,
          isImpurity: comp.isImpurity,
        ),
      );
      inputs['batchCompName${idx + 1}'] = _textInput(comp.name.text);
      inputs['batchCompImpurity${idx + 1}'] = _textInput(
        comp.isImpurity ? '是' : '否',
      );
    }
    inputs['batchCompCount'] = _textInput('${compSpecs.length}');

    final tare = _readOptionalQuantity(inputs, 'uniformTare');
    final products = <BatchTestProductV2>[];
    for (final (index, row) in _lab.products.indexed) {
      final position = index + 1;
      final name = row.name.text;
      inputs['batchName$position'] = _textInput(name);
      inputs['batchRole$position'] = _textInput(row.role.label);
      final grades = <String, Measurement>{};
      for (final comp in _lab.components) {
        final gradeEntry = row.ensureGrade(comp.id);
        grades[comp.id] = gradeEntry.read(
          inputs,
          id: 'batchGrade_p${position}_${comp.id}',
          label: '产品 $position ${comp.displayName} 品位',
          basisOverride: comp.name.text.trim(),
        );
      }
      products.add((
        name: name,
        role: row.role,
        mass: row.mass.read(
          inputs,
          id: 'batchMass$position',
          label: '产品 $position ${tare == null ? '干质量' : '毛重'}',
          basisOverride: tare == null ? null : '',
        ),
        grades: grades,
      ));
    }
    final report = calculateBatchTestBalanceV2(
      components: compSpecs,
      uniformTare: tare,
      products: products,
    );
    return _Evaluation(report.formulaResult, batchReport: report);
  }

  void _restoreBatch(Map<String, RecordedInput> inputs) {
    if (inputs['uniformTare'] case final tare?) {
      _restoreEntry(_entry('uniformTare'), tare);
    }
    final isV2 =
        inputs.containsKey('batchCompCount') ||
        inputs.keys.any((k) => _batchCompPattern.hasMatch(k));
    if (isV2) {
      _restoreBatchV2(inputs);
    } else {
      _restoreBatchV1(inputs);
    }
  }

  void _restoreBatchV2(Map<String, RecordedInput> inputs) {
    final compIndexes = _rowIndexes(inputs, _batchCompPattern);
    if (compIndexes.isEmpty) {
      _lab.addComponent();
    } else {
      for (final idx in compIndexes) {
        _lab.addComponent(
          id: 'c$idx',
          name: inputs['batchCompName$idx']?.raw ?? '',
          isImpurity: inputs['batchCompImpurity$idx']?.raw == '是',
        );
      }
    }
    final rowIndexes = _rowIndexes(inputs, _batchRowPattern);
    if (rowIndexes.isEmpty) {
      _restoreWarnings.add('历史记录缺少产品行，请重新录入。');
      _lab.addProduct();
      _lab.addProduct();
      return;
    }
    final gradeKeys = inputs.keys.toList();
    for (final index in rowIndexes) {
      final rawRole = inputs['batchRole$index']?.raw;
      final role =
          BatchProductRole.values
              .where((item) => item.label == rawRole || item.name == rawRole)
              .firstOrNull ??
          BatchProductRole.unmarked;
      final row = _lab.addProduct(role: role);
      row.name.text = inputs['batchName$index']?.raw ?? '';
      _restoreEntry(
        row.mass,
        inputs['batchMass$index'],
        label: '产品 $index ${_hasTare ? '毛重' : '干质量'}',
        basisOverride: _hasTare ? '' : null,
      );
      for (final comp in _lab.components) {
        final gradeInput = inputs['batchGrade_p${index}_${comp.id}'];
        _restoreEntry(
          row.ensureGrade(comp.id),
          gradeInput,
          label: '产品 $index ${comp.displayName} 品位',
          allowGradeUnits: true,
        );
      }
      // Also restore any unmatched grade keys silently if ids changed.
      for (final key in gradeKeys) {
        final match = _batchGradeV2Pattern.firstMatch(key);
        if (match != null &&
            int.parse(match.group(1)!) == index &&
            !_lab.components.any((c) => c.id == match.group(2)!)) {
          _restoreWarnings.add('请核对历史记录中的部分组分品位。');
          break;
        }
      }
    }
  }

  void _restoreBatchV1(Map<String, RecordedInput> inputs) {
    final mainName = inputs['mainComponent']?.raw ?? '';
    final subName = inputs['subComponent']?.raw ?? '';
    final mainComp = _lab.addComponent(id: 'c1', name: mainName);
    final subComp = subName.trim().isEmpty
        ? null
        : _lab.addComponent(id: 'c2', name: subName, isImpurity: true);

    final indexes = _rowIndexes(inputs, _batchRowPattern);
    if (indexes.isEmpty) {
      _restoreWarnings.add('历史记录缺少产品行，请重新录入。');
      _lab.addProduct();
      _lab.addProduct();
      return;
    }
    for (final index in indexes) {
      final rawSelection = inputs['batchSelected$index']?.raw;
      final role = rawSelection == '是'
          ? BatchProductRole.concentrate
          : BatchProductRole.unmarked;
      final row = _lab.addProduct(role: role);
      if (rawSelection != '是' && rawSelection != '否') {
        _restoreWarnings.add('请核对产品 $index 的标记角色。');
      }
      row.name.text = inputs['batchName$index']?.raw ?? '';
      _restoreEntry(
        row.mass,
        inputs['batchMass$index'],
        label: '产品 $index ${_hasTare ? '毛重' : '干质量'}',
        basisOverride: _hasTare ? '' : null,
      );
      _restoreEntry(
        row.ensureGrade(mainComp.id),
        inputs['batchMainGrade$index'],
        label: '产品 $index ${mainComp.displayName} 品位',
        allowGradeUnits: true,
      );
      if (subComp != null) {
        _restoreEntry(
          row.ensureGrade(subComp.id),
          inputs['batchSubGrade$index'],
          label: '产品 $index ${subComp.displayName} 品位',
          allowGradeUnits: true,
        );
      }
    }
  }
}
