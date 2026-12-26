part of 'calculator_page.dart';

typedef _PendingConversion = ({
  List<QuantityKind> kinds,
  RecordedInput? source,
  String? target,
});

final _productRowPattern = RegExp(
  r'^(?:productMass|productGrade|selectedProduct)([0-9]+)$',
);
final _sieveRowPattern = RegExp(
  r'^(?:aperture|passing|mesh|effectiveAperture|apertureOverride)([0-9]+)$',
);

extension _CalculatorRestore on _CalculatorPageState {
  void _restoreInputs(
    String formulaId,
    Map<String, RecordedInput> inputs, {
    String? fallbackTarget,
    String? formulaVersion,
  }) {
    if (_isConversion) {
      _restoreConversion(formulaId, inputs, fallbackTarget);
      return;
    }
    if (_isSlurry) {
      _restoreSlurry(inputs, formulaVersion);
      return;
    }
    if (_isBatchBalance) {
      _restoreBatch(inputs);
      return;
    }
    if (_isThreeGrade) {
      _restoreThreeGrade(inputs);
      return;
    }
    if (_isYieldGradeRecovery) {
      _restoreYieldGradeRecovery(inputs);
      return;
    }
    if (_isDosageFromVolume) {
      _restoreDosageFromVolume(inputs);
      return;
    }
    if (_isDx) {
      if (inputs.containsKey('targetPassing') || formulaVersion == '2') {
        _restoreEntry(_entry('targetPassing'), inputs['targetPassing']);
      }
      _restoreSieveRows(inputs);
      return;
    }
    if (_isRapidSieve) {
      final mode = RapidSieveMode.values
          .where((mode) => mode.label == inputs['rapidSieveMode']?.raw)
          .firstOrNull;
      if (mode == null) {
        _restoreWarnings.add('请核对历史记录的满水壶重来源。');
      } else {
        _rapidSieveMode = mode;
      }
      for (final entry in _visibleInputs) {
        _restoreEntry(entry, inputs[entry.spec.id]);
      }
      return;
    }
    if (_isDensityFlask) {
      final mode = inputs['flaskMode']?.raw;
      final restored = DensityFlaskMode.values
          .where((candidate) => candidate.label == mode)
          .firstOrNull;
      if (restored == null) {
        _restoreWarnings.add('请核对历史记录的矿浆密度来源。');
      } else {
        _flaskMode = restored;
      }
      for (final entry in _visibleInputs) {
        _restoreEntry(entry, inputs[entry.spec.id]);
      }
      if (inputs['liquidDensity'] case final liquid?) {
        _restoreEntry(_entry('liquidDensity'), liquid);
      }
      return;
    }
    if (_hasProductRows) {
      _restoreProductRows(inputs);
      return;
    }
    if (_isRecovery) {
      final savedBasis = inputs['recoveryBasis']?.raw;
      if (savedBasis == recoveryBasisLabel(RecoveryBasis.originalOre) ||
          (savedBasis == null && inputs.containsKey('originalOreMass'))) {
        _recoveryBasis = RecoveryBasis.originalOre;
      }
      if (savedBasis != null &&
          savedBasis != recoveryBasisLabel(_recoveryBasis)) {
        _restoreWarnings.add('请核对历史记录的回收率分母来源。');
      }
    }
    for (final entry in _inputs) {
      _restoreEntry(entry, inputs[_recordedInputId(entry.spec.id)]);
    }
    if (_hasSharedComponent) {
      _restoreSharedComponent([
        for (final entry in _inputs)
          if (entry.spec.basis == InputBasis.sharedComponent)
            inputs[_recordedInputId(entry.spec.id)],
      ]);
    }
  }

  bool _restoreEntry(
    CalculatorEntry entry,
    RecordedInput? input, {
    String? label,
    String? basisOverride,
    bool? allowGradeUnits,
  }) {
    if (entry.restore(
      input,
      basisOverride: basisOverride,
      allowGradeUnits: allowGradeUnits,
    )) {
      return true;
    }
    _restoreWarnings.add('请核对并补填${label ?? entry.spec.label}。');
    return false;
  }

