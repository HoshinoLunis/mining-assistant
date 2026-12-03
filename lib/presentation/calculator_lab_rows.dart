part of 'calculator_page.dart';

final _streamParameterPattern = RegExp(r'^streams\.(\d+)\.(.+)$');
final _batchProductPattern = RegExp(r'^products\.(\d+)\.(mass|subGrade)$');

final class _LabFormState {
  final ratio = TextEditingController();
  final mainComponent = TextEditingController();
  final subComponent = TextEditingController();
  final streams = <_SlurryStreamRow>[];
  final products = <_BalanceProductRow>[];
  final stages = <_ReagentStageRow>[];
  int _nextId = 1;
  int generation = 0;
  bool alternateMode = false;

  bool get hasSlurryInput =>
      alternateMode ||
      ratio.text.isNotEmpty ||
      (streams.isNotEmpty &&
          (streams.length != 2 || streams.any((row) => row.hasInput)));

  bool get hasBatchInput =>
      mainComponent.text.isNotEmpty ||
      subComponent.text.isNotEmpty ||
      products.length != 2 ||
      products.indexed.any(
        (pair) => pair.$2.hasInput || pair.$2.selected != (pair.$1 == 0),
      );

  bool get hasStageInput =>
      stages.length != 1 || stages.any((row) => row.hasInput);

  _SlurryStreamRow addStream() {
    final row = _SlurryStreamRow(_nextId++);
    streams.add(row);
    return row;
  }

  _BalanceProductRow addProduct({bool selected = false}) {
    final row = _BalanceProductRow(_nextId++, selected: selected);
    products.add(row);
    return row;
  }

  _ReagentStageRow addStage() {
    final row = _ReagentStageRow(_nextId++);
    stages.add(row);
    return row;
  }

  void reset() {
    final previousStreams = streams.toList();
    final previousProducts = products.toList();
    final previousStages = stages.toList();
    streams.clear();
    products.clear();
    stages.clear();
    ratio.clear();
    mainComponent.clear();
    subComponent.clear();
    alternateMode = false;
    _nextId = 1;
    generation++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in previousStreams) {
        row.dispose();
      }
      for (final row in previousProducts) {
        row.dispose();
      }
      for (final row in previousStages) {
        row.dispose();
      }
    });
  }

  void dispose() {
    ratio.dispose();
    mainComponent.dispose();
    subComponent.dispose();
    for (final row in streams) {
      row.dispose();
    }
    for (final row in products) {
      row.dispose();
    }
    for (final row in stages) {
      row.dispose();
    }
  }
}

final class _SlurryStreamRow {
  _SlurryStreamRow(this.id)
    : mass = CalculatorEntry(
        CalculatorInput(
          'streamDrySolids$id',
          '干固体质量',
          MiningUnit.kilogram,
          basis: InputBasis.dry,
        ),
      ),
      concentration = CalculatorEntry(
        CalculatorInput('streamFraction$id', '固体质量分数', MiningUnit.percent),
      );

  final int id;
  final CalculatorEntry mass;
  final CalculatorEntry concentration;
  bool get hasInput => mass.hasInput || concentration.hasInput;

  void dispose() {
    mass.dispose();
    concentration.dispose();
  }
}

final class _BalanceProductRow {
  _BalanceProductRow(this.id, {required this.selected})
    : mass = CalculatorEntry(
        CalculatorInput(
          'batchMass$id',
          '干质量',
          MiningUnit.gram,
          basis: InputBasis.dry,
        ),
      ),
      mainGrade = CalculatorEntry(
        CalculatorInput('batchMainGrade$id', '主元素品位', MiningUnit.percent),
      ),
      subGrade = CalculatorEntry(
        CalculatorInput('batchSubGrade$id', '副元素品位', MiningUnit.percent),
      );

  final int id;
  final name = TextEditingController();
  final CalculatorEntry mass;
  final CalculatorEntry mainGrade;
  final CalculatorEntry subGrade;
  ({Record configuration, Widget widget})? card;
  bool selected;
  bool get hasInput =>
      name.text.isNotEmpty ||
      mass.hasInput ||
      mainGrade.hasInput ||
      subGrade.hasInput;

  void dispose() {
    name.dispose();
    mass.dispose();
    mainGrade.dispose();
    subGrade.dispose();
  }
}

