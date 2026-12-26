part of 'calculator_page.dart';

typedef _Calculated = ({
  List<String> steps,
  CalculationSnapshot snapshot,
  Map<String, Measurement> measurements,
  List<({double value, String unit})> stepQuantities,
  BatchBalanceReport? batchReport,
});
final _productParameter = RegExp(r'^products\.([0-9]+)\.(mass|grade)$');

final class _Evaluation {
  const _Evaluation(
    this.formula, {
    this.primaryMesh,
    this.additionalMesh,
    this.preparationSteps = const [],
    this.batchReport,
  });

  final FormulaResult formula;
  final int? primaryMesh;
  final int? additionalMesh;
  final List<String> preparationSteps;
  final BatchBalanceReport? batchReport;
}

extension _CalculatorEvaluation on _CalculatorPageState {
  _Evaluation _evaluate(Map<String, RecordedInput> inputs) =>
      switch (_calculator.type) {
        CalculatorType.formula => _Evaluation(
          _calculator.evaluate!(_readFixedInputs(inputs)),
        ),
        CalculatorType.recovery => _calculateRecovery(inputs),
        CalculatorType.productRecovery ||
        CalculatorType.weightedGrade => _calculateProducts(inputs),
        CalculatorType.threeGrade => _calculateThreeGrade(inputs),
        CalculatorType.yieldGradeRecovery => _calculateYieldGradeRecovery(
          inputs,
        ),
        CalculatorType.dosageFromVolume => _calculateDosageFromVolume(inputs),
        CalculatorType.d80 => _calculateDx(inputs),
        CalculatorType.rapidSieve => _calculateRapidSieve(inputs),
        CalculatorType.densityFlask => _calculateDensityFlask(inputs),
        CalculatorType.slurry => _calculateSlurry(inputs),
        CalculatorType.batchBalance => _calculateBatch(inputs),
        CalculatorType.conversion => _calculateConversion(inputs),
      };

  /// Validates every nonempty, currently visible single field without invoking
  /// cross-field formulas. Invalid values therefore take priority over missing
  /// fields and cannot be masked by an earlier formula exception.
  void _validateFilledInputs() {
    if (_isConversion) {
      _validateConversionInputs();
      return;
    }
    for (final entry in _visibleInputs) {
      _validateEntry(entry);
    }
    if (_isSlurry) {
      if (_hasPhaseDensities) {
        _validateEntry(_entry('solidDensity'));
        _validateEntry(_entry('liquidDensity'));
      }
      if (_usesRatio && _lab.ratio.text.trim().isNotEmpty) {
        _readRatio(null);
      }
    }
    if (_isDensityFlask) {
      _validateEntry(_entry('liquidDensity'));
    }
    if (_isThreeGrade) {
      _validateEntry(_entry('feedYieldToOriginal'));
    }
    if (_isBatchBalance) {
      _validateEntry(_entry('uniformTare'));
      for (final (index, row) in _lab.products.indexed) {
        _validateEntry(
          row.mass,
          label: '产品 ${index + 1} ${_hasTare ? '毛重' : '干质量'}',
        );
        for (final comp in _lab.components) {
          _validateEntry(
            row.ensureGrade(comp.id),
            label: '产品 ${index + 1} ${comp.displayName} 品位',
          );
        }
      }
    }
    if (_hasProductRows) {
      for (final (index, row) in _products.indexed) {
        _validateEntry(row.mass, label: '产品 ${index + 1} 干质量');
        _validateEntry(row.grade, label: '产品 ${index + 1} 品位');
      }
    }
    if (_isDx) {
      for (final (position, row) in _sieves.indexed) {
        final index = position + 1;
        if (row.type == SieveInputType.mesh) {
          _validateSieveMesh(row.mesh, index: index);
        } else {
          _validateEntry(row.aperture, label: '筛孔尺寸 $index');
        }
        _validateEntry(row.passing, label: '累计筛下率 $index');
      }
    }
    if (_isDosageFromVolume) {
      for (final (index, row) in _lab.stages.indexed) {
        final label = _lab.stages.length == 1 && row.name.text.trim().isEmpty
            ? '药剂溶液体积'
            : '第 ${index + 1} 段溶液体积';
        _validateEntry(row.volume, label: label);
      }
    }
    if (_isSlurryMixing) {
      for (final (index, row) in _lab.streams.indexed) {
        _validateEntry(row.mass, label: '第 ${index + 1} 股干固体质量');
        _validateEntry(row.concentration, label: '第 ${index + 1} 股固体质量分数');
      }
    }
  }

