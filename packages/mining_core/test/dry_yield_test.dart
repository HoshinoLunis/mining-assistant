import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

Measurement _mass(
  double value, {
  MiningUnit unit = MiningUnit.kilogram,
  String basis = dryMassBasis,
}) => Measurement(value, unit, basis: basis);

Matcher _formulaError(FormulaError code, String parameter) => throwsA(
  isA<FormulaException>()
      .having((error) => error.code, 'code', code)
      .having((error) => error.parameter, 'parameter', parameter),
);

Matcher _unitError(UnitError code) =>
    throwsA(isA<UnitException>().having((error) => error.code, 'code', code));

void main() {
  test('dry product yield is a versioned percent of the dry feed', () {
    expect(dryMassBasis, '干基');

    final result = calculateDryYield(feed: _mass(100), product: _mass(25));

    expect(result.formulaId, 'dry_mass_yield');
    expect(result.formulaVersion, '1');
    expect(result.value.unit, MiningUnit.percent);
    expect(result.value.value, 25);
    expect(result.value.basis, allOf(contains('干'), contains('给矿')));
    expect(result.steps, isNotEmpty);
    expect(() => result.steps.add('额外步骤'), throwsUnsupportedError);
    expect(() => result.steps[0] = '更改步骤', throwsUnsupportedError);
  });

  test('mixed units show actual substituted masses with a common unit', () {
    final result = calculateDryYield(
      feed: _mass(2, unit: MiningUnit.tonne),
      product: _mass(500000, unit: MiningUnit.gram),
    );

    expect(result.value.value, closeTo(25, 1e-12));
    final quantities =
        RegExp(r'(\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)\s*(mg|kg|g|t|%)')
            .allMatches(result.steps.join('\n'))
            .map((match) {
              return (double.parse(match[1]!), match[2]!);
            })
            .toSet();

    // The formula may choose any shared mass unit for the substitution.
    const commonUnitPairs = [
      ((2.0, 't'), (0.5, 't')),
      ((2000.0, 'kg'), (500.0, 'kg')),
      ((2000000.0, 'g'), (500000.0, 'g')),
      ((2000000000.0, 'mg'), (500000000.0, 'mg')),
    ];
    expect(
      commonUnitPairs.any((pair) => quantities.containsAll([pair.$1, pair.$2])),
      isTrue,
      reason: 'Teaching steps should show both substituted masses: $quantities',
    );
    expect(quantities, contains((25.0, '%')));
  });

  test('equal dry masses expressed in different units give 100 percent', () {
    final result = calculateDryYield(
      feed: _mass(1, unit: MiningUnit.kilogram),
      product: _mass(1000, unit: MiningUnit.gram),
    );

    expect(result.value.value, 100);
  });

  test('1.001 kg of dry feed and 1001 g of dry product give 100 percent', () {
    final result = calculateDryYield(
      feed: _mass(1.001),
      product: _mass(1001, unit: MiningUnit.gram),
    );

    expect(result.value.value, 100);
    final commonMass = RegExp(r'\b1001(?:\.0+)?\s*g\b');
    expect(
      result.steps.any((step) => commonMass.allMatches(step).length >= 2),
      isTrue,
      reason: 'Teaching steps should substitute both masses as 1001 g',
    );
  });

  test('1001 g of dry feed and 1.001 kg of dry product give 100 percent', () {
    final result = calculateDryYield(
      feed: _mass(1001, unit: MiningUnit.gram),
      product: _mass(1.001),
    );

    expect(result.value.value, 100);
  });

  test('mixed-unit product just above 1001 g is rejected', () {
    expect(
      () => calculateDryYield(
        feed: _mass(1.001),
        product: _mass(1001.0000000000001, unit: MiningUnit.gram),
      ),
      _formulaError(FormulaError.productExceedsFeed, 'product'),
    );
  });

  test('mixed-unit excess is rejected when converted doubles coincide', () {
    expect(
      () => calculateDryYield(
        feed: _mass(140.0000000000001, unit: MiningUnit.gram),
        product: _mass(0.14000000000000012),
      ),
      _formulaError(FormulaError.productExceedsFeed, 'product'),
    );
  });

  test('zero dry product gives zero percent', () {
    final result = calculateDryYield(
      feed: _mass(100),
      product: _mass(0, unit: MiningUnit.gram),
    );

    expect(result.value.value, 0);
  });

  test('result retains precision beyond that used on screen', () {
    final result = calculateDryYield(feed: _mass(3), product: _mass(1));

    expect(result.value.value, closeTo(33.333333333333336, 1e-13));
  });

  test('zero feed is invalid even with zero product', () {
    expect(
      () => calculateDryYield(feed: _mass(0), product: _mass(0)),
      _formulaError(FormulaError.zeroFeed, 'feed'),
    );
  });

  test('product above feed is rejected after unit normalization', () {
    expect(
      () => calculateDryYield(
        feed: _mass(1000, unit: MiningUnit.gram),
        product: _mass(1.001),
      ),
      _formulaError(FormulaError.productExceedsFeed, 'product'),
    );
  });

  test('an above-feed product is rejected even just above equality', () {
    expect(
      () =>
          calculateDryYield(feed: _mass(1), product: _mass(1.0000000000000002)),
      _formulaError(FormulaError.productExceedsFeed, 'product'),
    );
  });

  for (final basis in ['', '湿基', '干燥样品质量']) {
    test('rejects a feed with a missing or different basis ($basis)', () {
      expect(
        () => calculateDryYield(
          feed: _mass(100, basis: basis),
          product: _mass(25),
        ),
        _formulaError(FormulaError.invalidBasis, 'feed'),
      );
    });

    test('rejects a product with a missing or different basis ($basis)', () {
      expect(
        () => calculateDryYield(
          feed: _mass(100),
          product: _mass(25, basis: basis),
        ),
        _formulaError(FormulaError.invalidBasis, 'product'),
      );
    });
  }

  test('both inputs must carry mass units', () {
    expect(
      () => calculateDryYield(
        feed: _mass(100, unit: MiningUnit.litre),
        product: _mass(25),
      ),
      _unitError(UnitError.incompatibleUnits),
    );
    expect(
      () => calculateDryYield(
        feed: _mass(100),
        product: _mass(25, unit: MiningUnit.percent),
      ),
      _unitError(UnitError.incompatibleUnits),
    );
  });

  test('invalid raw masses fail when measurements are created', () {
    expect(() => _mass(-1), _unitError(UnitError.negativeValue));
    for (final invalid in [double.nan, double.infinity]) {
      expect(() => _mass(invalid), _unitError(UnitError.invalidNumber));
    }
  });

  test('large same-unit masses yield a finite percent', () {
    final result = calculateDryYield(
      feed: _mass(double.maxFinite, unit: MiningUnit.tonne),
      product: _mass(double.maxFinite / 4, unit: MiningUnit.tonne),
    );

    expect(result.value.value, 25);
  });

  test('a tiny positive but representable percent is preserved', () {
    final result = calculateDryYield(
      feed: _mass(100),
      product: _mass(double.minPositive),
    );

    expect(result.value.value, double.minPositive);
  });

  test(
    'a positive yield that cannot be represented as a percent is rejected',
    () {
      expect(
        () => calculateDryYield(
          feed: _mass(double.maxFinite),
          product: _mass(double.minPositive),
        ),
        _unitError(UnitError.outOfRange),
      );
    },
  );
}
