import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../app/providers.dart';
import '../application/batch_balance_snapshot.dart';
import '../application/record_repository.dart';
import 'batch_balance_table.dart';
import 'batch_export_dialog.dart';
import 'calculator_actions.dart';
import 'calculator_catalog.dart';
import 'calculator_form_input.dart';
import 'calculator_guides.dart';
import 'calculator_particle_input.dart';
import 'calculator_product_input.dart';
import 'mining_widgets.dart';
import 'result_format.dart';
import 'tool_favorite_button.dart';

export 'calculator_actions.dart';

part 'calculator_evaluation.dart';
part 'calculator_restore.dart';
part 'calculator_form_backup.dart';
part 'calculator_standard_form.dart';
part 'calculator_optional_section.dart';
part 'calculator_result_panel.dart';
part 'calculator_special_inputs.dart';
part 'calculator_lab_rows.dart';
part 'calculator_slurry_modes.dart';
part 'calculator_batch_balance.dart';
part 'calculator_p1_inputs.dart';

class CalculatorPage extends ConsumerStatefulWidget {
  const CalculatorPage(
    this.calculator, {
    super.key,
    this.initialSnapshot,
    this.isTabRoot = false,
    this.keyboardOpen = false,
    this.onSaved,
    this.onViewHistory,
    this.onOpenGeneralCalculator,
  });

  final Calculator calculator;
  final CalculationSnapshot? initialSnapshot;
  final bool isTabRoot;
  final bool keyboardOpen;
  final VoidCallback? onSaved;
  final VoidCallback? onViewHistory;
  final VoidCallback? onOpenGeneralCalculator;

  @override
  ConsumerState<CalculatorPage> createState() => _CalculatorPageState();
}

class _CalculatorPageState extends ConsumerState<CalculatorPage> {
  static const _defaultSieveRowCount = 2;
  static const _defaultTargetPassing = '80';

  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  final _resultAnchor = GlobalKey();
  final _guideController = ExpansibleController();
  final _optionalInputController = ExpansibleController();
  final _componentInputController = ExpansibleController();
  final _sharedComponent = TextEditingController();
  final _memo = TextEditingController();
  final _sieves = <CalculatorSieveRow>[];
  final _products = <CalculatorProductRow>[];
  final _lab = _LabFormState();
  final _restoreWarnings = <String>[];
  final _resultOverrides = <String, Measurement>{};
  ({String identity, Object token})? _lastCounted;
  Timer? _countTimer;
  String? _pendingCountIdentity;
  late final List<CalculatorEntry> _inputs;
  late final CalculatorEntry _conversionSource;
  late final SieveMeshEntry _conversionMesh;
  late final SieveMeshEntry _knownReference;
  QuantityKind? _conversionKind = QuantityKind.mass;
  MiningUnit? _targetUnit = MiningUnit.gram;
  _PendingConversion? _pendingConversion;
  ParticleConversionMode _particleMode = ParticleConversionMode.dimensions;
  RecoveryBasis _recoveryBasis = RecoveryBasis.operationFeed;
  DensityFlaskMode _flaskMode = DensityFlaskMode.weighing;
  RapidSieveMode _rapidSieveMode = RapidSieveMode.measured;
  YieldGradeRecoveryTarget _solveTarget = YieldGradeRecoveryTarget.recovery;
  _Calculated? _calculated;
  String? _error;
  int _nextSieveId = 1;
  int _nextProductId = 1;
  bool _usesKnownReference = false;
  bool _saving = false;
  bool _saved = false;
  int? _savedRecordId;
  bool _updatingMemo = false;
  bool _batchShowTable = false;
  _ClearedFormBackup? _pendingClearBackup;

