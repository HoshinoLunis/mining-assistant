import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

Measurement _grams(double amount) => Measurement(amount, MiningUnit.gram);

FormulaResult _weigh(double water, double before, double retained) =>
    calculateRapidSieveFineness(
      waterFilledMass: _grams(water),
      beforeScreeningMass: _grams(before),
      retainedFilledMass: _grams(retained),
    );

Matcher _error(FormulaError code, String parameter) => isA<FormulaException>()
    .having((error) => error.code, 'code', code)
    .having((error) => error.parameter, 'parameter', parameter);

void main() {
  test('both reference modes agree with mixed units and small differences', () {
    final measured = _weigh(600.125, 600.129, 600.126);
    final estimated = calculateRapidSieveFinenessFromVolume(
      flaskVolume: Measurement(0.500125, MiningUnit.litre),
      emptyFlaskMass: Measurement(0.1, MiningUnit.kilogram),
      beforeScreeningMass: Measurement(0.600129, MiningUnit.kilogram),
      retainedFilledMass: _grams(600.126),
    );
    expect(measured.value.value, 75);
    expect(estimated.value, measured.value);
    expect(estimated.additionalValues['筛上产率']!.value, 25);
    expect(estimated.steps.first, matches(r'= 600\.1250* g。$'));
  });

  test('zero tare and the all-passing and all-retained limits are valid', () {
    expect(_weigh(600, 800, 800).value.value, 0);
    final result = calculateRapidSieveFinenessFromVolume(
      flaskVolume: Measurement(500, MiningUnit.millilitre),
      emptyFlaskMass: _grams(0),
      beforeScreeningMass: _grams(800),
      retainedFilledMass: _grams(500),
    );
    expect(result.value.value, 100);
  });

  test('rejects nonpositive references and inconsistent weighings', () {
    expect(
      () => _weigh(0, 800, 650),
      throwsA(_error(FormulaError.nonPositiveValue, 'waterFilledMass')),
    );
    expect(
      () => calculateRapidSieveFinenessFromVolume(
        flaskVolume: Measurement(0, MiningUnit.millilitre),
        emptyFlaskMass: _grams(100),
        beforeScreeningMass: _grams(800),
        retainedFilledMass: _grams(650),
      ),
      throwsA(_error(FormulaError.nonPositiveValue, 'flaskVolume')),
    );
    for (final before in [599.0, 600.0]) {
      expect(
        () => _weigh(600, before, 600),
        throwsA(
          _error(FormulaError.belowWaterReference, 'beforeScreeningMass'),
        ),
      );
    }
    expect(
      () => _weigh(600, 800, 599),
      throwsA(_error(FormulaError.belowWaterReference, 'retainedFilledMass')),
    );
    expect(
      () => _weigh(600, 800, 801),
      throwsA(_error(FormulaError.productExceedsFeed, 'retainedFilledMass')),
    );
  });
}
