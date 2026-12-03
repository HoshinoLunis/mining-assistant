part of 'calculator_page.dart';

final _stageRowPattern = RegExp(r'^stage(?:Name|Volume)(\d+)$');

extension _CalculatorP1Inputs on _CalculatorPageState {
  List<CalculatorEntry> get _yieldGradeRecoveryInputs => [
    if (_solveTarget != YieldGradeRecoveryTarget.yieldRate) _entry('yieldRate'),
    if (_solveTarget != YieldGradeRecoveryTarget.feedGrade) _entry('feedGrade'),
    if (_solveTarget != YieldGradeRecoveryTarget.concentrateGrade)
      _entry('concentrateGrade'),
    if (_solveTarget != YieldGradeRecoveryTarget.recovery) _entry('recovery'),
  ];

  Widget _solveTargetField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        '求解目标',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        key: const ValueKey('solve-target'),
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final target in YieldGradeRecoveryTarget.values)
            ChoiceChip(
              key: ValueKey('solve-target-${target.name}'),
              label: Text(yieldGradeRecoveryTargetLabel(target)),
              selected: _solveTarget == target,
              onSelected: _saving
                  ? null
                  : (selected) {
                      if (selected) _edit(() => _solveTarget = target);
                    },
            ),
        ],
      ),
    ],
  );

  Widget _feedYieldField() => _optionalInput(
    '给矿对原矿产率',
    _inputField(_entry('feedYieldToOriginal'), onDone: _calculate),
    activeSummary: _entrySummary(_entry('feedYieldToOriginal')),
    clearKey: const ValueKey('clear-optional-feedYieldToOriginal'),
    onClear: () => _edit(() => _entry('feedYieldToOriginal').reset()),
  );

  List<Widget> _reagentStageFields() => [
    for (final (index, row) in _lab.stages.indexed) ...[
      _labCard(
        id: row.id,
        title: '加药点 ${index + 1}',
        remove: _lab.stages.length == 1
            ? null
            : () => _removeRow(() => _lab.stages.remove(row), row.dispose),
        fields: [
          TextField(
            key: ValueKey('text-stageName${row.id}'),
            controller: row.name,
            enabled: !_saving,
            textInputAction: TextInputAction.next,
            decoration: calculatorFieldDecoration(
              context,
              '加药点名称（选填）',
              hint: '例如 粗Ⅰ',
            ),
            onChanged: (_) => _edit(),
          ),
          _inputField(
            row.volume,
            label: '第 ${index + 1} 段溶液体积',
            onDone: row == _lab.stages.last ? _calculate : null,
          ),
        ],
      ),
      const SizedBox(height: 12),
    ],
    _labAddButton('添加加药点', _lab.addStage),
    const SizedBox(height: 12),
  ];

  _Evaluation _calculateThreeGrade(Map<String, RecordedInput> inputs) {
    final component = _sharedComponent.text;
    final feed = _entry('feedGrade').read(inputs, sharedComponent: component);
    final concentrate = _entry('concentrateGrade')
        .read(inputs, sharedComponent: component);
    final tailings = _entry('tailingsGrade')
        .read(inputs, sharedComponent: component);
    final feedYield = _readOptionalQuantity(inputs, 'feedYieldToOriginal');
    return _Evaluation(
      calculateThreeGrade(
        feedGrade: feed,
        concentrateGrade: concentrate,
        tailingsGrade: tailings,
        feedYieldToOriginal: feedYield,
      ),
    );
  }

  _Evaluation _calculateYieldGradeRecovery(Map<String, RecordedInput> inputs) {
    inputs['solveTarget'] = _textInput(
      yieldGradeRecoveryTargetLabel(_solveTarget),
    );
    final component = _sharedComponent.text;
    final values = {
      for (final entry in _yieldGradeRecoveryInputs)
        entry.spec.id: entry.read(inputs, sharedComponent: component),
    };
    return _Evaluation(
      calculateYieldGradeRecovery(
        target: _solveTarget,
        yieldRate: values['yieldRate'],
        feedGrade: values['feedGrade'],
        concentrateGrade: values['concentrateGrade'],
        recovery: values['recovery'],
      ),
    );
  }

  _Evaluation _calculateDosageFromVolume(Map<String, RecordedInput> inputs) {
    final dryOreMass = _entry('dryOreMass').read(inputs);
    final concentration = _entry('concentration').read(inputs);
    if (_lab.stages.length == 1 &&
        _lab.stages.single.name.text.trim().isEmpty) {
      final volume = _lab.stages.single.volume.read(
        inputs,
        id: 'solutionVolume',
        label: '药剂溶液体积',
      );
      return _Evaluation(
        calculateDosageFromVolume(
          dryOreMass: dryOreMass,
          concentration: concentration,
          solutionVolume: volume,
        ),
      );
    }
    final stages = <ReagentAdditionStage>[];
    for (final (index, row) in _lab.stages.indexed) {
      final position = index + 1;
      final stageName = row.name.text;
      if (stageName.isNotEmpty) {
        inputs['stageName$position'] = _textInput(stageName);
      }
      stages.add((
        name: stageName,
        volume: row.volume.read(
          inputs,
          id: 'stageVolume$position',
          label: '第 $position 段溶液体积',
        ),
      ));
    }
    return _Evaluation(
      calculateDosageFromVolumes(
        dryOreMass: dryOreMass,
        concentration: concentration,
        stages: stages,
      ),
    );
  }

  void _restoreThreeGrade(Map<String, RecordedInput> inputs) {
    final grades = <RecordedInput?>[];
    for (final id in ['feedGrade', 'concentrateGrade', 'tailingsGrade']) {
      final input = inputs[id];
      _restoreEntry(_entry(id), input);
      grades.add(input);
    }
    _restoreSharedComponent(grades);
    if (inputs['feedYieldToOriginal'] case final feedYield?) {
      _restoreEntry(_entry('feedYieldToOriginal'), feedYield);
    }
  }

  void _restoreYieldGradeRecovery(Map<String, RecordedInput> inputs) {
    final saved = inputs['solveTarget']?.raw;
    final restored = YieldGradeRecoveryTarget.values
        .where((target) => yieldGradeRecoveryTargetLabel(target) == saved)
        .firstOrNull;
    if (restored == null) {
      _restoreWarnings.add('请核对历史记录的求解目标。');
    } else {
      _solveTarget = restored;
    }
    final grades = <RecordedInput?>[];
    for (final entry in _yieldGradeRecoveryInputs) {
      final input = inputs[entry.spec.id];
      _restoreEntry(entry, input);
      if (entry.spec.basis == InputBasis.sharedComponent) {
        grades.add(input);
      }
    }
    _restoreSharedComponent(grades);
  }

  void _restoreDosageFromVolume(Map<String, RecordedInput> inputs) {
    _restoreEntry(_entry('dryOreMass'), inputs['dryOreMass']);
    _restoreEntry(_entry('concentration'), inputs['concentration']);
    final indexes = _rowIndexes(inputs, _stageRowPattern);
    if (indexes.isEmpty) {
      final row = _lab.addStage();
      _restoreEntry(row.volume, inputs['solutionVolume'], label: '药剂溶液体积');
      return;
    }
    for (final index in indexes) {
      final row = _lab.addStage();
      row.name.text = inputs['stageName$index']?.raw ?? '';
      _restoreEntry(
        row.volume,
        inputs['stageVolume$index'],
        label: '第 $index 段溶液体积',
      );
    }
  }
}