  List<int> _rowIndexes(Map<String, RecordedInput> inputs, RegExp pattern) {
    final indexes = {
      for (final key in inputs.keys)
        if (pattern.firstMatch(key) case final match?)
          int.parse(match.group(1)!),
    };
    return indexes.toList()..sort();
  }

  void _restoreSharedComponent(Iterable<RecordedInput?> grades) {
    final bases = {
      for (final basis in grades.map((grade) => grade?.basis ?? ''))
        basis.trim(): basis,
    };
    if (bases.length == 1) {
      _sharedComponent.text = bases.keys.single.isEmpty
          ? ''
          : bases.values.single;
    } else {
      _restoreWarnings.add('历史记录中的目标组分不一致，请核对后填写。');
    }
  }

  void _restoreProductRows(Map<String, RecordedInput> inputs) {
    final indexes = _rowIndexes(inputs, _productRowPattern);
    if (indexes.isEmpty) {
      _restoreWarnings.add('历史记录缺少产品行，请重新录入。');
      return;
    }
    for (final row in _products) {
      row.dispose();
    }
    _products.clear();
    _nextProductId = 1;
    final grades = <RecordedInput?>[];
    for (final (position, index) in indexes.indexed) {
      _addProduct();
      final row = _products.last;
      final grade = inputs['productGrade$index'];
      _restoreEntry(row.mass, inputs['productMass$index']);
      _restoreEntry(row.grade, grade);
      grades.add(grade);
      if (_isProductRecovery) {
        final selected = inputs['selectedProduct$index']?.raw;
        row.selected = selected == '是';
        if (selected != '是' && selected != '否') {
          _restoreWarnings.add('请核对产品 ${position + 1} 是否计入分子。');
        }
      }
    }
    _restoreSharedComponent(grades);
  }

  void _restoreSieveRows(Map<String, RecordedInput> inputs) {
    final indexes = _rowIndexes(inputs, _sieveRowPattern);
    if (indexes.isEmpty) {
      _restoreWarnings.add('历史记录缺少筛分行，请重新录入。');
      return;
    }
    for (final (position, index) in indexes.indexed) {
      final row = _addSieve();
      final displayIndex = position + 1;
      final savedMesh = inputs['mesh$index'];
      final effective = inputs['effectiveAperture$index'];
      if (savedMesh != null &&
          _restoreMesh(
            row.mesh,
            savedMesh,
            inputs['apertureOverride$index'],
            effective,
          )) {
        row.type = SieveInputType.mesh;
      } else {
        if (savedMesh != null) {
          _restoreWarnings.add('请核对筛分第 $displayIndex 行的历史目数和筛孔。');
        }
        _restoreEntry(
          row.aperture,
          inputs['aperture$index'] ?? effective,
          label: '筛孔尺寸 $displayIndex',
        );
      }
      _restoreEntry(
        row.passing,
        inputs['passing$index'],
        label: '累计筛下率 $displayIndex',
      );
    }
  }

  bool _restoreMesh(
    SieveMeshEntry entry,
    RecordedInput? savedMesh,
    RecordedInput? override,
    RecordedInput? effective,
  ) {
    final mesh = int.tryParse(savedMesh?.raw.trim() ?? '');
    if (mesh == null || !entry.options.contains(mesh)) return false;
    entry.select(mesh);
    if (isReferenceSieveMesh(mesh)) {
      entry.apertureOverride.number.clear();
      final measured =
          override ?? (effective?.basis == '手动填写' ? effective : null);
      if (measured != null && !entry.apertureOverride.restore(measured)) {
        return false;
      }
    }
    return true;
  }