final class _ReagentStageRow {
  _ReagentStageRow(this.id)
    : volume = CalculatorEntry(
        CalculatorInput(
          id == 1 ? 'solutionVolume' : 'stageVolume$id',
          '药剂溶液体积',
          MiningUnit.millilitre,
        ),
      );

  final int id;
  final name = TextEditingController();
  final CalculatorEntry volume;
  bool get hasInput => name.text.isNotEmpty || volume.hasInput;

  void dispose() {
    name.dispose();
    volume.dispose();
  }
}

extension _CalculatorLabRows on _CalculatorPageState {
  Widget _labCard({
    required int id,
    required String title,
    required VoidCallback? remove,
    required List<Widget> fields,
  }) => MiningSurface(
    key: ValueKey(('lab-row', id)),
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
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (remove != null)
                IconButton(
                  onPressed: _saving ? null : remove,
                  tooltip: '移除$title',
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          ...fields,
        ],
      ),
    ),
  );

  Widget _labAddButton(String label, VoidCallback add) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: OutlinedButton.icon(
      onPressed: _saving ? null : () => _edit(add),
      icon: const Icon(Icons.add),
      label: Text(label),
    ),
  );

  RecordedInput _textInput(String raw) => (raw: raw, unit: '', basis: '');

  String? _labFormulaMessage(FormulaException error) {
    if (_isRapidSieve && error.code == FormulaError.productExceedsFeed) {
      return '筛上补水＋壶总重不得大于筛前矿浆＋壶总重。';
    }
    if (_calculator.id == 'moisture_from_wet_dry' &&
        error.code == FormulaError.productExceedsFeed) {
      return '干样质量不得大于湿样质量。';
    }
    if (_calculator.id == 'single_sieve_fineness' &&
        error.code == FormulaError.productExceedsFeed) {
      return '筛上物干重不得大于取样干重。';
    }
    if (_calculator.id == 'dosage_from_volume' &&
        error.code == FormulaError.emptyProducts) {
      return '请至少录入一段加药体积。';
    }
    if (_calculator.id == 'yield_grade_recovery') {
      return switch (error.code) {
        FormulaError.productExceedsFeed => '精矿产率不能超过 100%，请核对回收率与品位。',
        FormulaError.componentExceedsFeed => '精矿中目标组分质量超出给矿总量，请核对输入。',
        FormulaError.componentExceedsSample => '所求品位不能超过 100%，请核对输入。',
        FormulaError.gangueExceedsFeed => '物料衡算无法闭合，精矿脉石量超过给矿脉石量。',
        _ => null,
      };
    }
    if (_calculator.id == 'slurry_solids_fraction' &&
        error.code == FormulaError.productExceedsFeed) {
      return '干固体质量不得大于矿浆总质量。';
    }
    if (_isSlurryMixing) {
      if (error.parameter == 'streams') return '请至少录入一股矿浆。';
      if (error.parameter == 'totalDrySolidsMass') return '各股干固体合计质量必须大于零。';
      final stream = _streamParameterPattern.firstMatch(error.parameter);
      if (stream != null) {
        final index = int.parse(stream[1]!) + 1;
        return stream[2] == 'solidsFraction'
            ? '第 $index 股固体质量分数必须大于零。'
            : '第 $index 股干固体质量须采用干基。';
      }
    }
    if (!_isBatchBalance) return null;
    final product = _batchProductPattern.firstMatch(error.parameter);
    if (product != null) {
      final index = int.parse(product[1]!) + 1;
      if (error.code == FormulaError.tareExceedsGross) {
        return '产品 $index 毛重不得小于统一皮重。';
      }
      return product[2] == 'subGrade'
          ? '请填写产品 $index 的副元素品位。'
          : '产品 $index 的质量须采用干基。';
    }
    return switch ((error.code, error.parameter)) {
      (FormulaError.invalidBasis, 'mainComponent') => '请填写主元素名称。',
      (FormulaError.invalidBasis, 'subComponent') => '副元素名称须与主元素不同。',
      (FormulaError.invalidProductSelection, _) => '请勾选至少一个计入精矿合并的产品。',
      (FormulaError.nonPositiveValue, 'selectedProducts') =>
        '所选精矿产品的合计干重必须大于零。',
      _ => null,
    };
  }
}
