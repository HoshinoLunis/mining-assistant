import 'package:mining_core/mining_core.dart';

import '../application/record_repository.dart';

enum InputBasis {
  none,
  dry,
  wet,
  component,
  optionalComponent,
  sharedComponent,
  optional,
}

enum CalculatorType {
  formula,
  recovery,
  productRecovery,
  weightedGrade,
  threeGrade,
  yieldGradeRecovery,
  dosageFromVolume,
  d80,
  rapidSieve,
  densityFlask,
  slurry,
  batchBalance,
  conversion,
}

enum DensityFlaskMode {
  weighing('按浓度壶称重'),
  measuredDensity('按实测矿浆密度');

  const DensityFlaskMode(this.label);

  final String label;
}

enum RapidSieveMode {
  measured('实测满水壶重'),
  fromVolume('壶容积和空壶重');

  const RapidSieveMode(this.label);

  final String label;
}

typedef FormulaInputs = Map<String, Measurement>;

class CalculatorInput {
  const CalculatorInput(
    this.id,
    this.label,
    this.unit, {
    this.basis = InputBasis.none,
    this.hint,
    this.allowGradeUnits = false,
  });

  final String id;
  final String label;
  final MiningUnit unit;
  final InputBasis basis;
  final String? hint;
  final bool allowGradeUnits;
}

class Calculator {
  const Calculator(
    this.id,
    this.title,
    this.inputs,
    this.evaluate, {
    this.description,
  }) : type = CalculatorType.formula;

  const Calculator.tool(
    this.id,
    this.title,
    this.type,
    this.description, {
    this.inputs = const [],
  }) : evaluate = null;

  final String id;
  final String title;
  final List<CalculatorInput> inputs;
  final FormulaResult Function(FormulaInputs)? evaluate;
  final CalculatorType type;
  final String? description;
}

const d80Calculator = Calculator.tool(
  'particle_size_d80',
  '分位粒径 Dx',
  CalculatorType.d80,
  '每行可用实测尺寸或筛网目数填写筛孔，再填累计筛下率。筛孔增大时，累计筛下率应保持不变或升高。',
  inputs: [CalculatorInput('targetPassing', '目标累计筛下率', MiningUnit.percent)],
);

const conversionCalculator = Calculator.tool(
  'unit_conversion',
  '单位换算',
  CalculatorType.conversion,
  null,
);

const _drySample = CalculatorInput(
  'drySampleMass',
  '干样质量',
  MiningUnit.kilogram,
  basis: InputBasis.dry,
);

const _slurryDensity = CalculatorInput(
  'slurryDensity',
  '矿浆密度',
  MiningUnit.densityKgM3,
);

const _solutionVolume = CalculatorInput(
  'finalVolume',
  '配成溶液总体积',
  MiningUnit.millilitre,
);

const _reagentMass = CalculatorInput('reagentMass', '药剂组分质量', MiningUnit.gram);

const _reagentConcentration = CalculatorInput(
  'concentration',
  '药剂质量浓度',
  MiningUnit.percentMassVolume,
);

const _dryOreMass = CalculatorInput(
  'dryOreMass',
  '干矿质量',
  MiningUnit.tonne,
  basis: InputBasis.dry,
);

const _dosage = CalculatorInput(
  'dosage',
  '干矿药剂单耗',
  MiningUnit.gramsPerDryTonne,
);

const _drySolidsMass = CalculatorInput(
  'drySolidsMass',
  '干固体质量',
  MiningUnit.kilogram,
  basis: InputBasis.dry,
);

const _solidsFractionInput = CalculatorInput(
  'solidsFraction',
  '固体质量分数',
  MiningUnit.percent,
);
const _solidDensityInput = CalculatorInput(
  'solidDensity',
  '矿石真密度',
  MiningUnit.densityGcm3,
);
const _liquidDensityInput = CalculatorInput(
  'liquidDensity',
  '液体密度',
  MiningUnit.densityGcm3,
  hint: '留空按纯水计算',
);

