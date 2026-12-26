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
import 'calculator_catalog.dart';
import 'calculator_form_input.dart';
import 'calculator_guides.dart';
import 'calculator_particle_input.dart';
import 'calculator_product_input.dart';
import 'copy_result_button.dart';
import 'mining_widgets.dart';
import 'result_format.dart';
import 'tool_favorite_button.dart';

part 'calculator_evaluation.dart';
part 'calculator_restore.dart';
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
        snapshot.inputs,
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
                                ...intro,
                                if (_isRecovery) ..._recoveryFields(),
                                if (_isConversion) ..._conversionFields(),
                                if (_isSlurry && !_isSlurryMixing) ...[
                                  _slurryModeField(),
                                  const SizedBox(height: 12),
                                ],
                                if (_isDensityFlask) ...[
                                  _flaskModeField(),
                                  const SizedBox(height: 12),
                                ],
                                if (_isRapidSieve) ...[
                                  _rapidSieveModeField(),
                                  if (_rapidSieveMode ==
                                      RapidSieveMode.fromVolume)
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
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
                                                      entry ==
                                                          visibleInputs.last &&
                                                      !_optionalInputController
                                                          .isExpanded &&
                                                      !_componentInputController
                                                          .isExpanded
                                                  ? _calculate
                                                  : null,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                if (_isThreeGrade) ...[
                                  _feedYieldField(),
                                  const SizedBox(height: 12),
                                ],
                                if (_isDosageFromVolume)
                                  ..._reagentStageFields(),
                                if (_usesRatio) ...[
                                  _liquidSolidRatioField(),
                                  const SizedBox(height: 12),
                                ],
                                if (_isSlurryMixing) ..._streamFields(),
                                if (_hasPhaseDensities) ...[
                                  _phaseDensityFields(),
                                  const SizedBox(height: 12),
                                ],
                                if (_isDensityFlask) ...[
                                  _optionalInput(
                                    '自定义液体密度',
                                    _inputField(
                                      _entry('liquidDensity'),
                                      onDone: _calculate,
                                    ),
                                    activeSummary: _entrySummary(
                                      _entry('liquidDensity'),
                                    ),
                                    clearKey: const ValueKey(
                                      'clear-optional-liquidDensity',
                                    ),
                                    onClear: () => _edit(
                                      () => _entry('liquidDensity').reset(),
                                    ),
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
    onExpansionChanged: (_) => setState(() {}),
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
    _restoreFormBackup(backup);
  }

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
    setState(() {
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
    });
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

class _OptionalSectionTile extends StatefulWidget {
  const _OptionalSectionTile({
    super.key,
    this.controller,
    this.initiallyExpanded = false,
    required this.title,
    this.activeSummary,
    this.onClear,
    this.clearKey,
    this.enabled = true,
    this.onExpansionChanged,
    this.childrenPadding = const EdgeInsets.fromLTRB(14, 6, 14, 14),
    required this.child,
  });

  final ExpansibleController? controller;
  final bool initiallyExpanded;
  final Widget title;
  final String? activeSummary;
  final VoidCallback? onClear;
  final Key? clearKey;
  final bool enabled;
  final ValueChanged<bool>? onExpansionChanged;
  final EdgeInsetsGeometry childrenPadding;
  final Widget child;

  @override
  State<_OptionalSectionTile> createState() => _OptionalSectionTileState();
}

class _OptionalSectionTileState extends State<_OptionalSectionTile> {
  late bool _expanded =
      widget.controller?.isExpanded ?? widget.initiallyExpanded;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant _OptionalSectionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerChanged);
      widget.controller?.addListener(_onControllerChanged);
      _expanded = widget.controller?.isExpanded ?? widget.initiallyExpanded;
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    final next = widget.controller?.isExpanded ?? _expanded;
    if (next == _expanded || !mounted) return;
    setState(() => _expanded = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final showBadge = !_expanded && widget.activeSummary != null;
    return MiningSurface(
      child: ExpansionTile(
        controller: widget.controller,
        initiallyExpanded: widget.initiallyExpanded,
        onExpansionChanged: (expanded) {
          setState(() => _expanded = expanded);
          widget.onExpansionChanged?.call(expanded);
        },
        shape: const Border(),
        collapsedShape: const Border(),
        title: Row(
          children: [
            Flexible(child: widget.title),
            if (showBadge) ...[
              const SizedBox(width: 8),
              Container(
                constraints: const BoxConstraints(maxWidth: 165),
                padding: const EdgeInsets.fromLTRB(8, 2, 4, 2),
                decoration: BoxDecoration(
                  color: colors.tertiaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        widget.activeSummary!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onTertiaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (widget.onClear != null) ...[
                      const SizedBox(width: 2),
                      Tooltip(
                        message: '清除已设值',
                        child: InkWell(
                          key: widget.clearKey,
                          borderRadius: BorderRadius.circular(999),
                          onTap: widget.enabled ? widget.onClear : null,
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: colors.onTertiaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ] else
                      const SizedBox(width: 4),
                  ],
                ),
              ),
            ],
          ],
        ),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: widget.childrenPadding,
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [widget.child],
      ),
    );
  }
}
