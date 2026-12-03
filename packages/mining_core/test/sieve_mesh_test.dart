import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

const _um = MiningUnit.micrometre;
const _mm = MiningUnit.millimetre;

Matcher _formulaError(FormulaError code, String parameter) => throwsA(
  isA<FormulaException>()
      .having((error) => error.code, 'code', code)
      .having((error) => error.parameter, 'parameter', parameter),
);

void main() {
  test('mesh table entries resolve to fixed micrometre apertures', () {
    const expected = {
      20: 833.0,
      48: 295.0,
      65: 208.0,
      100: 147.0,
      150: 104.0,
      200: 74.0,
      400: 38.0,
      600: 23.0,
      800: 18.0,
    };
    expect(sieveMeshApertures, expected);
    for (final entry in expected.entries) {
      final aperture = sieveAperture(entry.key);
      expect((aperture.value, aperture.unit), (entry.value, _um));
      expect(sieveMeshForAperture(aperture), entry.key);
      expect(
        isReferenceSieveMesh(entry.key),
        entry.key == 600 || entry.key == 800,
      );
    }
    expect(sieveMeshForAperture(Measurement(0.074, _mm)), 200);
    expect(sieveMeshForAperture(Measurement(0.07400000000000001, _mm)), isNull);
    expect(sieveMeshForAperture(Measurement(75, _um)), isNull);
    expect(sieveMeshForAperture(Measurement(0, _um)), isNull);
  });

  test('reference aperture overrides must be positive particle sizes', () {
    expect(
      sieveAperture(600, apertureOverride: Measurement(0.025, _mm)).value,
      25,
    );
    expect(
      () => sieveAperture(601),
      _formulaError(FormulaError.unknownSieveMesh, 'mesh'),
    );
    expect(
      () => sieveAperture(400, apertureOverride: Measurement(37, _um)),
      _formulaError(FormulaError.fixedSieveAperture, 'aperture'),
    );
    expect(
      () => sieveAperture(800, apertureOverride: Measurement(0, _um)),
      _formulaError(FormulaError.nonPositiveValue, 'aperture'),
    );
    expect(
      () => sieveAperture(
        800,
        apertureOverride: Measurement(19, MiningUnit.gram),
      ),
      throwsA(
        isA<UnitException>().having(
          (error) => error.code,
          'code',
          UnitError.incompatibleUnits,
        ),
      ),
    );
  });

  test('reverse lookup replaces defaults and omits ambiguous matches', () {
    final overrides = [(mesh: 600, aperture: Measurement(0.025, _mm))];
    expect(
      sieveMeshForAperture(Measurement(23, _um), overrides: overrides),
      isNull,
    );
    expect(
      sieveMeshForAperture(Measurement(25, _um), overrides: overrides),
      600,
    );
    final ambiguous = [
      ...overrides,
      (mesh: 800, aperture: Measurement(25, _um)),
    ];
    expect(
      sieveMeshForAperture(Measurement(25, _um), overrides: ambiguous),
      isNull,
    );
    expect(
      sieveMeshForAperture(
        Measurement(38, _um),
        overrides: [(mesh: 600, aperture: Measurement(38, _um))],
      ),
      isNull,
    );
  });
}
