part of 'calculator_page.dart';

extension _CalculatorFormBackup on _CalculatorPageState {
  _ClearedFormBackup _captureFormBackup() => _ClearedFormBackup(
    inputs: {
      for (final entry in _inputs)
        entry.spec.id: (
          raw: entry.number.text,
          unit: entry.unit,
          basis: entry.basisText?.text ?? '',
        ),
    },
    sharedComponent: _sharedComponent.text,
    memo: _memo.text,
    recoveryBasis: _recoveryBasis,
    flaskMode: _flaskMode,
    solveTarget: _solveTarget,
    sieves: [
      for (final row in _sieves)
        (
          type: row.type,
          apertureRaw: row.aperture.number.text,
          apertureUnit: row.aperture.unit,
          passingRaw: row.passing.number.text,
          passingUnit: row.passing.unit,
          mesh: row.mesh.mesh,
          overrideRaw: row.mesh.apertureOverride.number.text,
          overrideUnit: row.mesh.apertureOverride.unit,
        ),
    ],
    products: [
      for (final row in _products)
        (
          massRaw: row.mass.number.text,
          massUnit: row.mass.unit,
          gradeRaw: row.grade.number.text,
          gradeUnit: row.grade.unit,
          selected: row.selected,
        ),
    ],
    labAlternateMode: _lab.alternateMode,
    labRatio: _lab.ratio.text,
    labComponents: [
      for (final comp in _lab.components)
        (id: comp.id, name: comp.name.text, isImpurity: comp.isImpurity),
    ],
    labStreams: [
      for (final row in _lab.streams)
        (
          massRaw: row.mass.number.text,
          massUnit: row.mass.unit,
          fractionRaw: row.concentration.number.text,
          fractionUnit: row.concentration.unit,
        ),
    ],
    labProducts: [
      for (final row in _lab.products)
        (
          name: row.name.text,
          massRaw: row.mass.number.text,
          massUnit: row.mass.unit,
          role: row.role,
          grades: {
            for (final entry in row.grades.entries)
              entry.key: (raw: entry.value.number.text, unit: entry.value.unit),
          },
        ),
    ],
    labStages: [
      for (final row in _lab.stages)
        (
          name: row.name.text,
          volumeRaw: row.volume.number.text,
          volumeUnit: row.volume.unit,
        ),
    ],
    resultOverrides: {
      for (final entry in _resultOverrides.entries) entry.key: entry.value.unit,
    },
    restoreWarnings: [..._restoreWarnings],
    saved: _saved,
    savedRecordId: _savedRecordId,
    optionalExpanded: _optionalInputController.isExpanded,
    componentExpanded: _componentInputController.isExpanded,
  );