  Calculator get _calculator => widget.calculator;
  bool get _isGrade => _calculator.id == 'component_grade';
  bool get _isContainedMass => _calculator.id == 'contained_component_mass';
  CalculatorEntry get _gradeName => _inputs.singleWhere(
    (entry) => entry.spec.basis == InputBasis.optionalComponent,
  );
  bool get _isDx => _calculator.type == CalculatorType.d80;
  bool get _isDensityFlask => _calculator.type == CalculatorType.densityFlask;
  bool get _isRapidSieve => _calculator.type == CalculatorType.rapidSieve;
  bool get _isSlurry => _calculator.type == CalculatorType.slurry;
  bool get _isSlurryMixing => _calculator.id == 'slurry_mixing';
  bool get _isBatchBalance => _calculator.type == CalculatorType.batchBalance;
  bool get _isThreeGrade => _calculator.type == CalculatorType.threeGrade;
  bool get _isYieldGradeRecovery =>
      _calculator.type == CalculatorType.yieldGradeRecovery;
  bool get _isDosageFromVolume =>
      _calculator.type == CalculatorType.dosageFromVolume;
  bool get _isConversion => _calculator.type == CalculatorType.conversion;
  bool get _isRecovery => _calculator.type == CalculatorType.recovery;
  bool get _isProductRecovery =>
      _calculator.type == CalculatorType.productRecovery;
  bool get _hasProductRows =>
      _isProductRecovery || _calculator.type == CalculatorType.weightedGrade;
  bool get _hasSharedComponent =>
      _hasProductRows ||
      _calculator.inputs.any(
        (input) => input.basis == InputBasis.sharedComponent,
      );
  bool get _isParticleConversion =>
      _conversionKind == QuantityKind.particleSize;
  bool get _originalOre =>
      _isRecovery && _recoveryBasis == RecoveryBasis.originalOre;
  CalculatorEntry _entry(String id) =>
      _inputs.singleWhere((entry) => entry.spec.id == id);

  List<CalculatorEntry> get _visibleInputs {
    if (_isSlurry) return _slurryInputs;
    if (_isRapidSieve) {
      return [
        if (_rapidSieveMode == RapidSieveMode.measured)
          _entry('waterFilledMass')
        else ...[
          _entry('flaskVolume'),
          _entry('emptyFlaskMass'),
        ],
        _entry('beforeScreeningMass'),
        _entry('retainedFilledMass'),
      ];
    }
    if (_isBatchBalance) return const [];
    if (_isThreeGrade) {
      return [
        _entry('feedGrade'),
        _entry('concentrateGrade'),
        _entry('tailingsGrade'),
      ];
    }
    if (_isYieldGradeRecovery) return _yieldGradeRecoveryInputs;
    if (_isDosageFromVolume) {
      return [_entry('dryOreMass'), _entry('concentration')];
    }
    if (!_isDensityFlask) return _inputs;
    return [
      _entry('solidDensity'),
      if (_flaskMode == DensityFlaskMode.weighing) ...[
        _entry('flaskVolume'),
        _entry('emptyFlaskMass'),
        _entry('filledFlaskMass'),
      ] else
        _entry('slurryDensity'),
    ];
  }

  @override
  void initState() {
    super.initState();
    _inputs = _calculator.inputs.map(CalculatorEntry.new).toList();
    if (_isDx) _entry('targetPassing').number.text = _defaultTargetPassing;
    if (_isConversion) {
      _conversionSource = CalculatorEntry(
        const CalculatorInput(
          'source',
          '原数值',
          MiningUnit.kilogram,
          basis: InputBasis.optional,
        ),
      );
      _conversionMesh = SieveMeshEntry();
      _knownReference = SieveMeshEntry(referencesOnly: true);
    }
    final hasSnapshot =
        widget.initialSnapshot != null &&
        calculatorForId(widget.initialSnapshot!.formulaId)?.id ==
            _calculator.id;
    if (hasSnapshot) {
      final snapshot = widget.initialSnapshot!;
      _restoreInputs(
        snapshot.formulaId,
        _isBatchBalance ? batchInputsForRead(snapshot) : snapshot.inputs,
        fallbackTarget: snapshot.results.values.firstOrNull?.unit,
        formulaVersion: snapshot.formulaVersion,
      );
      if (snapshot.memo case final memo?) {
        _memo.text = memo;
      }
    }
    if (_sieves.isEmpty && _products.isEmpty) _addInitialRows();
    if (((_isGrade || _isContainedMass) &&
            _gradeName.basisText!.text.isNotEmpty) ||
        (_hasSharedComponent && _sharedComponent.text.isNotEmpty)) {
      _componentInputController.expand();
    }
    if ((_isThreeGrade && _entry('feedYieldToOriginal').hasInput) ||
        (_isDensityFlask && _entry('liquidDensity').hasInput) ||
        (_hasPhaseDensities &&
            (_entry('solidDensity').hasInput ||
                _entry('liquidDensity').hasInput))) {
      _optionalInputController.expand();
    }
    if (hasSnapshot) {
      _runLiveEvaluation(recordUsage: false);
    }
  }