  void _validateConversionInputs() {
    if (_conversionKind == null) return;
    if (_isParticleConversion &&
        _particleMode == ParticleConversionMode.meshToSize) {
      _validateSieveMesh(_conversionMesh);
      return;
    }
    _validateEntry(
      _conversionSource,
      label: _particleMode == ParticleConversionMode.sizeToMesh
          ? '实测筛孔尺寸'
          : null,
    );
    if (_isParticleConversion &&
        _particleMode == ParticleConversionMode.sizeToMesh &&
        _usesKnownReference) {
      _validateSieveMesh(_knownReference);
    }
  }

  void _validateEntry(CalculatorEntry entry, {String? label}) {
    entry.validateIfFilled(label: label);
  }

  void _validateSieveMesh(SieveMeshEntry mesh, {int? index}) {
    if (!isReferenceSieveMesh(mesh.mesh)) return;
    final label = index == null ? '实测筛孔尺寸' : '第 $index 行实测筛孔';
    final measurement = mesh.apertureOverride.validateIfFilled(label: label);
    if (measurement != null && measurement.value == 0) {
      throw CalculatorInputException('$label：筛孔尺寸必须大于零。');
    }
  }

  FormulaInputs _readFixedInputs(Map<String, RecordedInput> inputs) => {
    for (final entry in _inputs)
      entry.spec.id: entry.read(
        inputs,
        id: _recordedInputId(entry.spec.id),
        label: _inputLabel(entry.spec.id),
        sharedComponent: _sharedComponent.text,
      ),
  };

  _Evaluation _calculateDensityFlask(Map<String, RecordedInput> inputs) {
    inputs['flaskMode'] = (raw: _flaskMode.label, unit: '', basis: '');
    final values = {
      for (final entry in _visibleInputs) entry.spec.id: entry.read(inputs),
    };
    final liquid = _entry('liquidDensity');
    final liquidDensity = liquid.number.text.trim().isEmpty
        ? null
        : liquid.read(inputs);
    if (liquidDensity == null && liquid.hasInput) {
      inputs['liquidDensity'] = (
        raw: liquid.number.text,
        unit: liquid.unit.symbol,
        basis: '',
      );
    }
    final solid = values['solidDensity']!;
    return _Evaluation(switch (_flaskMode) {
      DensityFlaskMode.weighing => calculateSlurryDensityFlask(
        solidDensity: solid,
        flaskVolume: values['flaskVolume']!,
        emptyFlaskMass: values['emptyFlaskMass']!,
        filledFlaskMass: values['filledFlaskMass']!,
        liquidDensity: liquidDensity,
      ),
      DensityFlaskMode.measuredDensity => calculateFlaskSolidsFromDensity(
        solidDensity: solid,
        slurryDensity: values['slurryDensity']!,
        liquidDensity: liquidDensity,
      ),
    });
  }

  _Evaluation _calculateRapidSieve(Map<String, RecordedInput> inputs) {
    inputs['rapidSieveMode'] = _textInput(_rapidSieveMode.label);
    final values = {
      for (final entry in _visibleInputs) entry.spec.id: entry.read(inputs),
    };
    final before = values['beforeScreeningMass']!;
    final retained = values['retainedFilledMass']!;
    return _Evaluation(switch (_rapidSieveMode) {
      RapidSieveMode.measured => calculateRapidSieveFineness(
        waterFilledMass: values['waterFilledMass']!,
        beforeScreeningMass: before,
        retainedFilledMass: retained,
      ),
      RapidSieveMode.fromVolume => calculateRapidSieveFinenessFromVolume(
        flaskVolume: values['flaskVolume']!,
        emptyFlaskMass: values['emptyFlaskMass']!,
        beforeScreeningMass: before,
        retainedFilledMass: retained,
      ),
    });
  }