String recoveryBasisLabel(RecoveryBasis basis) => switch (basis) {
  RecoveryBasis.operationFeed => '作业给矿',
  RecoveryBasis.originalOre => '原矿',
};

String yieldGradeRecoveryTargetLabel(YieldGradeRecoveryTarget target) =>
    switch (target) {
      YieldGradeRecoveryTarget.recovery => '求精矿回收率 (ε)',
      YieldGradeRecoveryTarget.yieldRate => '求精矿产率 (γ)',
      YieldGradeRecoveryTarget.concentrateGrade => '求精矿品位 (β)',
      YieldGradeRecoveryTarget.feedGrade => '求给矿品位 (α)',
    };

final calculatorGroups = <String, List<Calculator>>{
  '选矿指标': [
    Calculator('dry_mass_yield', '干基产率', const [
      CalculatorInput(
        'feed',
        '干给矿质量',
        MiningUnit.kilogram,
        basis: InputBasis.dry,
      ),
      CalculatorInput(
        'product',
        '干产品质量',
        MiningUnit.kilogram,
        basis: InputBasis.dry,
      ),
    ], (m) => calculateDryYield(feed: m['feed']!, product: m['product']!)),
    Calculator(
      'component_grade',
      '干基品位',
      const [
        _drySample,
        CalculatorInput(
          'componentMass',
          '目标组分质量',
          MiningUnit.kilogram,
          basis: InputBasis.optionalComponent,
        ),
      ],
      (m) => calculateGrade(
        componentMass: m['componentMass']!,
        drySampleMass: m['drySampleMass']!,
      ),
      description: '组分质量占干样总质量的百分比。',
    ),
    Calculator(
      'contained_component_mass',
      '组分质量',
      const [
        _drySample,
        CalculatorInput(
          'grade',
          '干基品位',
          MiningUnit.percent,
          basis: InputBasis.optionalComponent,
          allowGradeUnits: true,
        ),
      ],
      (m) => calculateContainedMass(
        drySampleMass: m['drySampleMass']!,
        grade: m['grade']!,
      ),
    ),
    const Calculator.tool(
      'metal_recovery',
      '单产品回收率',
      CalculatorType.recovery,
      '按同一批次或计量周期填写质量和品位，目标组分可在选填区填写。',
      inputs: [
        CalculatorInput(
          'feedMass',
          '作业干给矿质量',
          MiningUnit.kilogram,
          basis: InputBasis.dry,
        ),
        CalculatorInput(
          'feedGrade',
          '作业给矿品位',
          MiningUnit.percent,
          basis: InputBasis.sharedComponent,
          allowGradeUnits: true,
        ),
        CalculatorInput(
          'productMass',
          '干产品质量',
          MiningUnit.kilogram,
          basis: InputBasis.dry,
        ),
        CalculatorInput(
          'productGrade',
          '产品品位',
          MiningUnit.percent,
          basis: InputBasis.sharedComponent,
          allowGradeUnits: true,
        ),
      ],
    ),
    const Calculator.tool(
      'product_recovery',
      '全部产品基准回收率',
      CalculatorType.productRecovery,
      '录入同一批次的全部产品，勾选要计入分子的产品。分母为全部产品中目标组分的总质量。',
    ),
    const Calculator.tool(
      'weighted_grade',
      '产品加权品位',
      CalculatorType.weightedGrade,
      '按各产品的干质量加权，合计同一目标组分的品位。',
    ),
    const Calculator.tool(
      'batch_test_balance',
      '批次试验指标汇总',
      CalculatorType.batchBalance,
      '汇总各产品干重、品位与分配率，支持多组分及精矿/尾矿三态标记，反算原矿指标。',
      inputs: [CalculatorInput('uniformTare', '统一皮重', MiningUnit.gram)],
    ),
    const Calculator.tool(
      'three_grade',
      '三品位法',
      CalculatorType.threeGrade,
      '用同一目标组分的给矿、精矿、尾矿干基品位计算精矿产率、回收率与富集比。',
      inputs: [
        CalculatorInput(
          'feedGrade',
          '给矿品位',
          MiningUnit.percent,
          basis: InputBasis.sharedComponent,
          allowGradeUnits: true,
        ),
        CalculatorInput(
          'concentrateGrade',
          '精矿品位',
          MiningUnit.percent,
          basis: InputBasis.sharedComponent,
          allowGradeUnits: true,
        ),
        CalculatorInput(
          'tailingsGrade',
          '尾矿品位',
          MiningUnit.percent,
          basis: InputBasis.sharedComponent,
          allowGradeUnits: true,
        ),
        CalculatorInput('feedYieldToOriginal', '给矿对原矿产率', MiningUnit.percent),
      ],
    ),
    const Calculator.tool(
      'yield_grade_recovery',
      '产率-品位-回收率互算',
      CalculatorType.yieldGradeRecovery,
      '围绕 ε = γ × β ÷ α，已知任意三项求第四项并计算富集比。',
      inputs: [
        CalculatorInput('yieldRate', '精矿产率', MiningUnit.percent),
        CalculatorInput(
          'feedGrade',
          '给矿品位',
          MiningUnit.percent,
          basis: InputBasis.sharedComponent,
          allowGradeUnits: true,
        ),
        CalculatorInput(
          'concentrateGrade',
          '精矿品位',
          MiningUnit.percent,
          basis: InputBasis.sharedComponent,
          allowGradeUnits: true,
        ),
        CalculatorInput('recovery', '精矿回收率', MiningUnit.percent),
      ],
    ),
    Calculator(
      'net_mass',
      '毛重与皮重求净重',
      const [
        CalculatorInput('grossMass', '毛重', MiningUnit.kilogram),
        CalculatorInput('tareMass', '皮重', MiningUnit.kilogram),
      ],
      (m) => calculateNetMass(
        grossMass: m['grossMass']!,
        tareMass: m['tareMass']!,
      ),
    ),
    Calculator(
      'moisture_from_wet_dry',
      '烘干测含水率',
      const [
        CalculatorInput(
          'wetMass',
          '湿样质量',
          MiningUnit.gram,
          basis: InputBasis.wet,
        ),
        CalculatorInput(
          'dryMass',
          '干样质量',
          MiningUnit.gram,
          basis: InputBasis.dry,
        ),
      ],
      (m) => calculateMoistureFromWetAndDry(
        wetMass: m['wetMass']!,
        dryMass: m['dryMass']!,
      ),
      description: '由烘干前湿重与烘干后干重计算湿基含水率及水分质量。',
    ),
    Calculator(
      'dry_mass_from_moisture',
      '按湿基含水率求干重',
      const [
        CalculatorInput(
          'wetMass',
          '湿样质量',
          MiningUnit.kilogram,
          basis: InputBasis.wet,
        ),
        CalculatorInput(
          'moisture',
          '湿基含水率',
          MiningUnit.percent,
          basis: InputBasis.wet,
        ),
      ],
      (m) => calculateDryMassFromMoisture(
        wetMass: m['wetMass']!,
        moisture: m['moisture']!,
      ),
      description: '湿基含水率以湿样总质量为分母。',
    ),
  ],
  '药剂配制与用量': [
    Calculator(
      'reagent_mass_from_volume',
      '按体积计算药剂质量',
      const [_reagentConcentration, _solutionVolume],
      (m) => calculateReagentMassFromVolume(
        concentration: m['concentration']!,
        finalVolume: m['finalVolume']!,
      ),
    ),
    Calculator(
      'final_volume_from_mass',
      '按药剂质量计算配制体积',
      const [_reagentConcentration, _reagentMass],
      (m) => calculateFinalVolumeFromMass(
        concentration: m['concentration']!,
        reagentMass: m['reagentMass']!,
      ),
    ),
    Calculator(
      'mass_volume_percent',
      '质量体积百分浓度',
      const [_reagentMass, _solutionVolume],
      (m) => calculateMassVolumePercent(
        reagentMass: m['reagentMass']!,
        finalVolume: m['finalVolume']!,
      ),
    ),
    Calculator(
      'reagent_mass_from_fraction',
      '按质量分数计算药剂质量',
      const [
        CalculatorInput('massFraction', '药剂质量分数', MiningUnit.percent),
        CalculatorInput('solutionMass', '溶液总质量', MiningUnit.kilogram),
      ],
      (m) => calculateReagentMassFromFraction(
        massFraction: m['massFraction']!,
        solutionMass: m['solutionMass']!,
      ),
    ),
    Calculator(
      'reagent_consumption',
      '按干矿单耗计算药剂用量',
      const [_dosage, _dryOreMass],
      (m) => calculateReagentConsumption(
        dosage: m['dosage']!,
        dryOreMass: m['dryOreMass']!,
      ),
    ),
    const Calculator.tool(
      'dosage_from_volume',
      '按溶液体积计算干矿单耗',
      CalculatorType.dosageFromVolume,
      '支持单段或多段加药体积累加，按干矿质量折算干矿药剂单耗。',
      inputs: [_dryOreMass, _reagentConcentration],
    ),
    Calculator(
      'volume_from_dosage',
      '按干矿单耗计算溶液体积',
      const [_dryOreMass, _reagentConcentration, _dosage],
      (m) => calculateVolumeFromDosage(
        dryOreMass: m['dryOreMass']!,
        concentration: m['concentration']!,
        dosage: m['dosage']!,
      ),
    ),
  ],
  '矿浆计算': [
    const Calculator.tool(
      'slurry_solids_fraction',
      '矿浆固体质量分数',
      CalculatorType.slurry,
      null,
      inputs: [
        _drySolidsMass,
        CalculatorInput('liquidMass', '液体质量', MiningUnit.kilogram),
        CalculatorInput('slurryMass', '矿浆总质量', MiningUnit.kilogram),
      ],
    ),
    Calculator(
      'slurry_density',
      '矿浆密度',
      const [
        CalculatorInput('slurryMass', '矿浆总质量', MiningUnit.kilogram),
        CalculatorInput('slurryVolume', '实测矿浆总体积', MiningUnit.cubicMetre),
      ],
      (m) => calculateSlurryDensity(
        slurryMass: m['slurryMass']!,
        slurryVolume: m['slurryVolume']!,
      ),
    ),
    Calculator(
      'solids_mass_concentration',
      '固体质量浓度',
      const [
        CalculatorInput('solidsFraction', '固体质量分数', MiningUnit.percent),
        _slurryDensity,
      ],
      (m) => calculateSolidsMassConcentration(
        solidsFraction: m['solidsFraction']!,
        slurryDensity: m['slurryDensity']!,
      ),
    ),
    const Calculator.tool(
      'slurry_density_flask',
      '浓度壶法',
      CalculatorType.densityFlask,
      '按浓度壶称重或实测矿浆密度，求固体质量分数、固体质量浓度与液固比。',
      inputs: [
        CalculatorInput('solidDensity', '矿石真密度', MiningUnit.densityGcm3),
        CalculatorInput('flaskVolume', '浓度壶容积', MiningUnit.millilitre),
        CalculatorInput(
          'emptyFlaskMass',
          '空壶质量',
          MiningUnit.gram,
          hint: '去皮称重可填 0',
        ),
        CalculatorInput('filledFlaskMass', '满壶矿浆总质量', MiningUnit.gram),
        CalculatorInput('slurryDensity', '实测矿浆密度', MiningUnit.densityGcm3),
        CalculatorInput('liquidDensity', '液体密度', MiningUnit.densityGcm3),
      ],
    ),
    Calculator(
      'solids_fraction_from_concentration',
      '按浓度反算固体质量分数',
      const [
        CalculatorInput(
          'solidsConcentration',
          '固体质量浓度',
          MiningUnit.concentrationKgM3,
        ),
        _slurryDensity,
      ],
      (m) => calculateSolidsFractionFromConcentration(
        solidsConcentration: m['solidsConcentration']!,
        slurryDensity: m['slurryDensity']!,
      ),
    ),
    const Calculator.tool(
      'slurry_water_adjustment',
      '按目标固体质量分数调水',
      CalculatorType.slurry,
      '保持干固体质量不变，计算目标水量和应加减的水量。',
      inputs: [
        _drySolidsMass,
        CalculatorInput('currentWaterMass', '现有水质量', MiningUnit.kilogram),
        CalculatorInput(
          'currentSolidsFraction',
          '当前固体质量分数',
          MiningUnit.percent,
        ),
        CalculatorInput('targetSolidsFraction', '目标固体质量分数', MiningUnit.percent),
      ],
    ),
    const Calculator.tool(
      'slurry_pulp_properties',
      '矿浆浓度与水量体积',
      CalculatorType.slurry,
      '根据目标干固体质量反算矿浆总质量和水量。',
      inputs: [
        _drySolidsMass,
        _solidsFractionInput,
        _solidDensityInput,
        _liquidDensityInput,
      ],
    ),
    const Calculator.tool(
      'slurry_mixing',
      '多股矿浆合流',
      CalculatorType.slurry,
      '按各股干固体与水量衡算合流后的固体质量分数。',
      inputs: [_solidDensityInput, _liquidDensityInput],
    ),
  ],
  '粒度分析': [
    d80Calculator,
    const Calculator.tool(
      'rapid_sieve_fineness',
      '快速筛析',
      CalculatorType.rapidSieve,
      '用同一把壶、同一种清水和同一刻度。将筛上物全部回收后补水至原刻度。估算假设筛上物与原样固体真密度近似相同。',
      inputs: [
        CalculatorInput('waterFilledMass', '满水壶重', MiningUnit.gram),
        CalculatorInput('flaskVolume', '壶容积', MiningUnit.millilitre),
        CalculatorInput('emptyFlaskMass', '空壶重', MiningUnit.gram),
        CalculatorInput('beforeScreeningMass', '筛前矿浆＋壶总重', MiningUnit.gram),
        CalculatorInput('retainedFilledMass', '筛上补水＋壶总重', MiningUnit.gram),
      ],
    ),
    Calculator(
      'single_sieve_fineness',
      '单筛细度计算',
      const [
        CalculatorInput(
          'sampleMass',
          '取样干重',
          MiningUnit.gram,
          basis: InputBasis.dry,
        ),
        CalculatorInput(
          'oversizeMass',
          '筛上物干重',
          MiningUnit.gram,
          basis: InputBasis.dry,
        ),
      ],
      (m) => calculateSingleSieveFineness(
        sampleMass: m['sampleMass']!,
        oversizeMass: m['oversizeMass']!,
      ),
    ),
  ],
};