  void _restoreFormBackup(_ClearedFormBackup backup) {
    final previousSieves = _sieves.toList();
    final previousProducts = _products.toList();
    _countTimer?.cancel();
    _pendingCountIdentity = null;
    for (final entry in _inputs) {
      final saved = backup.inputs[entry.spec.id];
      if (saved != null) {
        entry.number.text = saved.raw;
        entry.unit = saved.unit;
        entry.basisText?.text = saved.basis;
      }
    }
    _sharedComponent.text = backup.sharedComponent;
    _memo.text = backup.memo;
    _recoveryBasis = backup.recoveryBasis;
    _flaskMode = backup.flaskMode;
    _solveTarget = backup.solveTarget;
    _sieves.clear();
    _products.clear();
    _nextSieveId = 1;
    _nextProductId = 1;
    for (final saved in backup.sieves) {
      final row = _addSieve();
      row.type = saved.type;
      row.aperture.number.text = saved.apertureRaw;
      row.aperture.unit = saved.apertureUnit;
      row.passing.number.text = saved.passingRaw;
      row.passing.unit = saved.passingUnit;
      row.mesh.select(saved.mesh);
      row.mesh.apertureOverride.number.text = saved.overrideRaw;
      row.mesh.apertureOverride.unit = saved.overrideUnit;
    }
    for (final saved in backup.products) {
      _addProduct();
      final row = _products.last;
      row.mass.number.text = saved.massRaw;
      row.mass.unit = saved.massUnit;
      row.grade.number.text = saved.gradeRaw;
      row.grade.unit = saved.gradeUnit;
      row.selected = saved.selected;
    }
    _lab.reset();
    _lab.alternateMode = backup.labAlternateMode;
    _lab.ratio.text = backup.labRatio;
    for (final saved in backup.labComponents) {
      _lab.addComponent(
        id: saved.id,
        name: saved.name,
        isImpurity: saved.isImpurity,
      );
    }
    for (final saved in backup.labStreams) {
      final row = _lab.addStream();
      row.mass.number.text = saved.massRaw;
      row.mass.unit = saved.massUnit;
      row.concentration.number.text = saved.fractionRaw;
      row.concentration.unit = saved.fractionUnit;
    }
    for (final saved in backup.labProducts) {
      final row = _lab.addProduct(role: saved.role);
      row.name.text = saved.name;
      row.mass.number.text = saved.massRaw;
      row.mass.unit = saved.massUnit;
      for (final entry in saved.grades.entries) {
        final grade = row.ensureGrade(entry.key);
        grade.number.text = entry.value.raw;
        grade.unit = entry.value.unit;
      }
    }
    for (final saved in backup.labStages) {
      final row = _lab.addStage();
      row.name.text = saved.name;
      row.volume.number.text = saved.volumeRaw;
      row.volume.unit = saved.volumeUnit;
    }
    _restoreWarnings
      ..clear()
      ..addAll(backup.restoreWarnings);
    _resultOverrides.clear();
    _runLiveEvaluation(recordUsage: false);
    if (_calculated != null) {
      for (final entry in backup.resultOverrides.entries) {
        final original = _calculated!.measurements[entry.key];
        if (original != null && entry.value != original.unit) {
          try {
            _resultOverrides[entry.key] = original.inUnit(entry.value);
          } on UnitException {
            // Keep original unit if conversion is out of range.
          }
        }
      }
    }
    _saved = backup.saved;
    _savedRecordId = backup.savedRecordId;
    if (backup.optionalExpanded) {
      _optionalInputController.expand();
    } else {
      _optionalInputController.collapse();
    }
    if (backup.componentExpanded) {
      _componentInputController.expand();
    } else {
      _componentInputController.collapse();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in previousSieves) {
        row.dispose();
      }
      for (final row in previousProducts) {
        row.dispose();
      }
    });
  }
}

final class _ClearedFormBackup {
  const _ClearedFormBackup({
    required this.inputs,
    required this.sharedComponent,
    required this.memo,
    required this.recoveryBasis,
    required this.flaskMode,
    required this.solveTarget,
    required this.sieves,
    required this.products,
    required this.labAlternateMode,
    required this.labRatio,
    required this.labComponents,
    required this.labStreams,
    required this.labProducts,
    required this.labStages,
    required this.resultOverrides,
    required this.restoreWarnings,
    required this.saved,
    required this.savedRecordId,
    required this.optionalExpanded,
    required this.componentExpanded,
  });

  final Map<String, ({String raw, MiningUnit unit, String basis})> inputs;
  final String sharedComponent;
  final String memo;
  final RecoveryBasis recoveryBasis;
  final DensityFlaskMode flaskMode;
  final YieldGradeRecoveryTarget solveTarget;
  final List<
    ({
      SieveInputType type,
      String apertureRaw,
      MiningUnit apertureUnit,
      String passingRaw,
      MiningUnit passingUnit,
      int mesh,
      String overrideRaw,
      MiningUnit overrideUnit,
    })
  >
  sieves;
  final List<
    ({
      String massRaw,
      MiningUnit massUnit,
      String gradeRaw,
      MiningUnit gradeUnit,
      bool selected,
    })
  >
  products;
  final bool labAlternateMode;
  final String labRatio;
  final List<({String id, String name, bool isImpurity})> labComponents;
  final List<
    ({
      String massRaw,
      MiningUnit massUnit,
      String fractionRaw,
      MiningUnit fractionUnit,
    })
  >
  labStreams;
  final List<
    ({
      String name,
      String massRaw,
      MiningUnit massUnit,
      BatchProductRole role,
      Map<String, ({String raw, MiningUnit unit})> grades,
    })
  >
  labProducts;
  final List<({String name, String volumeRaw, MiningUnit volumeUnit})>
  labStages;
  final Map<String, MiningUnit> resultOverrides;
  final List<String> restoreWarnings;
  final bool saved;
  final int? savedRecordId;
  final bool optionalExpanded;
  final bool componentExpanded;
}