  _Evaluation _calculateRecovery(Map<String, RecordedInput> inputs) {
    inputs['recoveryBasis'] = (
      raw: recoveryBasisLabel(_recoveryBasis),
      unit: '',
      basis: '',
    );
    final values = _readFixedInputs(inputs);
    return _Evaluation(
      calculateMetalRecovery(
        feedMass: values['feedMass']!,
        feedGrade: values['feedGrade']!,
        productMass: values['productMass']!,
        productGrade: values['productGrade']!,
        basis: _recoveryBasis,
      ),
    );
  }

  _Evaluation _calculateProducts(Map<String, RecordedInput> inputs) {
    final products = <ProductSample>[];
    final selected = <int>{};
    for (final (i, row) in _products.indexed) {
      final index = i + 1;
      products.add((
        mass: row.mass.read(
          inputs,
          id: 'productMass$index',
          label: '产品 $index 干质量',
        ),
        grade: row.grade.read(
          inputs,
          id: 'productGrade$index',
          label: '产品 $index 品位',
          sharedComponent: _sharedComponent.text,
        ),
      ));
      if (_isProductRecovery) {
        if (row.selected) selected.add(i);
        inputs['selectedProduct$index'] = (
          raw: row.selected ? '是' : '否',
          unit: '',
          basis: '',
        );
      }
    }
    return _Evaluation(
      _isProductRecovery
          ? calculateProductRecovery(
              products: products,
              selectedIndices: selected,
            )
          : calculateWeightedGrade(products: products),
    );
  }

  _Evaluation _calculateDx(Map<String, RecordedInput> inputs) {
    final target = _entry('targetPassing').read(inputs);
    final points = <({Measurement aperture, Measurement passing})>[];
    final overrides = <SieveOverride>[];
    final steps = <String>[];
    for (final (position, row) in _sieves.indexed) {
      final index = position + 1;
      final Measurement aperture;
      if (row.type == SieveInputType.mesh) {
        final reading = row.mesh.read(inputs, index: index);
        aperture = reading.aperture;
        if (isReferenceSieveMesh(row.mesh.mesh)) {
          overrides.add((mesh: row.mesh.mesh, aperture: aperture));
        }
        steps.add(
          '第 $index 行：${row.mesh.mesh} 目采用筛孔尺寸 '
          '${aperture.value} ${aperture.unit.symbol}（${reading.source}）。',
        );
      } else {
        aperture = row.aperture.read(
          inputs,
          id: 'aperture$index',
          label: '筛孔尺寸 $index',
        );
      }
      points.add((
        aperture: aperture,
        passing: row.passing.read(
          inputs,
          id: 'passing$index',
          label: '累计筛下率 $index',
        ),
      ));
    }
    final formula = calculateParticleSizeDx(
      points: points,
      targetPassing: target,
    );
    final mesh = sieveMeshForAperture(formula.value, overrides: overrides);
    return _Evaluation(formula, additionalMesh: mesh, preparationSteps: steps);
  }

  _Evaluation _calculateConversion(Map<String, RecordedInput> inputs) {
    final kind = _conversionKind;
    if (kind == null) {
      throw const CalculatorInputException('请先选择换算类别。');
    }
    inputs['conversionKind'] = (raw: kind.label, unit: '', basis: '');
    if (_isParticleConversion) {
      inputs['conversionMode'] = (
        raw: _particleMode.label,
        unit: '',
        basis: '',
      );
      switch (_particleMode) {
        case ParticleConversionMode.meshToSize:
          final reading = _conversionMesh.read(inputs);
          return _convert(
            reading.aperture,
            inputs,
            preparationSteps: [
              '${_conversionMesh.mesh} 目采用筛孔尺寸 '
                  '${reading.aperture.value} ${reading.aperture.unit.symbol}（${reading.source}）。',
            ],
          );
        case ParticleConversionMode.sizeToMesh:
          return _convertSizeToMesh(inputs);
        case ParticleConversionMode.dimensions:
          break;
      }
    }
    return _convert(_conversionSource.read(inputs), inputs);
  }

