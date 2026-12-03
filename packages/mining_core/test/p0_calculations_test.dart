import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

const kg = MiningUnit.kilogram;
const g = MiningUnit.gram;
const percent = MiningUnit.percent;
const fraction = MiningUnit.fraction;
const density = MiningUnit.densityGcm3;

Measurement dry(double value, [MiningUnit unit = kg]) =>
    Measurement(value, unit, basis: dryMassBasis);
Measurement grade(double value) => Measurement(value, percent);

Matcher formulaError(FormulaError code, String parameter) => throwsA(
  isA<FormulaException>()
      .having((error) => error.code, 'code', code)
      .having((error) => error.parameter, 'parameter', parameter),
);

final incompatibleUnit = throwsA(
  isA<UnitException>().having(
    (error) => error.code,
    'code',
    UnitError.incompatibleUnits,
  ),
);

double output(FormulaResult result, String label) =>
    result.additionalValues[label]!.value;
double scalar(FormulaResult result, String label) =>
    result.additionalScalars[label]!.value;

BatchTestProduct product(
  double mass,
  double main, {
  String name = '',
  double? sub,
  MiningUnit unit = g,
  bool gross = false,
}) => (
  name: name,
  mass: gross ? Measurement(mass, unit) : dry(mass, unit),
  mainGrade: grade(main),
  subGrade: sub == null ? null : grade(sub),
);

