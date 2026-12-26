import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../application/record_repository.dart';
import 'calculator_catalog.dart';
import 'calculator_particle_input.dart';

typedef CalculatorGuide = ({
  String description,
  String inputs,
  String result,
  Map<String, RecordedInput>? example,
});

RecordedInput _quantity(String raw, MiningUnit unit, [String basis = '']) =>
    (raw: raw, unit: unit.symbol, basis: basis);
RecordedInput _dryMass(String raw) =>
    _quantity(raw, MiningUnit.kilogram, dryMassBasis);
RecordedInput _cuGrade(String raw) => _quantity(raw, MiningUnit.percent, 'Cu');
RecordedInput _choice(String raw) => (raw: raw, unit: '', basis: '');

Map<String, RecordedInput> _example(Map<String, RecordedInput> inputs) =>
    Map.unmodifiable(inputs);

final calculatorGuides = Map<String, CalculatorGuide>.unmodifiable({
  'dry_mass_yield': (
    description: '用干产品质量除以同批次干给矿质量。',
    inputs: '干给矿 100 kg，干产品 25 kg',
    result: '干基产率 25%',
    example: _example({'feed': _dryMass('100'), 'product': _dryMass('25')}),
  ),
  'component_grade': (
    description: '用目标组分质量除以干样质量。组分名称选填。',
    inputs: '干样 100 kg，目标组分 2 kg',
    result: '干基品位 2%',
    example: _example({
      'drySampleMass': _dryMass('100'),
      'componentMass': _quantity('2', MiningUnit.kilogram),
    }),
  ),
  'contained_component_mass': (
    description: '用干样质量乘以对应组分的干基品位。组分名称选填。',
    inputs: '干样 100 kg，Cu 干基品位 2%',
    result: 'Cu 质量 2 kg',
    example: _example({
      'drySampleMass': _dryMass('100'),
      'grade': _cuGrade('2'),
    }),
  ),
  'metal_recovery': (
    description: '用干产品的组分质量除以作业给矿或原矿中的同组分质量。',
    inputs: '目标组分 Cu\n作业干给矿 100 kg，品位 2%\n干产品 25 kg，品位 5%',
    result: '作业回收率 62.5%',
    example: _example({
      'recoveryBasis': _choice(recoveryBasisLabel(RecoveryBasis.operationFeed)),
      'feedMass': _dryMass('100'),
      'feedGrade': _cuGrade('2'),
      'productMass': _dryMass('25'),
      'productGrade': _cuGrade('5'),
    }),
  ),
  'product_recovery': (
    description: '录入同批次全部最终产品（含尾矿），用所勾选产品的组分总量除以全部产品的同组分总量。',
    inputs: '精矿 25 kg，Cu 品位 5%，勾选\n尾矿 75 kg，Cu 品位 1%，未勾选',
    result: '全部产品基准回收率 62.5%',
    example: _example({
      'productMass1': _dryMass('25'),
      'productGrade1': _cuGrade('5'),
      'selectedProduct1': _choice('是'),
      'productMass2': _dryMass('75'),
      'productGrade2': _cuGrade('1'),
      'selectedProduct2': _choice('否'),
    }),
  ),
  'weighted_grade': (
    description: '将各干产品的同组分质量相加，再除以干产品总质量。',
    inputs: '产品一 2 kg，Cu 品位 10%\n产品二 8 kg，Cu 品位 5%',
    result: 'Cu 加权品位 6%\n干产品总质量 10 kg，Cu 质量 0.6 kg',
    example: _example({
      'productMass1': _dryMass('2'),
      'productGrade1': _cuGrade('10'),
      'productMass2': _dryMass('8'),
      'productGrade2': _cuGrade('5'),
    }),
  ),
  'batch_test_balance': (
    description: '支持动态多组分与产品三态标记（未标记/精矿/尾矿），零标记直出全表与合计，反算原矿指标。',
    inputs: '组分 S、Zn（杂质）\n粗Ⅰk 150 g（精矿），S 44%，Zn 0.12%\n粗Ⅱk 50 g（精矿），S 40%，Zn 0.16%\n尾矿 X 200 g（尾矿），S 7%，Zn 0.34%',
    result: '精矿产率 50%，精矿 S 品位 43%、回收率 86%，Zn 品位降幅 44.681%。',
    example: _example({
      'batchCompCount': _choice('2'),
      'batchCompName1': _choice('S'),
      'batchCompImpurity1': _choice('否'),
      'batchCompName2': _choice('Zn'),
      'batchCompImpurity2': _choice('是'),
      for (final (index, name, role, mass, sGrade, znGrade) in const [
        (1, '粗Ⅰk', '精矿', '150', '44', '0.12'),
        (2, '粗Ⅱk', '精矿', '50', '40', '0.16'),
        (3, '尾矿 X', '尾矿', '200', '7', '0.34'),
      ]) ...{
        'batchName$index': _choice(name),
        'batchRole$index': _choice(role),
        'batchMass$index': _quantity(mass, MiningUnit.gram, dryMassBasis),
        'batchGrade_p${index}_c1': _quantity(sGrade, MiningUnit.percent, 'S'),
        'batchGrade_p${index}_c2': _quantity(znGrade, MiningUnit.percent, 'Zn'),
      },
    }),
  ),
  'three_grade': (
    description: '按给矿、精矿和尾矿中同一组分的干基品位求精矿产率、回收率与富集比。',
    inputs: 'Cu 干基品位：给矿 4%，精矿 10%，尾矿 2%',
    result: '精矿产率 25%，精矿回收率 62.5%，富集比 2.5',
    example: _example({
      'feedGrade': _cuGrade('4'),
      'concentrateGrade': _cuGrade('10'),
      'tailingsGrade': _cuGrade('2'),
    }),
  ),
  'yield_grade_recovery': (
    description: '围绕 ε = γ × β ÷ α，已知任意三项求第四项，并同步计算富集比。',
    inputs: '目标组分 Fe\n给矿品位 30%，精矿品位 65%，精矿回收率 78%',
    result: '精矿产率 36%，富集比 2.167',
    example: _example({
      'solveTarget': _choice(
        yieldGradeRecoveryTargetLabel(YieldGradeRecoveryTarget.yieldRate),
      ),
      'feedGrade': _quantity('30', MiningUnit.percent, 'Fe'),
      'concentrateGrade': _quantity('65', MiningUnit.percent, 'Fe'),
      'recovery': _quantity('78', MiningUnit.percent),
    }),
  ),
  'net_mass': (
    description: '先将毛重和皮重换为同一单位，再用毛重减去皮重。',
    inputs: '毛重 58.3 g，皮重 0.03 kg',
    result: '净重 28.3 g',
    example: _example({
      'grossMass': _quantity('58.3', MiningUnit.gram),
      'tareMass': _quantity('0.03', MiningUnit.kilogram),
    }),
  ),
  'moisture_from_wet_dry': (
    description: '将湿样烘干至恒重，用蒸去的水分质量除以湿样总质量得湿基含水率。',
    inputs: '湿样 100 g，烘干干样 92 g',
    result: '湿基含水率 8%，水分质量 8 g',
    example: _example({
      'wetMass': _quantity('100', MiningUnit.gram, wetMassBasis),
      'dryMass': _quantity('92', MiningUnit.gram, dryMassBasis),
    }),
  ),
  'dry_mass_from_moisture': (
    description: '湿基含水率以湿样总质量为分母，湿样质量扣除水的质量即得干重。',
    inputs: '湿样 100 kg，湿基含水率 8%',
    result: '干重 92 kg',
    example: _example({
      'wetMass': _quantity('100', MiningUnit.kilogram, wetMassBasis),
      'moisture': _quantity('8', MiningUnit.percent, wetMassBasis),
    }),
  ),
  'reagent_mass_from_volume': (
    description: '按质量体积百分浓度和配制后的溶液总体积求药剂组分质量。',
    inputs: '浓度 3% (m/V)，溶液终体积 50 mL',
    result: '药剂组分质量 1.5 g',
    example: _example({
      'concentration': _quantity('3', MiningUnit.percentMassVolume),
      'finalVolume': _quantity('50', MiningUnit.millilitre),
    }),
  ),
  'final_volume_from_mass': (
    description: '按药剂组分质量和目标浓度求配制后的溶液总体积。',
    inputs: '药剂组分 1.5 g，浓度 3% (m/V)',
    result: '溶液终体积 50 mL',
    example: _example({
      'reagentMass': _quantity('1.5', MiningUnit.gram),
      'concentration': _quantity('3', MiningUnit.percentMassVolume),
    }),
  ),
  'mass_volume_percent': (
    description: '以每 100 mL 最终溶液所含的药剂组分克数表示浓度。',
    inputs: '药剂组分 1.5 g，溶液终体积 50 mL',
    result: '质量体积百分浓度 3% (m/V)',
    example: _example({
      'reagentMass': _quantity('1.5', MiningUnit.gram),
      'finalVolume': _quantity('50', MiningUnit.millilitre),
    }),
  ),
  'reagent_mass_from_fraction': (
    description: '用溶液总质量乘以药剂质量分数。',
    inputs: '溶液总质量 20 kg，药剂质量分数 5%',
    result: '药剂组分质量 1000 g',
    example: _example({
      'solutionMass': _quantity('20', MiningUnit.kilogram),
      'massFraction': _quantity('5', MiningUnit.percent),
    }),
  ),
  'reagent_consumption': (
    description: '用干矿质量乘以每吨干矿的药剂用量。',
    inputs: '干矿 2 t，药剂单耗 500 g/t',
    result: '药剂用量 1000 g',
    example: _example({
      'dryOreMass': _quantity('2', MiningUnit.tonne, dryMassBasis),
      'dosage': _quantity('500', MiningUnit.gramsPerDryTonne),
    }),
  ),
  'dosage_from_volume': (
    description: '先将单段或多段加药体积合计并由溶液浓度算出药剂总质量，再除以干矿质量。',
    inputs: '溶液 4000 mL，浓度 5% (m/V)，干矿 2 t',
    result: '干矿单耗 100 g/t',
    example: _example({
      'solutionVolume': _quantity('4000', MiningUnit.millilitre),
      'concentration': _quantity('5', MiningUnit.percentMassVolume),
      'dryOreMass': _quantity('2', MiningUnit.tonne, dryMassBasis),
    }),
  ),
  'volume_from_dosage': (
    description: '先由干矿质量和单耗算出药剂组分用量，再按溶液浓度换算体积。',
    inputs: '干矿 2 t，单耗 100 g/t，浓度 5% (m/V)',
    result: '药剂溶液体积 4000 mL',
    example: _example({
      'dryOreMass': _quantity('2', MiningUnit.tonne, dryMassBasis),
      'dosage': _quantity('100', MiningUnit.gramsPerDryTonne),
      'concentration': _quantity('5', MiningUnit.percentMassVolume),
    }),
  ),
  'slurry_solids_fraction': (
    description: '用干固体质量除以干固体与液体的合计质量。',
    inputs: '干固体 60 kg，液体 40 kg',
    result: '固体质量分数 60%',
    example: _example({
      'drySolidsMass': _dryMass('60'),
      'liquidMass': _quantity('40', MiningUnit.kilogram),
    }),
  ),
  'slurry_density': (
    description: '用矿浆总质量除以同一份矿浆的实测总体积。',
    inputs: '矿浆总质量 100 kg，实测总体积 0.05 m³',
    result: '矿浆密度 2000 kg/m³',
    example: _example({
      'slurryMass': _quantity('100', MiningUnit.kilogram),
      'slurryVolume': _quantity('0.05', MiningUnit.cubicMetre),
    }),
  ),
  'slurry_density_flask': (
    description: '按固液两相体积加和计算。液体密度留空时按纯水 1 g/cm³ 计算。',
    inputs: '矿石真密度 3 g/cm³，壶容积 1000 mL，空壶 200 g，满壶 1700 g',
    result: '固体质量分数 50%，矿浆密度 1500 kg/m³，固体质量浓度 750 kg/m³，液固比 1',
    example: _example({
      'flaskMode': (raw: DensityFlaskMode.weighing.label, unit: '', basis: ''),
      'solidDensity': _quantity('3', MiningUnit.densityGcm3),
      'flaskVolume': _quantity('1000', MiningUnit.millilitre),
      'emptyFlaskMass': _quantity('200', MiningUnit.gram),
      'filledFlaskMass': _quantity('1700', MiningUnit.gram),
    }),
  ),
  'solids_mass_concentration': (
    description: '用固体质量分数乘以同一份矿浆的密度，得到单位矿浆体积中的干固体质量。',
    inputs: '固体质量分数 60%，矿浆密度 2000 kg/m³',
    result: '固体质量浓度 1200 kg/m³',
    example: _example({
      'solidsFraction': _quantity('60', MiningUnit.percent),
      'slurryDensity': _quantity('2000', MiningUnit.densityKgM3),
    }),
  ),
  'solids_fraction_from_concentration': (
    description: '用固体质量浓度除以同一份矿浆的密度。',
    inputs: '固体质量浓度 1200 kg/m³，矿浆密度 2000 kg/m³',
    result: '固体质量分数 60%',
    example: _example({
      'solidsConcentration': _quantity('1200', MiningUnit.concentrationKgM3),
      'slurryDensity': _quantity('2000', MiningUnit.densityKgM3),
    }),
  ),
  'slurry_water_adjustment': (
    description: '保持干固体质量，计算达到目标质量分数所需的水量和调整量。',
    inputs: '干固体 60 kg，现有水 20 kg，目标固体质量分数 60%',
    result: '目标水量 40 kg，应加水 20 kg',
    example: _example({
      'drySolidsMass': _dryMass('60'),
      'currentWaterMass': _quantity('20', MiningUnit.kilogram),
      'targetSolidsFraction': _quantity('60', MiningUnit.percent),
    }),
  ),
  'slurry_pulp_properties': (
    description: '由干固体质量与固体质量分数或液固比反算矿浆总质量。填写矿石真密度可同时求体积和理论密度。',
    inputs: '干固体 450 g，固体质量分数 40%',
    result: '矿浆总质量 1125 g，含水量 675 g，液固比 1.5。',
    example: _example({
      'slurryMode': _choice('按固体质量分数'),
      'drySolidsMass': _quantity('450', MiningUnit.gram, dryMassBasis),
      'solidsFraction': _quantity('40', MiningUnit.percent),
    }),
  ),
  'slurry_mixing': (
    description: '先按各股固体质量分数算出水量，再合计干固体和全部水量。',
    inputs: '第 1 股 60 kg 干固体、60% 固体质量分数\n第 2 股 40 kg 干固体、40% 固体质量分数',
    result: '合流固体质量分数 50%，总干固体 100 kg，总水量 100 kg，矿浆总质量 200 kg，液固比 1。',
    example: _example({
      'streamDrySolids1': _dryMass('60'),
      'streamFraction1': _quantity('60', MiningUnit.percent),
      'streamDrySolids2': _dryMass('40'),
      'streamFraction2': _quantity('40', MiningUnit.percent),
    }),
  ),
  'single_sieve_fineness': (
    description: '从取样干重扣除筛上物干重，求筛下物质量和筛下细度。',
    inputs: '取样干重 200 g，筛上物干重 48 g',
    result: '筛下细度 76%，筛上产率 24%，筛下物质量 152 g。',
    example: _example({
      'sampleMass': _quantity('200', MiningUnit.gram, dryMassBasis),
      'oversizeMass': _quantity('48', MiningUnit.gram, dryMassBasis),
    }),
  ),
  'particle_size_d80': (
    description:
        '可选 D10、D50、D80、D90 或输入大于 0%、小于 100% 的任意目标。'
        '两档夹住目标时按筛孔对数插值。',
    inputs: '目标 80%\n200 目，累计筛下率 80%\n100 目，累计筛下率 92%',
    result: 'D80 为 74 μm，对应 200 目',
    example: _example({
      'targetPassing': _quantity('80', MiningUnit.percent),
      'mesh1': (raw: '200', unit: '目', basis: ''),
      'passing1': _quantity('80', MiningUnit.percent),
      'mesh2': (raw: '100', unit: '目', basis: ''),
      'passing2': _quantity('92', MiningUnit.percent),
    }),
  ),
  'rapid_sieve_fineness': (
    description: '湿筛后回收全部筛上物并补水定容。用筛前、筛后的总重与满水壶重比较，估算当前筛孔的筛下细度。',
    inputs:
        '满水壶重 600 g，筛前矿浆＋壶总重 800 g，筛上补水＋壶总重 650 g。'
        '\n也可输入壶容积 500 mL 和空壶重 100 g，由清水密度 1 g/mL 推算满水壶重。',
    result: '筛下细度 75%，筛上产率 25%。',
    example: _example({
      'rapidSieveMode': _choice(RapidSieveMode.measured.label),
      'waterFilledMass': _quantity('600', MiningUnit.gram),
      'beforeScreeningMass': _quantity('800', MiningUnit.gram),
      'retainedFilledMass': _quantity('650', MiningUnit.gram),
    }),
  ),
  'unit_conversion': (
    description: '在同类物理量内换算单位。粒径还支持目数转尺寸，以及按唯一对应的筛孔尺寸查目数。',
    inputs: '带入：粒径 0.1 mm，目标单位 μm\n也可手动试算：筛孔 200 目，目标单位 μm',
    result: '0.1 mm = 100 μm\n200 目 = 74 μm，74 μm 对应 200 目',
    example: _example({
      'conversionKind': _choice(QuantityKind.particleSize.label),
      'conversionMode': _choice(ParticleConversionMode.dimensions.label),
      'source': _quantity('0.1', MiningUnit.millimetre),
      'targetUnit': _choice(MiningUnit.micrometre.symbol),
    }),
  ),
  'general_calculator': (
    description: '使用内置键盘进行四则运算、百分比、幂次与科学函数计算，或用 Ans 引用上次结果。',
    inputs: '输入 0.1 + 0.2，按 = 确认；展开科学键盘可使用三角函数与对数。',
    result: '得到精确结果 0.3，可手动保存到历史。',
    example: null,
  ),
  'unit_handbook': (
    description: '查阅质量、粒径和质量浓度等 7 类物理量及其 22 个单位。',
    inputs: '打开质量浓度，查阅 % (m/V)',
    result: '3% (m/V) 表示每 100 mL 最终溶液含 3 g 指定组分。',
    example: null,
  ),
});

