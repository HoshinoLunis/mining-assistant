part of 'calculator_page.dart';

final _nonZeroDigitPattern = RegExp('[1-9]');
final _exponentPattern = RegExp('[eE]');
final _streamRowPattern = RegExp(r'^stream(?:DrySolids|Fraction)(\d+)$');

extension _CalculatorSlurryModes on _CalculatorPageState {
  bool get _hasPhaseDensities =>
      _calculator.id == 'slurry_pulp_properties' || _isSlurryMixing;

  bool get _usesRatio =>
      _calculator.id == 'slurry_pulp_properties' && _lab.alternateMode;

  (String, String) get _slurryModes => switch (_calculator.id) {
    'slurry_solids_fraction' => ('按干固体与液体质量', '按烘干干重与矿浆总重'),
    'slurry_water_adjustment' => ('按干固体与现有水量', '按当前浓度与目标浓度'),
    _ => ('按固体质量分数', '按液固比'),
  };

  List<CalculatorEntry> get _slurryInputs => switch (_calculator.id) {
    'slurry_solids_fraction' => [
      _entry('drySolidsMass'),
      _entry(_lab.alternateMode ? 'slurryMass' : 'liquidMass'),
    ],
    'slurry_water_adjustment' => [
      _entry('drySolidsMass'),
      _entry(_lab.alternateMode ? 'currentSolidsFraction' : 'currentWaterMass'),
      _entry('targetSolidsFraction'),
    ],
    'slurry_pulp_properties' => [
      _entry('drySolidsMass'),
      if (!_usesRatio) _entry('solidsFraction'),
    ],
    _ => const [],
  };

  Widget _slurryModeField() => ModeSegmentedSelector<bool>(
    key: const ValueKey('slurry-mode'),
    modes: [
      (value: false, label: _slurryModes.$1),
      (value: true, label: _slurryModes.$2),
    ],
    selected: _lab.alternateMode,
    onChanged: _saving
        ? null
        : (mode) => _edit(() => _lab.alternateMode = mode),
  );

  Widget _liquidSolidRatioField() => TextField(
    key: const ValueKey('number-liquidSolidRatio'),
    controller: _lab.ratio,
    enabled: !_saving,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    textInputAction: TextInputAction.done,
    onSubmitted: (_) => _calculate(),
    decoration: calculatorFieldDecoration(context, '液固比'),
    onChanged: (_) => _edit(),
  );