  _Evaluation _convert(
    Measurement source,
    Map<String, RecordedInput> inputs, {
    List<String> preparationSteps = const [],
  }) {
    final targetUnit = _targetUnit;
    if (targetUnit == null) {
      throw const CalculatorInputException('请先选择目标单位。');
    }
    inputs['targetUnit'] = (raw: targetUnit.symbol, unit: '', basis: '');
    final value = source.inUnit(targetUnit);
    return _Evaluation(
      FormulaResult(
        formulaId: _calculator.id,
        formulaVersion: '1',
        value: value,
        steps: [
          '在${source.unit.kind.label}内，将 ${source.unit.symbol} 换算为 ${targetUnit.symbol}。',
          '${source.value} ${source.unit.symbol} = ${value.value} ${value.unit.symbol}。',
        ],
      ),
      preparationSteps: preparationSteps,
    );
  }

  _Evaluation _convertSizeToMesh(Map<String, RecordedInput> inputs) {
    final source = _conversionSource.read(inputs);
    final known = _usesKnownReference ? _knownReference.read(inputs) : null;
    final override = known?.override;
    final mesh = sieveMeshForAperture(source, overrides: [?override]);
    if (mesh == null) {
      throw const CalculatorInputException('此筛孔尺寸没有唯一对应的目数，请核对筛孔尺寸和参考筛网。');
    }
    inputs['targetUnit'] = (raw: '目', unit: '', basis: '');
    final aperture = source.inUnit(MiningUnit.micrometre);
    return _Evaluation(
      FormulaResult(
        formulaId: _calculator.id,
        formulaVersion: '1',
        value: aperture,
        steps: [
          if (known != null)
            '${_knownReference.mesh} 目采用筛孔尺寸 '
                '${known.aperture.value} ${known.aperture.unit.symbol}（${known.source}）。',
          '将筛孔尺寸统一为 μm，再查找与实际筛孔精确对应的目数。',
          '筛孔尺寸 ${aperture.value} μm 对应 $mesh 目。',
        ],
      ),
      primaryMesh: mesh,
    );
  }

  _Calculated _makeCalculated(
    _Evaluation evaluation,
    Map<String, RecordedInput> inputs,
    DateTime calculatedAt,
  ) {
    final result = evaluation.formula;
    final primaryMesh = evaluation.primaryMesh;
    final additionalMesh = evaluation.additionalMesh;
    final primaryKey = _isRecovery ? 'value' : result.resultLabel;
    final measurements = {
      (primaryMesh == null ? primaryKey : '筛孔尺寸'): result.value,
      ...result.additionalValues,
    };
    return (
      steps: [...evaluation.preparationSteps, ...result.steps],
      measurements: measurements,
      stepQuantities: result.stepQuantities,
      batchReport: evaluation.batchReport,
      snapshot: CalculationSnapshot(
        formulaId: result.formulaId,
        formulaVersion: result.formulaVersion,
        calculatedAt: calculatedAt,
        inputs: inputs,
        results: {
          if (primaryMesh != null) primaryKey: _recordMesh(primaryMesh),
          for (final entry in measurements.entries)
            entry.key: _recordMeasurement(entry.value),
          ...result.additionalScalars,
          if (additionalMesh != null) '对应目数': _recordMesh(additionalMesh),
        },
        notes: result.notes,
        metadataJson: evaluation.batchReport == null
            ? null
            : encodeBatchBalanceMetadata(evaluation.batchReport!),
      ),
    );
  }