class CalculatorGuidePanel extends StatelessWidget {
  const CalculatorGuidePanel({
    required this.guide,
    required this.controller,
    this.onFill,
    super.key,
  });

  final CalculatorGuide guide;
  final ExpansibleController controller;
  final VoidCallback? onFill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final surface = colors.surfaceContainerLow;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
    );
    return ExpansionTile(
      controller: controller,
      shape: shape,
      collapsedShape: shape,
      backgroundColor: surface,
      collapsedBackgroundColor: surface,
      collapsedTextColor: colors.onSurface,
      textColor: colors.onSurface,
      collapsedIconColor: colors.primary,
      iconColor: colors.primary,
      tilePadding: const EdgeInsets.symmetric(horizontal: 14),
      childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      leading: Icon(Icons.menu_book_outlined, size: 20, color: colors.primary),
      title: Text(
        '算例／用法',
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      children: [
        Text(
          guide.description,
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        Text(
          '填写示例',
          style: theme.textTheme.labelMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        Text(guide.inputs),
        const SizedBox(height: 8),
        Text(
          '预期结果',
          style: theme.textTheme.labelMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        Text(
          guide.result,
          style: theme.textTheme.titleSmall?.copyWith(color: colors.primary),
        ),
        if (guide.example != null) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              onPressed: onFill,
              icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
              label: const Text('带入算例'),
            ),
          ),
        ],
      ],
    );
  }
}