  Widget _phaseDensityFields() {
    final solidSummary = _entrySummary(_entry('solidDensity'));
    final liquidSummary = _entrySummary(_entry('liquidDensity'));
    final solidPart = solidSummary?.replaceFirst('已设 ', '');
    final liquidPart = liquidSummary?.replaceFirst('已设 ', '');
    final activeSummary = switch ((solidPart, liquidPart)) {
      (final s?, final l?) => '已设 $s / $l',
      (final s?, null) => '已设 $s',
      (null, final l?) => '已设 液体 $l',
      (null, null) => null,
    };
    return _optionalInput(
      '矿石真密度与液体密度',
      Column(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('填写矿石真密度后计算体积与理论密度。'),
          _inputField(_entry('solidDensity')),
          _inputField(_entry('liquidDensity'), onDone: _calculate),
        ],
      ),
      activeSummary: activeSummary,
      clearKey: const ValueKey('clear-optional-phaseDensities'),
      onClear: () => _edit(() {
        _entry('solidDensity').reset();
        _entry('liquidDensity').reset();
      }),
    );
  }

  List<Widget> _streamFields() => [
    for (final (index, row) in _lab.streams.indexed) ...[
      _labCard(
        id: row.id,
        title: '第 ${index + 1} 股矿浆',
        remove: _lab.streams.length == 1
            ? null
            : () => _removeRow(() => _lab.streams.remove(row), row.dispose),
        fields: [
          _inputField(row.mass, label: '第 ${index + 1} 股干固体质量'),
          _inputField(row.concentration),
        ],
      ),
      const SizedBox(height: 12),
    ],
    _labAddButton('添加一股矿浆', _lab.addStream),
    const SizedBox(height: 12),
  ];

  _Evaluation _calculateSlurry(Map<String, RecordedInput> inputs) {
    if (_lab.alternateMode || _calculator.id == 'slurry_pulp_properties') {
      inputs['slurryMode'] = _textInput(
        _lab.alternateMode ? _slurryModes.$2 : _slurryModes.$1,
      );
    }
    final values = {
      for (final field in _slurryInputs) field.spec.id: field.read(inputs),
    };
    final solidDensity = _hasPhaseDensities
        ? _readOptionalQuantity(inputs, 'solidDensity')
        : null;
    final liquidDensity = _hasPhaseDensities
        ? _readOptionalQuantity(
            inputs,
            'liquidDensity',
            used: solidDensity != null,
          )
        : null;
    return _Evaluation(switch ((_calculator.id, _lab.alternateMode)) {
      ('slurry_solids_fraction', false) => calculateSlurrySolidsFraction(
        drySolidsMass: values['drySolidsMass']!,
        liquidMass: values['liquidMass']!,
      ),
      ('slurry_solids_fraction', true) => calculateSlurrySolidsFromTotal(
        drySolidsMass: values['drySolidsMass']!,
        slurryMass: values['slurryMass']!,
      ),
      ('slurry_water_adjustment', false) => calculateSlurryWaterAdjustment(
        drySolidsMass: values['drySolidsMass']!,
        currentWaterMass: values['currentWaterMass']!,
        targetSolidsFraction: values['targetSolidsFraction']!,
      ),
      ('slurry_water_adjustment', true) =>
        calculateSlurryWaterAdjustmentByFraction(
          drySolidsMass: values['drySolidsMass']!,
          currentSolidsFraction: values['currentSolidsFraction']!,
          targetSolidsFraction: values['targetSolidsFraction']!,
        ),
      ('slurry_pulp_properties', _) => calculateSlurryPulpProperties(
        drySolidsMass: values['drySolidsMass']!,
        solidsFraction: values['solidsFraction'],
        liquidSolidRatio: _usesRatio ? _readRatio(inputs) : null,
        solidDensity: solidDensity,
        liquidDensity: liquidDensity,
      ),
      ('slurry_mixing', _) => calculateSlurryMixing(
        streams: [
          for (final (index, row) in _lab.streams.indexed)
            (
              drySolidsMass: row.mass.read(
                inputs,
                id: 'streamDrySolids${index + 1}',
                label: '第 ${index + 1} 股干固体质量',
              ),
              solidsFraction: row.concentration.read(
                inputs,
                id: 'streamFraction${index + 1}',
                label: '第 ${index + 1} 股固体质量分数',
              ),
            ),
        ],
        solidDensity: solidDensity,
        liquidDensity: liquidDensity,
      ),
      _ => throw StateError('Unknown slurry calculator ${_calculator.id}'),
    });
  }

  Measurement? _readOptionalQuantity(
    Map<String, RecordedInput> inputs,
    String id, {
    bool used = true,
  }) {
    final entry = _entry(id);
    final raw = entry.number.text;
    if (used && raw.trim().isNotEmpty) return entry.read(inputs);
    if (entry.hasInput) {
      inputs[id] = (raw: raw, unit: entry.unit.symbol, basis: '');
    }
    return null;
  }

  double _readRatio(Map<String, RecordedInput>? inputs) {
    final raw = _lab.ratio.text;
    inputs?['liquidSolidRatio'] = _textInput(raw);
    if (raw.trim().isEmpty) {
      throw const CalculatorInputException('液固比：请输入数值。', incomplete: true);
    }
    final value = double.tryParse(raw.trim());
    final error = switch (value) {
      null => UnitError.invalidNumber,
      final double number when !number.isFinite => UnitError.invalidNumber,
      final double number when number < 0 => UnitError.negativeValue,
      0.0
          when _nonZeroDigitPattern.hasMatch(
            raw.split(_exponentPattern).first,
          ) =>
        UnitError.outOfRange,
      _ => null,
    };
    if (error != null) {
      throw CalculatorInputException('液固比：${calculatorUnitMessage(error)}');
    }
    return value!;
  }

  void _restoreSlurry(Map<String, RecordedInput> inputs, String? version) {
    if (!_isSlurryMixing) {
      final mode = inputs['slurryMode']?.raw;
      _lab.alternateMode =
          mode == _slurryModes.$2 || (mode == null && version == '2');
      if (mode != null && mode != _slurryModes.$1 && mode != _slurryModes.$2) {
        _restoreWarnings.add('请核对历史记录的计算方式。');
      }
    }
    for (final entry in _slurryInputs) {
      _restoreEntry(entry, inputs[entry.spec.id]);
    }
    if (_usesRatio) {
      final ratio = inputs['liquidSolidRatio'];
      if (ratio == null || ratio.unit.isNotEmpty) {
        _restoreWarnings.add('请核对并补填液固比。');
      } else {
        _lab.ratio.text = ratio.raw;
      }
    }
    if (_hasPhaseDensities) {
      for (final field in ['solidDensity', 'liquidDensity']) {
        if (inputs[field] case final value?) {
          _restoreEntry(_entry(field), value);
        }
      }
    }
    if (!_isSlurryMixing) return;
    final indexes = _rowIndexes(inputs, _streamRowPattern);
    if (indexes.isEmpty) {
      _restoreWarnings.add('历史记录缺少矿浆分股数据，请重新录入。');
      _addInitialRows();
    }
    for (final index in indexes) {
      final row = _lab.addStream();
      _restoreEntry(
        row.mass,
        inputs['streamDrySolids$index'],
        label: '第 $index 股干固体质量',
      );
      _restoreEntry(
        row.concentration,
        inputs['streamFraction$index'],
        label: '第 $index 股固体质量分数',
      );
    }
  }
}