void main() {
  test(
    'dried slurry sample uses its weighed unit and handles both endpoints',
    () {
      final result = calculateSlurrySolidsFromTotal(
        drySolidsMass: dry(0.45),
        slurryMass: Measurement(1125, g),
      );
      expect(result.formulaId, 'slurry_solids_fraction');
      expect(result.formulaVersion, '2');
      expect(result.value.value, 40);
      expect(result.additionalValues['含水量']!.unit, g);
      expect(output(result, '含水量'), 675);
      expect(scalar(result, '液固比'), 1.5);
      final dryLimit = calculateSlurrySolidsFromTotal(
        drySolidsMass: dry(1001, g),
        slurryMass: Measurement(1.001, kg),
      );
      expect(dryLimit.value.value, 100);
      expect(scalar(dryLimit, '液固比'), 0);
      final wetLimit = calculateSlurrySolidsFromTotal(
        drySolidsMass: dry(0),
        slurryMass: Measurement(1, kg),
      );
      expect(wetLimit.value.value, 0);
      expect(wetLimit.additionalScalars, isEmpty);
      expect(wetLimit.notes.single, contains('液固比无定义'));
    },
  );

  test('dried slurry validates total, basis and exact overage', () {
    FormulaResult solve(Measurement solids, Measurement total) =>
        calculateSlurrySolidsFromTotal(
          drySolidsMass: solids,
          slurryMass: total,
        );
    expect(
      () => solve(dry(0), Measurement(0, kg)),
      formulaError(FormulaError.zeroDenominator, 'slurryMass'),
    );
    expect(
      () => solve(dry(1.0010000000000001), Measurement(1001, g)),
      formulaError(FormulaError.productExceedsFeed, 'drySolidsMass'),
    );
    expect(
      () => solve(Measurement(1, kg), Measurement(2, kg)),
      formulaError(FormulaError.invalidBasis, 'drySolidsMass'),
    );
    expect(
      () => solve(dry(1), Measurement(2, MiningUnit.litre)),
      incompatibleUnit,
    );
  });

  test(
    'fraction water adjustment distinguishes add, remove and exact equality',
    () {
      FormulaResult solve(Measurement current, Measurement target) =>
          calculateSlurryWaterAdjustmentByFraction(
            drySolidsMass: dry(60000, g),
            currentSolidsFraction: current,
            targetSolidsFraction: target,
          );
      final add = solve(Measurement(0.6, fraction), grade(50));
      expect(add.formulaVersion, '2');
      expect(add.value.value, 60);
      expect(output(add, '当前水量'), 40);
      expect(output(add, '需加水量'), 20);
      final remove = solve(grade(50), Measurement(0.6, fraction));
      expect(output(remove, '需减水量'), 20);
      expect(output(solve(grade(60), Measurement(0.6, fraction)), '需调整水量'), 0);
      final close = solve(grade(60), grade(60.00000000000001));
      expect(output(close, '需减水量'), greaterThan(0));
    },
  );

  test(
    'fraction water adjustment validates both denominators and dry basis',
    () {
      FormulaResult solve(
        Measurement mass,
        Measurement current,
        Measurement target,
      ) => calculateSlurryWaterAdjustmentByFraction(
        drySolidsMass: mass,
        currentSolidsFraction: current,
        targetSolidsFraction: target,
      );
      expect(
        () => solve(dry(1), grade(0), grade(40)),
        formulaError(FormulaError.zeroDenominator, 'currentSolidsFraction'),
      );
      expect(
        () => solve(dry(1), grade(40), grade(0)),
        formulaError(FormulaError.zeroDenominator, 'targetSolidsFraction'),
      );
      expect(
        () => solve(dry(0), grade(40), grade(40)),
        formulaError(FormulaError.nonPositiveValue, 'drySolidsMass'),
      );
      expect(
        () => solve(Measurement(1, kg), grade(40), grade(40)),
        formulaError(FormulaError.invalidBasis, 'drySolidsMass'),
      );
    },
  );

  test('pulp modes agree and optional phases use physical volume', () {
    final byFraction = calculateSlurryPulpProperties(
      drySolidsMass: dry(450, g),
      solidsFraction: grade(40),
      liquidDensity: Measurement(0, density),
    );
    expect(byFraction.value.unit, g);
    expect(byFraction.value.value, 1125);
    expect(output(byFraction, '含水量'), 675);
    expect(scalar(byFraction, '液固比'), 1.5);
    expect(byFraction.additionalValues.containsKey('矿浆总体积'), isFalse);
    final byRatio = calculateSlurryPulpProperties(
      drySolidsMass: dry(450, g),
      liquidSolidRatio: 1.5,
      solidDensity: Measurement(3, density),
    );
    expect(byRatio.value.value, 1125);
    expect(output(byRatio, '固体质量分数'), 40);
    expect(output(byRatio, '矿浆总体积'), 0.000825);
    expect(output(byRatio, '理论矿浆密度'), closeTo(1.125 / 0.000825, 1e-12));
    expect(byRatio.notes.single, contains('无夹气'));
    final dryPulp = calculateSlurryPulpProperties(
      drySolidsMass: dry(3),
      liquidSolidRatio: 0,
      solidDensity: Measurement(3, density),
    );
    expect(output(dryPulp, '固体质量分数'), 100);
    expect(output(dryPulp, '含水量'), 0);
    expect(output(dryPulp, '理论矿浆密度'), 3000);
  });

  test(
    'pulp validates mode, positive fraction and participating densities',
    () {
      expect(
        () => calculateSlurryPulpProperties(drySolidsMass: dry(1)),
        throwsArgumentError,
      );
      expect(
        () => calculateSlurryPulpProperties(
          drySolidsMass: dry(1),
          solidsFraction: grade(0),
        ),
        formulaError(FormulaError.zeroDenominator, 'solidsFraction'),
      );
      expect(
        () => calculateSlurryPulpProperties(
          drySolidsMass: dry(1),
          liquidSolidRatio: -1,
        ),
        throwsA(
          isA<UnitException>().having(
            (error) => error.code,
            'code',
            UnitError.negativeValue,
          ),
        ),
      );
      for (final (solid, liquid, parameter) in [
        (0.0, 1.0, 'solidDensity'),
        (3.0, 0.0, 'liquidDensity'),
      ]) {
        expect(
          () => calculateSlurryPulpProperties(
            drySolidsMass: dry(1),
            liquidSolidRatio: 1,
            solidDensity: Measurement(solid, density),
            liquidDensity: Measurement(liquid, density),
          ),
          formulaError(FormulaError.nonPositiveValue, parameter),
        );
      }
    },
  );

  test(
    'slurry mixing adds exact water quantities and optional phase results',
    () {
      final result = calculateSlurryMixing(
        streams: [
          (drySolidsMass: dry(60000, g), solidsFraction: grade(60)),
          (drySolidsMass: dry(40), solidsFraction: Measurement(0.4, fraction)),
          (drySolidsMass: dry(0), solidsFraction: grade(13)),
        ],
        solidDensity: Measurement(3, density),
        liquidDensity: Measurement(2, density),
      );
      expect(result.value.value, 50);
      expect(output(result, '总干固体质量'), 100);
      expect(output(result, '总水量'), 100);
      expect(output(result, '矿浆总质量'), 200);
      expect(scalar(result, '混合液固比'), 1);
      expect(output(result, '合流矿浆总体积'), 1 / 12);
      expect(output(result, '合流矿浆密度'), 2400);
    },
  );

  test('slurry mixing validates streams, zero solids and dilution', () {
    expect(
      () => calculateSlurryMixing(streams: []),
      formulaError(FormulaError.emptyProducts, 'streams'),
    );
    expect(
      () => calculateSlurryMixing(
        streams: [(drySolidsMass: dry(0), solidsFraction: grade(50))],
      ),
      formulaError(FormulaError.zeroDenominator, 'totalDrySolidsMass'),
    );
    expect(
      () => calculateSlurryMixing(
        streams: [(drySolidsMass: dry(1), solidsFraction: grade(0))],
      ),
      formulaError(FormulaError.zeroDenominator, 'streams.0.solidsFraction'),
    );
    expect(
      () => calculateSlurryMixing(
        streams: [
          (drySolidsMass: Measurement(1, kg), solidsFraction: grade(50)),
        ],
      ),
      formulaError(FormulaError.invalidBasis, 'streams.0.drySolidsMass'),
    );
  });

  test(
    'batch zinc example calculates selected grades, recovery and reduction',
    () {
      final result = calculateBatchTestBalance(
        mainComponent: ' S ',
        subComponent: 'Zn',
        products: [
          product(150, 44, name: '粗Ⅰk', sub: 0.12),
          product(0.05, 40, name: '粗Ⅱk', sub: 0.16, unit: kg),
          product(200, 7, sub: 0.34),
        ],
        selectedIndices: {0, 1},
      );
      expect(result.value.value, 50);
      expect(output(result, '合计干重'), 400);
      expect(output(result, '精矿干重'), 200);
      expect(output(result, '精矿 S 品位'), 43);
      expect(output(result, '反算原矿 S 品位'), 25);
      expect(output(result, '精矿 S 回收率'), 86);
      expect(output(result, '精矿 S 质量'), 86);
      expect(output(result, '全部产品 S 总质量'), 100);
      expect(scalar(result, 'S 富集比'), 1.72);
      expect(output(result, '精矿 Zn 品位'), 0.13);
      expect(output(result, '反算原矿 Zn 品位'), 0.235);
      expect(output(result, 'Zn 品位降幅'), closeTo(44.68085106382979, 1e-13));
      expect(result.steps, contains(startsWith('产品 3：净干重')));
      expect(result.steps, contains(contains('粗Ⅰk：净干重 150.0 g')));
      expect(
        result.stepQuantities,
        containsAll([(value: 150.0, unit: 'g'), (value: 37.5, unit: '%')]),
      );
      expect(
        result.stepQuantities.any(
          (quantity) =>
              quantity.unit == '%' &&
              quantity.value > 19.14 &&
              quantity.value < 19.15,
        ),
        isTrue,
      );
      expect(result.steps, contains(contains('S 分配率 66.0 %')));
      expect(result.steps, contains(contains('Zn 分配率')));
    },
  );

  test('batch steps handle single-element and zero-component undefined distribution', () {
    final zeroMain = calculateBatchTestBalance(
      mainComponent: 'Cu',
      products: [product(1, 0), product(3, 0)],
      selectedIndices: {0},
    );
    expect(
      zeroMain.steps.where((step) => step.contains('Cu 分配率 无定义')),
      hasLength(2),
    );

    final singleElement = calculateBatchTestBalance(
      mainComponent: 'Cu',
      products: [product(1, 10), product(3, 10)],
      selectedIndices: {0},
    );
    expect(singleElement.steps, contains(contains('Cu 分配率 25.0 %')));
    expect(singleElement.steps.any((step) => step.contains('Zn')), isFalse);
  });

  test(
    'batch tare subtracts exact mixed-unit mass and tolerates zero main',
    () {
      final products = [
        product(1.001, 0, sub: 10, unit: kg, gross: true),
        product(1002, 0, sub: 0, gross: true),
      ];
      final result = calculateBatchTestBalance(
        mainComponent: 'Cu',
        subComponent: 'Zn',
        uniformTare: Measurement(1000, g),
        products: products,
        selectedIndices: {0},
      );
      expect(result.additionalValues['精矿干重']!.unit, kg);
      expect(output(result, '精矿干重'), 0.001);
      expect(output(result, '合计干重'), 0.003);
      expect(result.additionalValues.containsKey('精矿 Cu 回收率'), isFalse);
      expect(result.notes.first, contains('回收率与富集比无定义'));
      expect(scalar(result, 'Zn 富集比'), 3);
      expect(result.additionalValues.containsKey('Zn 品位降幅'), isFalse);
      expect(result.notes.last, contains('未发生品位降幅'));
    },
  );

  test('batch zero decrease is meaningful and single-element mode works', () {
    final products = [product(1, 10, sub: 2), product(2, 20, sub: 2)];
    final single = calculateBatchTestBalance(
      mainComponent: 'Cu',
      products: products,
      selectedIndices: {0},
    );
    expect(
      single.additionalValues.keys.any((label) => label.contains('Zn')),
      isFalse,
    );
    expect(output(single, '精矿 Cu 回收率'), 20);
    final dual = calculateBatchTestBalance(
      mainComponent: 'Cu',
      subComponent: 'Zn',
      products: products,
      selectedIndices: {0},
    );
    expect(output(dual, 'Zn 品位降幅'), 0);
  });

  test('batch validates names, rows, selection, tare and denominators', () {
    final rows = [product(1, 5)];
    FormulaResult solve({
      String main = 'S',
      String? sub,
      List<BatchTestProduct>? products,
      Set<int> selected = const {0},
      Measurement? tare,
    }) => calculateBatchTestBalance(
      mainComponent: main,
      subComponent: sub,
      products: products ?? rows,
      selectedIndices: selected,
      uniformTare: tare,
    );
    expect(
      () => solve(main: ' '),
      formulaError(FormulaError.invalidBasis, 'mainComponent'),
    );
    expect(
      () => solve(sub: 's'),
      formulaError(FormulaError.invalidBasis, 'subComponent'),
    );
    expect(
      () => solve(sub: 'Zn'),
      formulaError(FormulaError.invalidBasis, 'products.0.subGrade'),
    );
    expect(
      () => solve(products: []),
      formulaError(FormulaError.emptyProducts, 'products'),
    );
    for (final indices in <Set<int>>[
      {},
      {-1},
      {1},
    ]) {
      expect(
        () => solve(selected: indices),
        formulaError(FormulaError.invalidProductSelection, 'selectedProducts'),
      );
    }
    expect(
      () => solve(products: [product(0, 5)]),
      formulaError(FormulaError.zeroDenominator, 'products'),
    );
    expect(
      () => solve(products: [product(0, 5), product(1, 5)]),
      formulaError(FormulaError.nonPositiveValue, 'selectedProducts'),
    );
    expect(
      () => solve(tare: Measurement(1.0000000000000002, g)),
      formulaError(FormulaError.tareExceedsGross, 'products.0.mass'),
    );
    expect(
      () => solve(products: [product(1, 5, gross: true)]),
      formulaError(FormulaError.invalidBasis, 'products.0.mass'),
    );
  });

  test(
    'single sieve reports mass and complementary yields, including endpoints',
    () {
      final result = calculateSingleSieveFineness(
        sampleMass: dry(200, g),
        oversizeMass: dry(0.048),
      );
      expect(result.value.value, 76);
      expect(output(result, '筛上产率'), 24);
      expect(output(result, '筛下物质量'), 152);
      expect(result.additionalValues['筛下物质量']!.unit, g);
      expect(result.steps[1], contains('筛下物质量 = 200.0 g − 48 g = 152.0 g。'));
      expect(result.steps[1], isNot(contains('kg')));
      for (final (oversize, passing) in [(0.0, 100), (1001.0, 0)]) {
        expect(
          calculateSingleSieveFineness(
            sampleMass: dry(1.001),
            oversizeMass: dry(oversize, g),
          ).value.value,
          passing,
        );
      }
    },
  );

  test(
    'single sieve rejects overage, zero sample, incompatible unit and basis',
    () {
      const solve = calculateSingleSieveFineness;
      expect(
        () => solve(sampleMass: dry(0), oversizeMass: dry(0)),
        formulaError(FormulaError.zeroDenominator, 'sampleMass'),
      );
      expect(
        () => solve(
          sampleMass: dry(1001, g),
          oversizeMass: dry(1.0010000000000001),
        ),
        formulaError(FormulaError.productExceedsFeed, 'oversizeMass'),
      );
      expect(
        () => solve(sampleMass: dry(1), oversizeMass: Measurement(1, kg)),
        formulaError(FormulaError.invalidBasis, 'oversizeMass'),
      );
      expect(
        () => solve(sampleMass: dry(1, MiningUnit.litre), oversizeMass: dry(1)),
        incompatibleUnit,
      );
    },
  );
}
