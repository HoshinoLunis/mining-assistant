part of 'calculator_page.dart';

final _streamParameterPattern = RegExp(r'^streams\.(\d+)\.(.+)$');
final _batchProductPattern = RegExp(
  r'^products\.(\d+)\.(mass|subGrade|grade\.([^.]+))$',
);
final _batchComponentPattern = RegExp(r'^components\.(\d+)\.(name|duplicate)$');

final class _BatchComponentEntry {
  _BatchComponentEntry(this.id, {String name = '', this.isImpurity = false})
    : name = TextEditingController(text: name);

  final String id;
  final TextEditingController name;
  bool isImpurity;

  String get displayName {
    final trimmed = name.text.trim();
    return trimmed.isEmpty ? '目标组分' : trimmed;
  }

  void dispose() => name.dispose();
}

final class _LabFormState {
  final ratio = TextEditingController();
  final components = <_BatchComponentEntry>[];
  final streams = <_SlurryStreamRow>[];
  final products = <_BalanceProductRow>[];
  final stages = <_ReagentStageRow>[];
  int _nextId = 1;
  int _nextCompId = 1;
  int generation = 0;
  bool alternateMode = false;

  bool get hasSlurryInput =>
      alternateMode ||
      ratio.text.isNotEmpty ||
      (streams.isNotEmpty &&
          (streams.length != 2 || streams.any((row) => row.hasInput)));

  bool get hasBatchInput =>
      components.length != 1 ||
      components.first.name.text.isNotEmpty ||
      components.first.isImpurity ||
      products.length != 2 ||
      products.any(
        (row) => row.hasInput || row.role != BatchProductRole.unmarked,
      );

  bool get hasStageInput =>
      stages.length != 1 || stages.any((row) => row.hasInput);

  _BatchComponentEntry addComponent({
    String? id,
    String name = '',
    bool isImpurity = false,
  }) {
    final compId = id ?? 'c${_nextCompId++}';
    if (compId.startsWith('c')) {
      final parsed = int.tryParse(compId.substring(1));
      if (parsed != null && parsed >= _nextCompId) _nextCompId = parsed + 1;
    }
    final entry = _BatchComponentEntry(
      compId,
      name: name,
      isImpurity: isImpurity,
    );
    components.add(entry);
    for (final row in products) {
      row.ensureGrade(compId);
    }
    return entry;
  }

  void removeComponent(_BatchComponentEntry entry) {
    components.remove(entry);
    final removedGrades = <CalculatorEntry>[];
    for (final row in products) {
      final removed = row.grades.remove(entry.id);
      if (removed != null) removedGrades.add(removed);
      row.card = null;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      entry.dispose();
      for (final grade in removedGrades) {
        grade.dispose();
      }
    });
  }

  _SlurryStreamRow addStream() {
    final row = _SlurryStreamRow(_nextId++);
    streams.add(row);
    return row;
  }

  _BalanceProductRow addProduct({
    BatchProductRole role = BatchProductRole.unmarked,
  }) {
    final row = _BalanceProductRow(
      _nextId++,
      role: role,
      componentIds: components.map((c) => c.id),
    );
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
    final previousComponents = components.toList();
    streams.clear();
    products.clear();
    stages.clear();
    components.clear();
    ratio.clear();
    alternateMode = false;
    _nextId = 1;
    _nextCompId = 1;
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
      for (final comp in previousComponents) {
        comp.dispose();
      }
    });
  }

  void dispose() {
    ratio.dispose();
    for (final comp in components) {
      comp.dispose();
    }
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
  _BalanceProductRow(
    this.id, {
    this.role = BatchProductRole.unmarked,
    Iterable<String> componentIds = const [],
  }) : mass = CalculatorEntry(
         CalculatorInput(
           'batchMass$id',
           '干质量',
           MiningUnit.gram,
           basis: InputBasis.dry,
         ),
       ) {
    for (final compId in componentIds) {
      ensureGrade(compId);
    }
  }

  final int id;
  final name = TextEditingController();
  final CalculatorEntry mass;
  final grades = <String, CalculatorEntry>{};
  ({Record configuration, Widget widget})? card;
  BatchProductRole role;

  CalculatorEntry ensureGrade(String compId) => grades.putIfAbsent(
    compId,
    () => CalculatorEntry(
      CalculatorInput(
        'batchGrade_${id}_$compId',
        '品位',
        MiningUnit.percent,
        allowGradeUnits: true,
      ),
    ),
  );

  bool get hasInput =>
      name.text.isNotEmpty ||
      mass.hasInput ||
      grades.values.any((entry) => entry.hasInput);

  void dispose() {
    name.dispose();
    mass.dispose();
    for (final grade in grades.values) {
      grade.dispose();
    }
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
    final component = _batchComponentPattern.firstMatch(error.parameter);
    if (component != null) {
      final index = int.parse(component[1]!) + 1;
      return component[2] == 'duplicate'
          ? '第 $index 个组分名称与其他组分重复（不区分大小写）。'
          : '有多个组分时，请填写第 $index 个组分名称。';
    }
    final product = _batchProductPattern.firstMatch(error.parameter);
    if (product != null) {
      final index = int.parse(product[1]!) + 1;
      if (error.code == FormulaError.tareExceedsGross) {
        return '产品 $index 毛重不得小于统一皮重。';
      }
      if (product[2]!.startsWith('grade.')) {
        return '请填写产品 $index 的品位。';
      }
      return product[2] == 'subGrade'
          ? '请填写产品 $index 的副元素品位。'
          : '产品 $index 的质量须采用干基。';
    }
    return switch ((error.code, error.parameter)) {
      (FormulaError.invalidBasis, 'components') => '请至少添加一个组分。',
      (FormulaError.invalidBasis, 'mainComponent') => '请填写主元素名称。',
      (FormulaError.invalidBasis, 'subComponent') => '副元素名称须与主元素不同。',
      (FormulaError.invalidProductSelection, _) => '请勾选至少一个计入精矿合并的产品。',
      (FormulaError.nonPositiveValue, 'selectedProducts') =>
        '所选精矿产品的合计干重必须大于零。',
      _ => null,
    };
  }
}