  void _restoreConversion(
    String formulaId,
    Map<String, RecordedInput> inputs,
    String? fallbackTarget,
  ) {
    final source = inputs['source'] ?? inputs['mass'];
    final target = inputs['targetUnit']?.raw ?? fallbackTarget;
    final mode = inputs['conversionMode']?.raw;
    final mesh = inputs['sourceMesh'];
    _particleMode = switch (mode) {
      '目数转尺寸' => ParticleConversionMode.meshToSize,
      '尺寸查目数' => ParticleConversionMode.sizeToMesh,
      _ when target == '目' => ParticleConversionMode.sizeToMesh,
      _ when mesh != null && source == null =>
        ParticleConversionMode.meshToSize,
      _ => ParticleConversionMode.dimensions,
    };
    final savedKind = inputs['conversionKind']?.raw;
    final knownKind = QuantityKind.values
        .where((kind) => kind.label == savedKind || kind.name == savedKind)
        .firstOrNull;
    final candidates = [
      for (final kind in QuantityKind.values)
        if (_matchesUnit(kind, source?.unit) && _matchesUnit(kind, target))
          kind,
    ];
    final kind =
        knownKind ??
        (formulaId == 'unit.mass' ? QuantityKind.mass : null) ??
        (_particleMode != ParticleConversionMode.dimensions ||
                mode == ParticleConversionMode.dimensions.label
            ? QuantityKind.particleSize
            : (source != null || target != null) && candidates.length == 1
            ? candidates.single
            : null);
    if (kind == null) {
      _conversionKind = null;
      _targetUnit = null;
      _pendingConversion = (
        kinds: candidates.isEmpty ? QuantityKind.values : candidates,
        source: source,
        target: target,
      );
      _restoreWarnings.add('无法从历史记录确定换算类别。请根据原始单位选择换算类别。');
      return;
    }
    _restoreConversionUnits(kind, source, target);
    if (_particleMode != ParticleConversionMode.dimensions && mesh != null) {
      final entry = _particleMode == ParticleConversionMode.meshToSize
          ? _conversionMesh
          : _knownReference;
      final restored = _restoreMesh(
        entry,
        mesh,
        inputs['sourceApertureOverride'],
        inputs['sourceEffectiveAperture'],
      );
      if (_particleMode == ParticleConversionMode.sizeToMesh) {
        _usesKnownReference = restored;
      }
      if (!restored) {
        _restoreWarnings.add('历史筛网目数或实测筛孔需要核对。');
        if (_particleMode == ParticleConversionMode.meshToSize) {
          _particleMode = ParticleConversionMode.dimensions;
        }
      }
    } else if (_particleMode == ParticleConversionMode.meshToSize) {
      _particleMode = ParticleConversionMode.dimensions;
      _restoreWarnings.add('历史记录缺少筛网目数，请重新选择录入方式。');
    }
  }

  bool _matchesUnit(QuantityKind kind, String? symbol) =>
      symbol == null ||
      calculatorUnits(
        kind,
        includeGradeGramsPerTonne: kind == QuantityKind.massFraction,
      ).any((unit) => unit.symbol == symbol);

  void _restoreConversionUnits(
    QuantityKind kind,
    RecordedInput? source,
    String? target,
  ) {
    _conversionKind = kind;
    final units = calculatorUnits(
      kind,
      includeGradeGramsPerTonne: kind == QuantityKind.massFraction,
    );
    _conversionSource.unit = units.first;
    if (_particleMode != ParticleConversionMode.meshToSize &&
        !_conversionSource.restore(
          source,
          kind: kind,
          allowGradeUnits: kind == QuantityKind.massFraction,
        )) {
      _restoreWarnings.add('请核对并补填原数值和原单位。');
    }
    _targetUnit = _particleMode == ParticleConversionMode.sizeToMesh
        ? units.last
        : units.where((unit) => unit.symbol == target).firstOrNull;
    if (_targetUnit == null &&
        _particleMode != ParticleConversionMode.sizeToMesh) {
      _restoreWarnings.add('请核对并选择目标单位。');
    }
  }

  void _selectConversionKind(QuantityKind kind) {
    final pending = _pendingConversion;
    if (pending != null) {
      _pendingConversion = null;
      _restoreWarnings.clear();
      _restoreConversionUnits(kind, pending.source, pending.target);
      return;
    }
    _conversionKind = kind;
    final units = calculatorUnits(
      kind,
      includeGradeGramsPerTonne: kind == QuantityKind.massFraction,
    );
    _conversionSource.unit = units.first;
    _targetUnit = units.last;
  }
}