  void _addInitialRows() {
    if (_isSlurryMixing && _lab.streams.isEmpty) {
      _lab.addStream();
      _lab.addStream();
    }
    if (_isBatchBalance && _lab.products.isEmpty) {
      if (_lab.components.isEmpty) _lab.addComponent();
      _lab.addProduct();
      _lab.addProduct();
    }
    if (_isDosageFromVolume && _lab.stages.isEmpty) {
      _lab.addStage();
    }
    if (_isDx) {
      for (var index = 0; index < _defaultSieveRowCount; index++) {
        _addSieve();
      }
    }
    if (_hasProductRows) _addProduct();
    if (_isProductRecovery) {
      _products.first.selected = true;
      _addProduct();
    }
  }

  CalculatorSieveRow _addSieve() {
    final row = CalculatorSieveRow(_nextSieveId++);
    _sieves.add(row);
    return row;
  }

  void _addProduct() => _products.add(CalculatorProductRow(_nextProductId++));

  @override
  void dispose() {
    _countTimer?.cancel();
    _guideController.dispose();
    _optionalInputController.dispose();
    _componentInputController.dispose();
    _sharedComponent.dispose();
    _memo.dispose();
    _lab.dispose();
    for (final input in _inputs) {
      input.dispose();
    }
    for (final row in _sieves) {
      row.dispose();
    }
    for (final row in _products) {
      row.dispose();
    }
    if (_isConversion) {
      _conversionSource.dispose();
      _conversionMesh.dispose();
      _knownReference.dispose();
    }
    super.dispose();
  }

  void _edit([VoidCallback? change, bool countImmediately = false]) {
    _pendingClearBackup = null;
    setState(() {
      change?.call();
      _resultOverrides.clear();
      _saved = false;
      _savedRecordId = null;
      _runLiveEvaluation(recordUsage: true, immediateCount: countImmediately);
    });
  }

  void _optionalExpansionChanged(bool expanded) => setState(() {});

  void _setBatchShowTable(bool value) =>
      setState(() => _batchShowTable = value);

  void _removeRow(VoidCallback remove, VoidCallback disposeRow) {
    FocusScope.of(context).unfocus();
    _edit(remove);
    WidgetsBinding.instance.addPostFrameCallback((_) => disposeRow());
  }

  bool get _hasExampleInputs =>
      _inputs.any(
        (entry) => entry.spec.id == 'targetPassing'
            ? entry.number.text != _defaultTargetPassing ||
                  entry.unit != entry.spec.unit
            : entry.hasInput,
      ) ||
      _sharedComponent.text.isNotEmpty ||
      _restoreWarnings.isNotEmpty ||
      switch (_calculator.type) {
        CalculatorType.formula => false,
        CalculatorType.recovery =>
          _recoveryBasis != RecoveryBasis.operationFeed,
        CalculatorType.productRecovery ||
        CalculatorType.weightedGrade => _hasProductInputs,
        CalculatorType.threeGrade => false,
        CalculatorType.yieldGradeRecovery =>
          _solveTarget != YieldGradeRecoveryTarget.recovery,
        CalculatorType.dosageFromVolume => _lab.hasStageInput,
        CalculatorType.d80 =>
          _sieves.length != _defaultSieveRowCount ||
              _sieves.any((row) => row.hasInput),
        CalculatorType.densityFlask => _flaskMode != DensityFlaskMode.weighing,
        CalculatorType.rapidSieve => _rapidSieveMode != RapidSieveMode.measured,
        CalculatorType.slurry => _lab.hasSlurryInput,
        CalculatorType.batchBalance => _lab.hasBatchInput,
        CalculatorType.conversion => _hasConversionInputs,
      };