  String _formulaMessage(FormulaException error) {
    final labMessage = _labFormulaMessage(error);
    if (labMessage != null) return labMessage;
    final parameter = error.parameter;
    final product = _productParameter.firstMatch(parameter);
    final label = product == null
        ? _inputLabel(parameter)
        : '产品 ${int.parse(product.group(1)!) + 1}${product.group(2) == 'mass' ? '干质量' : '品位'}';
    final feed = _originalOre ? '干原矿' : '干给矿';
    return switch (error.code) {
      FormulaError.invalidBasis
          when _hasSharedComponent &&
              _sharedComponent.text.trim().isEmpty &&
              (product?.group(2) == 'grade' ||
                  _inputs.any(
                    (entry) =>
                        entry.spec.id == parameter &&
                        entry.spec.basis == InputBasis.sharedComponent,
                  )) =>
        '请填写目标组分标签，例如 Cu。',
      FormulaError.invalidBasis => '$label的基准或目标组分无效。',
      FormulaError.zeroFeed => '$label 必须大于零。',
      FormulaError.productExceedsFeed => '$label 不得大于$feed质量。',
      FormulaError.zeroDenominator when parameter == 'slurryMass' =>
        '干固体质量和液体质量之和必须大于零。',
      FormulaError.zeroDenominator when parameter == 'concentrateGrade' =>
        '精矿品位和尾矿品位必须不同。',
      FormulaError.zeroDenominator when parameter == 'products' =>
        _isProductRecovery ? '全部产品中的目标组分总质量必须大于零。' : '干产品总质量必须大于零。',
      FormulaError.zeroDenominator => '$label 为分母，必须大于零。',
      FormulaError.nonPositiveValue when parameter == 'aperture' =>
        '筛孔尺寸必须大于零。',
      FormulaError.nonPositiveValue => '$label 必须大于零。',
      FormulaError.solidsExceedSlurry => '固体质量浓度不得大于矿浆密度。',
      FormulaError.componentExceedsSample => '目标组分质量不得大于干样质量。',
      FormulaError.componentExceedsFeed => '产品中的目标组分质量不得大于$feed中的目标组分质量。',
      FormulaError.gangueExceedsFeed =>
        '物料衡算无法闭合。产品中的非目标组分质量不得大于$feed中的非目标组分质量。',
      FormulaError.emptyProducts => '请至少录入一行产品数据。',
      FormulaError.invalidProductSelection => '请勾选至少一个计入分子的产品。',
      FormulaError.invalidGradeOrder => '给矿品位须介于精矿与尾矿品位之间（含端点）。',
      FormulaError.tareExceedsGross => '皮重不得大于毛重。',
      FormulaError.emptySieveData => '请至少录入一行筛分数据。',
      FormulaError.duplicateAperture => '筛孔尺寸重复，换算到同一单位后也必须互不相同。',
      FormulaError.nonMonotonicPassing => '累计筛下率不能随筛孔尺寸增大而降低。',
      FormulaError.d80OutOfRange => '需要恰好 80% 的实测点，或一对跨越 80% 的筛下率。',
      FormulaError.invalidTargetPassing => '目标累计筛下率须大于 0% 且小于 100%。',
      FormulaError.targetPassingOutOfRange => '需要恰好等于目标筛下率的实测点，或一对跨越该目标的筛下率。',
      FormulaError.solidNotDenserThanLiquid => '矿石真密度必须大于液体密度。',
      FormulaError.slurryDensityOutOfRange => '实测矿浆密度须介于液体密度与矿石真密度之间（含端点）。',
      FormulaError.unknownSieveMesh => '请选择对应表中的筛网目数。',
      FormulaError.fixedSieveAperture => '只有 600 目和 800 目的参考筛孔可填写实测尺寸。',
      FormulaError.belowWaterReference =>
        parameter == 'beforeScreeningMass'
            ? '筛前矿浆＋壶总重必须大于满水壶重。'
            : '筛上补水＋壶总重不得小于满水壶重。',
    };
  }
}

RecordedResult _recordMeasurement(Measurement value) =>
    (value: value.value, unit: value.unit.symbol, basis: value.basis);

RecordedResult _recordMesh(int mesh) =>
    (value: mesh.toDouble(), unit: '目', basis: '');
