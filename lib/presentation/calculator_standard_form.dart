part of 'calculator_page.dart';

extension _CalculatorStandardForm on _CalculatorPageState {
  Widget _buildStandardDesktopBody(
    BuildContext context, {
    required _Calculated? calculated,
    required CalculationSnapshot? snapshot,
    required int places,
    required CalculatorGuide? guide,
    required List<Widget> intro,
    required List<Widget> footer,
    required List<CalculatorEntry> visibleInputs,
  }) {
    final steps = calculated != null && snapshot != null
        ? _formatResultSteps(
            calculator: _calculator,
            calculated: calculated,
            snapshot: snapshot,
            resultOverrides: _resultOverrides,
            places: places,
          )
        : const <String>[];
    final colors = Theme.of(context).colorScheme;
    return Row(
      key: const ValueKey('calculator-desktop-split'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _standardInputChildren(
                intro: intro,
                visibleInputs: visibleInputs,
              ),
            ),
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 5,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _CalculatorResultDock(
                  resultAnchor: _resultAnchor,
                  calculator: _calculator,
                  calculated: calculated,
                  snapshot: snapshot,
                  resultOverrides: _resultOverrides,
                  places: places,
                  isGrade: _isGrade,
                  error: _error,
                  saving: _saving,
                  compact: false,
                  expanded: true,
                  onPrecisionChanged: _setPrecision,
                  onUnitChanged: _setResultUnit,
                  onFillExample:
                      !_saving && guide?.example != null && !_hasExampleInputs
                      ? () => _fillExample(guide!.example!)
                      : null,
                  onShowSteps: () {},
                ),
                if (steps.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  MiningSurface(
                    key: const ValueKey('desktop-live-steps'),
                    color: colors.surfaceContainerLow,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.functions_rounded,
                                size: 18,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '实时计算推导',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ],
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
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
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
                if (footer.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  ...footer,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _standardInputChildren({
    required List<Widget> intro,
    required List<CalculatorEntry> visibleInputs,
  }) => [
    ...intro,
    if (_isRecovery) ..._recoveryFields(),
    if (_isConversion) ..._conversionFields(),
    if (_isSlurry && !_isSlurryMixing) ...[
      _slurryModeField(),
      const SizedBox(height: 12),
    ],
    if (_isDensityFlask) ...[_flaskModeField(), const SizedBox(height: 12)],
    if (_isRapidSieve) ...[
      _rapidSieveModeField(),
      if (_rapidSieveMode == RapidSieveMode.fromVolume)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('按清水密度 1 g/mL 推算满水壶重。'),
        ),
      const SizedBox(height: 12),
    ],
    if (_isYieldGradeRecovery) ...[
      _solveTargetField(),
      const SizedBox(height: 12),
    ],
    if (_hasSharedComponent) ...[
      _optionalSharedComponent(),
      const SizedBox(height: 12),
    ],
    if (visibleInputs.isNotEmpty) ...[
      MiningSurface(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              for (final entry in visibleInputs)
                _inputField(
                  entry,
                  label: _inputLabel(entry.spec.id),
                  onDone:
                      !_isDx &&
                          !_usesRatio &&
                          !_isDosageFromVolume &&
                          entry == visibleInputs.last &&
                          !_optionalInputController.isExpanded &&
                          !_componentInputController.isExpanded
                      ? _calculate
                      : null,
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
    ],
    if (_isThreeGrade) ...[_feedYieldField(), const SizedBox(height: 12)],
    if (_isDosageFromVolume) ..._reagentStageFields(),
    if (_usesRatio) ...[_liquidSolidRatioField(), const SizedBox(height: 12)],
    if (_isSlurryMixing) ..._streamFields(),
    if (_hasPhaseDensities) ...[
      _phaseDensityFields(),
      const SizedBox(height: 12),
    ],
    if (_isDensityFlask) ...[
      _optionalInput(
        '自定义液体密度',
        _inputField(_entry('liquidDensity'), onDone: _calculate),
        activeSummary: _entrySummary(_entry('liquidDensity')),
        clearKey: const ValueKey('clear-optional-liquidDensity'),
        onClear: () => _edit(() => _entry('liquidDensity').reset()),
      ),
      const SizedBox(height: 12),
    ],
    if (_isGrade || _isContainedMass) ...[
      _optionalGradeName(),
      const SizedBox(height: 12),
    ],
    if (_hasProductRows) ..._productFields(),
    if (_isDx) ...[
      _targetPassingPresets(),
      const SizedBox(height: 12),
      ..._sieveFields(),
    ],
  ];

  String? _entrySummary(CalculatorEntry entry) {
    final raw = entry.number.text.trim();
    if (raw.isEmpty) return null;
    return '已设 $raw ${entry.unit.symbol}';
  }

  Widget _optionalInput(
    String title,
    Widget child, {
    ExpansibleController? controller,
    String? activeSummary,
    VoidCallback? onClear,
    Key? clearKey,
  }) => _OptionalSectionTile(
    controller: controller ?? _optionalInputController,
    onExpansionChanged: _optionalExpansionChanged,
    activeSummary: activeSummary,
    onClear: onClear,
    clearKey: clearKey,
    enabled: !_saving,
    title: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 6),
        Text(
          '选填',
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    ),
    child: child,
  );

  Widget _optionalSharedComponent() {
    final name = _sharedComponent.text.trim();
    return _optionalInput(
      '添加组分名称',
      TextField(
        key: const ValueKey('shared-component'),
        controller: _sharedComponent,
        enabled: !_saving,
        textInputAction: TextInputAction.next,
        decoration: calculatorFieldDecoration(context, '组分名称', hint: '例如 Cu'),
        onChanged: (_) => _edit(),
      ),
      controller: _componentInputController,
      activeSummary: name.isEmpty ? null : '已设 $name',
      clearKey: const ValueKey('clear-optional-sharedComponent'),
      onClear: () => _edit(() => _sharedComponent.clear()),
    );
  }

  Widget _optionalGradeName() {
    final name = _gradeName.basisText!.text.trim();
    final key = _isContainedMass ? 'basis-grade' : 'basis-componentMass';
    return _optionalInput(
      '添加组分名称',
      TextField(
        key: ValueKey(key),
        controller: _gradeName.basisText,
        enabled: !_saving,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _calculate(),
        decoration: calculatorFieldDecoration(context, '组分名称', hint: '例如 Cu'),
        onChanged: (_) => _edit(),
      ),
      controller: _componentInputController,
      activeSummary: name.isEmpty ? null : '已设 $name',
      clearKey: const ValueKey('clear-optional-componentName'),
      onClear: () => _edit(() => _gradeName.basisText!.clear()),
    );
  }

  Widget _inputField(
    CalculatorEntry entry, {
    String? label,
    String unitLabel = '单位',
    bool? allowGradeUnits,
    VoidCallback? onDone,
  }) => CalculatorInputField(
    key: ValueKey(entry.spec.id),
    entry: entry,
    enabled: !_saving,
    label: label,
    unitLabel: unitLabel,
    allowGradeUnits: allowGradeUnits,
    onChanged: _edit,
    onDone: onDone,
  );

  List<Widget> _recoveryFields() => [
    ModeSegmentedSelector<RecoveryBasis>(
      key: const ValueKey('recovery-basis'),
      modes: [
        for (final basis in RecoveryBasis.values)
          (value: basis, label: recoveryBasisLabel(basis)),
      ],
      selected: _recoveryBasis,
      onChanged: _saving
          ? null
          : (basis) => _edit(() => _recoveryBasis = basis),
    ),
    const SizedBox(height: 6),
    Text(
      '分母为${recoveryBasisLabel(_recoveryBasis)}中目标组分的质量。',
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
    const SizedBox(height: 12),
  ];

  List<Widget> _productFields() => [
    for (final (index, row) in _products.indexed) ...[
      CalculatorProductFields(
        key: ValueKey(row.id),
        row: row,
        index: index + 1,
        selectProducts: _isProductRecovery,
        enabled: !_saving,
        onChanged: _edit,
        onDone: row == _products.last ? _calculate : null,
        onRemove: _products.length == 1
            ? null
            : () => _removeRow(() => _products.remove(row), row.dispose),
      ),
      const SizedBox(height: 12),
    ],
    Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        onPressed: _saving ? null : () => _edit(_addProduct),
        icon: const Icon(Icons.add_rounded),
        label: const Text('添加产品'),
      ),
    ),
    const SizedBox(height: 12),
  ];

  List<Widget> _sieveFields() => [
    for (final (position, row) in _sieves.indexed) ...[
      CalculatorSieveFields(
        key: ValueKey(row.id),
        row: row,
        index: position + 1,
        enabled: !_saving,
        onChanged: _edit,
        onDone: row == _sieves.last ? _calculate : null,
        onRemove: _sieves.length == 1
            ? null
            : () => _removeRow(() => _sieves.remove(row), row.dispose),
      ),
      const SizedBox(height: 12),
    ],
    Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        onPressed: _saving ? null : () => _edit(_addSieve),
        icon: const Icon(Icons.add_rounded),
        label: const Text('添加筛分行'),
      ),
    ),
    const SizedBox(height: 12),
  ];

  List<Widget> _conversionFields() {
    final kind = _conversionKind;
    final targetUnit = _targetUnit;
    final meshSource =
        _isParticleConversion &&
        _particleMode == ParticleConversionMode.meshToSize;
    final meshTarget =
        _isParticleConversion &&
        _particleMode == ParticleConversionMode.sizeToMesh;
    final hasReferenceInput = meshTarget && _usesKnownReference;
    return [
      CalculatorDropdown<QuantityKind>(
        label: '换算类别',
        value: kind,
        values: _pendingConversion?.kinds ?? QuantityKind.values,
        display: (kind) => kind.label,
        enabled: !_saving,
        hint: '请选择',
        onChanged: (kind) => _edit(() => _selectConversionKind(kind)),
      ),
      const SizedBox(height: 12),
      if (kind == null) ...[
        if (_pendingConversion?.source case final source?)
          Text('原数值「${source.raw}」 ${source.unit}'),
        if (_pendingConversion?.target case final target?)
          Text('原目标单位 $target'),
        const SizedBox(height: 12),
      ],
      if (kind != null) ...[
        if (_isParticleConversion) ...[
          ModeSegmentedSelector<ParticleConversionMode>(
            key: const ValueKey('particle-conversion-mode'),
            modes: [
              for (final mode in ParticleConversionMode.values)
                (value: mode, label: mode.label),
            ],
            selected: _particleMode,
            onChanged: _saving
                ? null
                : (mode) => _edit(() => _particleMode = mode),
          ),
          const SizedBox(height: 12),
        ],
        if (meshSource)
          SieveMeshFields(
            entry: _conversionMesh,
            enabled: !_saving,
            onChanged: _edit,
            onDone: _calculate,
          )
        else
          _inputField(
            _conversionSource,
            unitLabel: '原单位',
            label: meshTarget ? '实测筛孔尺寸' : null,
            allowGradeUnits: kind == QuantityKind.massFraction,
            onDone: hasReferenceInput ? null : _calculate,
          ),
        const SizedBox(height: 12),
        if (meshTarget) ...[
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('填写 600 或 800 目的实测筛孔'),
            value: _usesKnownReference,
            onChanged: _saving
                ? null
                : (value) => _edit(() => _usesKnownReference = value!),
          ),
          if (hasReferenceInput)
            SieveMeshFields(
              entry: _knownReference,
              enabled: !_saving,
              onChanged: _edit,
              onDone: _calculate,
            ),
        ] else
          Row(
            children: [
              Expanded(
                child: CalculatorDropdown<MiningUnit>(
                  label: '目标单位',
                  value: targetUnit,
                  values: calculatorUnits(
                    kind,
                    includeGradeGramsPerTonne:
                        kind == QuantityKind.massFraction,
                  ),
                  display: (unit) => unit.symbol,
                  enabled: !_saving,
                  hint: '请选择',
                  onChanged: (unit) => _edit(() => _targetUnit = unit),
                ),
              ),
              if (!meshSource && targetUnit != null) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: '互换原单位与目标单位',
                  icon: const Icon(Icons.swap_horiz_rounded),
                  onPressed: _saving
                      ? null
                      : () => _edit(() {
                          _targetUnit = _conversionSource.unit;
                          _conversionSource.unit = targetUnit;
                        }),
                ),
              ],
            ],
          ),
        const SizedBox(height: 12),
      ],
    ];
  }
}