final Map<String, Calculator> _calculatorsById = {
  for (final group in calculatorGroups.values)
    for (final calculator in group) calculator.id: calculator,
  conversionCalculator.id: conversionCalculator,
  'unit.mass': conversionCalculator,
};

Calculator? calculatorForId(String id) => _calculatorsById[id];

final _indexedInputPattern = RegExp(
  r'^(aperture|passing|mesh|effectiveAperture|apertureOverride|productMass|productGrade|selectedProduct)([0-9]+)$',
);
final _labRowPattern = RegExp(
  r'^(streamDrySolids|streamFraction|batchName|batchMass|batchMainGrade|batchSubGrade|batchSelected|batchRole|batchCompName|batchCompImpurity|stageName|stageVolume)(\d+)$',
);
final _batchGradeV2LabelPattern = RegExp(r'^batchGrade_p(\d+)_c(\d+)$');

String recordedInputLabel(String id, Calculator? calculator) {
  for (final input in calculator?.inputs ?? const <CalculatorInput>[]) {
    if (input.id == id) return input.label;
  }
  final indexed = _indexedInputPattern.firstMatch(id);
  if (indexed != null) {
    final index = indexed.group(2);
    return switch (indexed.group(1)) {
      'aperture' => '筛孔尺寸 $index',
      'passing' => '累计筛下率 $index',
      'mesh' => '筛网目数 $index',
      'effectiveAperture' => '实际采用的筛孔尺寸 $index',
      'apertureOverride' => '手动填写的筛孔尺寸 $index',
      'productMass' => '产品 $index 干质量',
      'productGrade' => '产品 $index 品位',
      _ => '产品 $index 计入分子',
    };
  }
  final gradeV2 = _batchGradeV2LabelPattern.firstMatch(id);
  if (gradeV2 != null) {
    return '产品 ${gradeV2[1]} 组分 ${gradeV2[2]} 品位';
  }
  final labRow = _labRowPattern.firstMatch(id);
  if (labRow != null) {
    final index = labRow[2];
    return switch (labRow[1]) {
      'streamDrySolids' => '第 $index 股干固体质量',
      'streamFraction' => '第 $index 股固体质量分数',
      'batchName' => '产品 $index 名称',
      'batchMass' => '产品 $index 质量',
      'batchMainGrade' => '产品 $index 主元素品位',
      'batchSubGrade' => '产品 $index 副元素品位',
      'batchRole' => '产品 $index 类别',
      'batchCompName' => '组分 $index 名称',
      'batchCompImpurity' => '组分 $index 杂质标记',
      'stageName' => '第 $index 段加药点',
      'stageVolume' => '第 $index 段溶液体积',
      _ => '产品 $index 计入精矿合并',
    };
  }
  return switch (id) {
    'expression' => '算式',
    'ans' => '引用 Ans',
    'source' || 'mass' => '原数值',
    'conversionKind' => '换算类别',
    'targetUnit' => '目标单位',
    'recoveryBasis' => '回收率分母来源',
    'solveTarget' => '求解目标',
    'solutionVolume' => '药剂溶液体积',
    'originalOreMass' => '干原矿质量',
    'originalOreGrade' => '原矿品位',
    'conversionMode' => '粒径换算方式',
    'flaskMode' => '矿浆密度来源',
    'rapidSieveMode' => '满水壶重来源',
    'slurryMode' => '计算方式',
    'liquidSolidRatio' => '液固比',
    'mainComponent' => '主元素名称',
    'subComponent' => '副/杂质元素名称',
    'batchCompCount' => '组分数量',
    'sourceMesh' => '筛网目数',
    'sourceApertureOverride' => '手动填写的筛孔尺寸',
    'sourceEffectiveAperture' => '实际采用的筛孔尺寸',
    'mesh' => '筛网目数',
    'aperture' => '筛孔尺寸',
    _ => id,
  };
}

String recordedResultLabel(
  String id,
  Map<String, RecordedInput> inputs,
  Calculator? calculator,
) {
  if (id == 'mass' && calculator == conversionCalculator) return '';
  if (id != 'value') return id;
  return switch (inputs['recoveryBasis']?.raw) {
    '作业给矿' => '作业回收率',
    '原矿' => '原矿回收率',
    _ when inputs['conversionMode']?.raw == '尺寸查目数' => '对应目数',
    _ => '',
  };
}

String primaryResultLabel(
  MapEntry<String, RecordedResult> primary,
  CalculationSnapshot snapshot,
  Calculator? calculator,
) {
  final title = calculator?.title ?? snapshot.formulaId;
  if (snapshot.formulaId == d80Calculator.id &&
      snapshot.formulaVersion == '1' &&
      primary.key == 'value') {
    return 'D80';
  }
  if (snapshot.formulaId == 'component_grade' &&
      primary.value.basis.isNotEmpty) {
    return '${primary.value.basis} $title';
  }
  final label = recordedResultLabel(primary.key, snapshot.inputs, calculator);
  return label.isEmpty ? title : label;
}