  bool get _hasProductInputs {
    if (_products.length != (_isProductRecovery ? 2 : 1)) return true;
    for (final (index, row) in _products.indexed) {
      if (row.mass.hasInput ||
          row.grade.hasInput ||
          row.selected != (_isProductRecovery && index == 0)) {
        return true;
      }
    }
    return false;
  }

  bool get _hasConversionInputs =>
      _conversionKind != QuantityKind.mass ||
      _targetUnit != MiningUnit.gram ||
      _particleMode != ParticleConversionMode.dimensions ||
      _usesKnownReference ||
      _conversionSource.hasInput ||
      _conversionMesh.hasInput ||
      _knownReference.hasInput;

  Future<void> _fillExample(Map<String, RecordedInput> example) async {
    FocusScope.of(context).unfocus();
    if (_hasExampleInputs) {
      final overwrite = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('带入算例'),
          content: Text(_isDx ? '带入算例将覆盖当前目标筛下率和筛分行。' : '带入算例将覆盖当前输入。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('保留当前输入'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('覆盖并带入'),
            ),
          ],
        ),
      );
      if (!mounted || overwrite != true || _saving) return;
    }
    _replaceInputs(example: example);
    _guideController.collapse();
    _notify('已带入算例并实时算出结果');
  }

  void _replaceInputs({Map<String, RecordedInput>? example}) {
    FocusScope.of(context).unfocus();
    _pendingClearBackup = null;
    final previousSieves = _sieves.toList();
    final previousProducts = _products.toList();
    _countTimer?.cancel();
    _pendingCountIdentity = null;
    setState(() {
      for (final input in _inputs) {
        input.reset();
      }
      if (_isDx) _entry('targetPassing').number.text = _defaultTargetPassing;
      _sharedComponent.clear();
      _memo.clear();
      _restoreWarnings.clear();
      _resultOverrides.clear();
      _calculated = null;
      _error = null;
      _saved = false;
      _savedRecordId = null;
      _recoveryBasis = RecoveryBasis.operationFeed;
      _flaskMode = DensityFlaskMode.weighing;
      _rapidSieveMode = RapidSieveMode.measured;
      _solveTarget = YieldGradeRecoveryTarget.recovery;
      _sieves.clear();
      _products.clear();
      _nextSieveId = 1;
      _nextProductId = 1;
      _lab.reset();
      if (_isConversion) {
        _conversionKind = QuantityKind.mass;
        _targetUnit = MiningUnit.gram;
        _pendingConversion = null;
        _particleMode = ParticleConversionMode.dimensions;
        _usesKnownReference = false;
        _conversionSource.reset();
        _conversionMesh.reset();
        _knownReference.reset();
      }
      if (example == null) {
        _addInitialRows();
      } else {
        _restoreInputs(_calculator.id, example);
        _runLiveEvaluation(recordUsage: true, immediateCount: true);
      }
    });
    _optionalInputController.collapse();
    _componentInputController.collapse();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in previousSieves) {
        row.dispose();
      }
      for (final row in previousProducts) {
        row.dispose();
      }
    });
  }

  String _recordedInputId(String id) => !_originalOre
      ? id
      : switch (id) {
          'feedMass' => 'originalOreMass',
          'feedGrade' => 'originalOreGrade',
          _ => id,
        };

  void _runLiveEvaluation({
    required bool recordUsage,
    bool immediateCount = false,
  }) {
    final inputs = <String, RecordedInput>{};
    final _Evaluation evaluation;
    try {
      _validateFilledInputs();
      evaluation = _evaluate(inputs);
    } on CalculatorInputException catch (error) {
      _countTimer?.cancel();
      _pendingCountIdentity = null;
      _calculated = null;
      _error = error.incomplete ? null : error.message;
      return;
    } on FormulaException catch (error) {
      _countTimer?.cancel();
      _pendingCountIdentity = null;
      _calculated = null;
      _error = _formulaMessage(error);
      return;
    } on UnitException catch (error) {
      _countTimer?.cancel();
      _pendingCountIdentity = null;
      _calculated = null;
      _error = calculatorUnitMessage(error.code);
      return;
    }

    _error = null;
    if (recordUsage) _restoreWarnings.clear();
    _calculated = _makeCalculated(evaluation, inputs, DateTime.now());
    if (!recordUsage) return;

    final identity = _calculationIdentity(inputs);
    if (_lastCounted?.identity == identity) return;
    _pendingCountIdentity = identity;
    _countTimer?.cancel();
    if (immediateCount) {
      _flushPendingUsageCount();
    } else {
      _countTimer = Timer(
        const Duration(milliseconds: 500),
        _flushPendingUsageCount,
      );
    }
  }

  void _flushPendingUsageCount() {
    _countTimer?.cancel();
    final identity = _pendingCountIdentity;
    if (!mounted || identity == null || _lastCounted?.identity == identity) {
      return;
    }
    _pendingCountIdentity = null;
    final token = Object();
    _lastCounted = (identity: identity, token: token);
    unawaited(_recordSuccess(token));
  }

  void _calculate() {
    FocusScope.of(context).unfocus();
    if (_calculated != null) {
      // The live evaluation already reflects the current input; only make sure
      // the pending usage count is flushed.
      _flushPendingUsageCount();
      return;
    }
    setState(() {
      _runLiveEvaluation(recordUsage: true, immediateCount: true);
    });
  }

  String _calculationIdentity(Map<String, RecordedInput> inputs) {
    final ordered = SplayTreeMap<String, RecordedInput>.of(inputs);
    return jsonEncode([
      for (final MapEntry(key: key, value: input) in ordered.entries)
        if (!key.startsWith('effectiveAperture') &&
            key != 'sourceEffectiveAperture')
          [
            key,
            double.tryParse(input.raw.trim()) ?? input.raw.trim(),
            input.unit,
            if (!(_isGrade && key == 'componentMass') &&
                !(_isConversion && key == 'source'))
              input.basis.trim(),
          ],
    ]);
  }

  Future<void> _recordSuccess(Object token) async {
    try {
      await ref.read(toolActivityStoreProvider).recordSuccess(_calculator.id);
    } catch (_) {
      if (identical(_lastCounted?.token, token)) _lastCounted = null;
    }
  }

  String _inputLabel(String id) =>
      recordedInputLabel(_recordedInputId(id), _calculator);

  void _setResultUnit(String key, MiningUnit unit) {
    final original = _calculated?.measurements[key];
    if (_saving || original == null) return;
    if (unit == original.unit) {
      setState(() => _resultOverrides.remove(key));
      return;
    }
    try {
      final converted = original.inUnit(unit);
      setState(() => _resultOverrides[key] = converted);
    } on UnitException catch (error) {
      _notify(calculatorUnitMessage(error.code));
    }
  }

  CalculationSnapshot _displaySnapshot(
    CalculationSnapshot original, {
    String? memo,
  }) {
    if (_resultOverrides.isEmpty && memo == null) return original;
    return CalculationSnapshot(
      formulaId: original.formulaId,
      formulaVersion: original.formulaVersion,
      calculatedAt: original.calculatedAt,
      inputs: original.inputs,
      results: {
        ...original.results,
        for (final entry in _resultOverrides.entries)
          entry.key: _recordMeasurement(entry.value),
      },
      notes: original.notes,
      memo: memo ?? original.memo,
      metadataJson: original.metadataJson,
    );
  }

  Future<void> _editMemo() async {
    if (_saving || _updatingMemo) return;
    final updated = await showMemoBottomSheet(
      context,
      title: _memo.text.trim().isEmpty ? '添加试验备注' : '编辑试验备注',
      initialMemo: _memo.text,
      subtitle: _calculator.title,
    );
    if (!mounted || updated == null) return;
    await _applyMemoUpdate(updated.trim());
  }

  Future<void> _clearMemo() async {
    if (_saving || _updatingMemo || _memo.text.trim().isEmpty) return;
    await _applyMemoUpdate('');
  }

  Future<void> _applyMemoUpdate(String nextMemo) async {
    final recordId = _savedRecordId;
    if (!_saved || recordId == null) {
      setState(() => _memo.text = nextMemo);
      return;
    }
    setState(() => _updatingMemo = true);
    try {
      await ref.read(recordRepositoryProvider).updateMemo(recordId, nextMemo);
      if (!mounted || _savedRecordId != recordId) return;
      setState(() => _memo.text = nextMemo);
      _notify(nextMemo.isEmpty ? '已清除保存记录备注' : '已更新保存记录备注');
    } catch (_) {
      if (mounted) _notify('备注更新失败，请重试。');
    } finally {
      if (mounted) setState(() => _updatingMemo = false);
    }
  }

  Future<void> _save() async {
    _flushPendingUsageCount();
    final calculated = _calculated;
    if (calculated == null || _saving || _saved) return;
    final snapshot = _displaySnapshot(calculated.snapshot, memo: _memo.text);
    setState(() => _saving = true);
    try {
      final recordId = await ref
          .read(recordRepositoryProvider)
          .append(snapshot);
      if (mounted) {
        setState(() {
          _saved = true;
          _savedRecordId = recordId;
        });
        widget.onSaved?.call();
        _notify('已保存到试验历史');
      }
    } catch (_) {
      if (mounted) _notify('保存失败，请重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setPrecision(int places) async {
    try {
      await ref
          .read(calculatorPrecisionStoreProvider)
          .setDecimalPlaces(_calculator.id, places);
    } catch (_) {
      if (mounted) _notify('显示精度保存失败，请重试。');
    }
  }

  void _notify(String message) => _messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final description = _calculator.description;
    final guide = calculatorGuides[_calculator.id];
    final calculated = _calculated;
    final snapshot = calculated == null
        ? null
        : _displaySnapshot(calculated.snapshot);
    final places = ref.watch(calculatorDecimalPlacesProvider(_calculator.id));
    final visibleInputs = _visibleInputs;
    final colors = Theme.of(context).colorScheme;
    final intro = <Widget>[
      if (description != null) ...[
        Text(
          description,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
      ],
      if (_restoreWarnings.isNotEmpty) ...[
        Material(
          color: colors.tertiaryContainer,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _restoreWarnings.join('\n'),
                style: TextStyle(color: colors.onTertiaryContainer),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    ];
    final footer = <Widget>[
      if (guide != null) ...[
        CalculatorGuidePanel(
          guide: guide,
          controller: _guideController,
          onFill: !_saving && guide.example != null
              ? () => _fillExample(guide.example!)
              : null,
        ),
        const SizedBox(height: 12),
      ],
    ];

    final page = ScaffoldMessenger(
      key: _messengerKey,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !widget.isTabRoot,
          title: Text(
            _calculator.title,
            maxLines: widget.onOpenGeneralCalculator == null ? null : 2,
            overflow: TextOverflow.ellipsis,
            style: widget.onOpenGeneralCalculator == null
                ? null
                : Theme.of(context).textTheme.titleMedium
                      ?.copyWith(height: 1.2),
          ),
          actions: [
            if (widget.onOpenGeneralCalculator case final open?)
              SwitchGeneralCalculatorButton(onPressed: open),
            if (_hasExampleInputs || calculated != null || _error != null)
              IconButton(
                key: const ValueKey('calc-clear-inputs'),
                tooltip: '清空表单',
                icon: const Icon(Icons.restart_alt_rounded),
                onPressed: _saving ? null : _handleClearInputs,
              ),
            ToolFavoriteButton(
              identifier: _calculator.id,
              title: _calculator.title,
            ),
            if (widget.isTabRoot) ...[
              const ThemeModeToggleButton(),
              const SizedBox(width: 4),
            ],
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: _isBatchBalance
              ? _buildBatchBody(
                  context,
                  calculated: calculated,
                  snapshot: snapshot,
                  places: places,
                  guide: guide,
                  intro: intro,
                  footer: footer,
                )
              : MediaQuery.sizeOf(context).width >= 840
              ? _buildStandardDesktopBody(
                  context,
                  calculated: calculated,
                  snapshot: snapshot,
                  places: places,
                  guide: guide,
                  intro: intro,
                  footer: footer,
                  visibleInputs: visibleInputs,
                )
              : Column(
                  children: [
                    // Pinned Live Result Dock
                    Builder(
                      builder: (context) {
                        final isKeyboardOpen =
                            widget.keyboardOpen ||
                            KeyboardVisibilityScope.isOpenOf(context);
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            4,
                            16,
                            isKeyboardOpen ? 6 : 10,
                          ),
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
                                isGrade: _isGrade,
                                error: _error,
                                saving: _saving,
                                compact: isKeyboardOpen,
                                onPrecisionChanged: _setPrecision,
                                onUnitChanged: _setResultUnit,
                                onFillExample:
                                    !_saving &&
                                        guide?.example != null &&
                                        !_hasExampleInputs
                                    ? () => _fillExample(guide!.example!)
                                    : null,
                                onShowSteps: () {
                                  if (calculated == null || snapshot == null) {
                                    return;
                                  }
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
                        );
                      },
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ..._standardInputChildren(
                                  intro: intro,
                                  visibleInputs: visibleInputs,
                                ),
                                ...footer,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        bottomNavigationBar: calculated != null && snapshot != null
            ? CalculatorBottomActions(
                calculator: _calculator,
                snapshot: snapshot,
                places: places,
                memo: _memo.text,
                saving: _saving,
                saved: _saved,
                updatingMemo: _updatingMemo,
                onEditMemo: _editMemo,
                onClearMemo: _clearMemo,
                onSave: _save,
                onViewHistory: widget.onViewHistory,
              )
            : null,
      ),
    );
    return KeyboardVisibilityScope.hasScope(context)
        ? page
        : KeyboardVisibilityScope(child: page);
  }

  bool get _hasMultiRowDynamicData {
    if (_isDx) {
      return _sieves.where((row) => row.hasInput).length >= 2;
    }
    if (_hasProductRows) {
      return _products
              .where((row) => row.mass.hasInput || row.grade.hasInput)
              .length >=
          2;
    }
    if (_isBatchBalance) {
      return _lab.products.where((row) => row.hasInput).length >= 2;
    }
    if (_isDosageFromVolume) {
      return _lab.stages.where((row) => row.hasInput).length >= 2;
    }
    if (_isSlurryMixing) {
      return _lab.streams.where((row) => row.hasInput).length >= 2;
    }
    return false;
  }

  void _handleClearInputs() {
    if (_saving) return;
    final backup = _hasMultiRowDynamicData ? _captureFormBackup() : null;
    _replaceInputs();
    if (backup == null) return;
    _pendingClearBackup = backup;
    _messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('已清空多行数据'),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => _undoClear(backup),
          ),
        ),
      );
  }

  void _undoClear(_ClearedFormBackup backup) {
    if (!mounted || _saving || !identical(_pendingClearBackup, backup)) return;
    _pendingClearBackup = null;
    setState(() => _restoreFormBackup(backup));
  }
}
