import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

const _um = MiningUnit.micrometre;
const _mm = MiningUnit.millimetre;
const _percent = MiningUnit.percent;
const _fraction = MiningUnit.fraction;

({Measurement aperture, Measurement passing}) _point(
  double aperture,
  double passing, {
  MiningUnit apertureUnit = _um,
  MiningUnit passingUnit = _percent,
}) => (
  aperture: Measurement(aperture, apertureUnit),
  passing: Measurement(passing, passingUnit),
);

Matcher _formulaError(FormulaError code, [String parameter = 'points']) =>
    throwsA(
      isA<FormulaException>()
          .having((error) => error.code, 'code', code)
          .having((error) => error.parameter, 'parameter', parameter),
    );

void main() {
  group('general percentile diameter', () {
    for (final target in [10.0, 50.0, 80.0, 90.0, 75.5]) {
      final label = target == target.truncate()
          ? target.toInt().toString()
          : target.toString();
      test('D$label uses the exact measured point and stable tool ID', () {
        final result = calculateParticleSizeDx(
          points: [_point(0.074, target, apertureUnit: _mm)],
          targetPassing: Measurement(target, _percent),
        );
        expect(result.formulaId, 'particle_size_d80');
        expect(result.formulaVersion, '2');
        expect(result.resultLabel, 'D$label');
        expect(result.value.value, 74);
        expect(result.value.unit, _um);
        expect(result.value.basis, '累计筛下质量百分比 $label%');
        expect(result.steps, contains('目标累计筛下率为 $label%。'));
      });
    }

    test('a fraction target takes the smallest aperture of its plateau', () {
      final result = calculateParticleSizeDx(
        points: [_point(200, 50), _point(25, 10), _point(100, 50)],
        targetPassing: Measurement(0.5, _fraction),
      );
      expect(result.resultLabel, 'D50');
      expect(result.value.value, 100);
      expect(result.steps.join('\n'), contains('平台'));
    });

    test('interpolates a fractional percentile on the log aperture axis', () {
      final result = calculateParticleSizeDx(
        points: [
          _point(400, 90),
          _point(0.1, 61, apertureUnit: _mm),
        ],
        targetPassing: Measurement(0.755, _fraction),
      );
      expect(result.resultLabel, 'D75.5');
      expect(result.value.value, closeTo(200, 1e-12));
      expect(result.steps.join('\n'), contains('D75.5 = exp'));
      expect(result.stepQuantities, hasLength(1));
      expect(result.stepQuantities.single.unit, '');
      expect(result.stepQuantities.single.value, closeTo(0.5, 1e-12));
    });

    test('rejects both endpoints and targets with the wrong kind', () {
      for (final target in [
        Measurement(0, _percent),
        Measurement(100, _percent),
        Measurement(0, _fraction),
        Measurement(1, _fraction),
        Measurement(50, MiningUnit.gram),
      ]) {
        expect(
          () => calculateParticleSizeDx(
            points: [_point(100, 50)],
            targetPassing: target,
          ),
          _formulaError(FormulaError.invalidTargetPassing, 'targetPassing'),
        );
      }
    });

    test('reports unbracketed targets and retains sieve validation', () {
      FormulaResult calculate(
        List<({Measurement aperture, Measurement passing})> points,
      ) => calculateParticleSizeDx(
        points: points,
        targetPassing: Measurement(50, _percent),
      );
      expect(
        () => calculate([_point(100, 60), _point(200, 90)]),
        _formulaError(FormulaError.targetPassingOutOfRange),
      );
      expect(
        () => calculate([_point(100, 10), _point(200, 49)]),
        _formulaError(FormulaError.targetPassingOutOfRange),
      );
      expect(
        () => calculate([_point(100, 10), _point(0.1, 50, apertureUnit: _mm)]),
        _formulaError(FormulaError.duplicateAperture),
      );
      expect(
        () => calculate([_point(100, 50), _point(200, 49)]),
        _formulaError(FormulaError.nonMonotonicPassing),
      );
    });
  });

  test('an exact measured 80% returns the normalized measured aperture', () {
    final points = [
      _point(200, 95),
      _point(0.1, 0.8, apertureUnit: _mm, passingUnit: _fraction),
      _point(50, 45),
    ];
    final result = calculateD80(points: List.unmodifiable(points));
    expect(result.value.value, 100);
    expect(result.value.unit, _um);
    expect(result.value.basis, '累计筛下质量百分比 80%');
    expect(result.formulaId, 'particle_size_d80');
    expect(result.formulaVersion, '1');
    expect(result.steps.join('\n'), allOf(contains('实测'), contains('100 μm')));
    expect(() => result.steps.add('附加步骤'), throwsUnsupportedError);
  });

  test('the first measured aperture on an 80% plateau is selected', () {
    final result = calculateD80(
      points: [
        _point(200, 80),
        _point(75, 55),
        _point(250, 100),
        _point(0.1, 0.8, apertureUnit: _mm, passingUnit: _fraction),
      ],
    );
    expect(result.value.value, 100);
    expect(result.steps.join('\n'), allOf(contains('平台'), contains('最小')));
  });

  test('80% between sieve points uses logarithmic aperture interpolation', () {
    final result = calculateD80(
      points: [
        _point(400, 90),
        _point(0.1, 0.7, apertureUnit: _mm, passingUnit: _fraction),
        _point(50, 10),
      ],
    );
    expect(result.value.value, closeTo(200, 1e-12));
    expect(result.steps.join('\n'), allOf(contains('插值'), contains('对数')));
  });

  test('the interpolation handles a wide positive aperture interval', () {
    final result = calculateD80(
      points: [_point(1e-300, 60), _point(1e300, 100)],
    );
    expect(result.value.value, closeTo(1, 1e-12));
  });

  test('a single point determines D80 only if its passing is exactly 80%', () {
    expect(calculateD80(points: [_point(100, 80)]).value.value, 100);
    expect(
      () => calculateD80(points: [_point(100, 65)]),
      _formulaError(FormulaError.d80OutOfRange),
    );
  });

  test('equivalent apertures in different units are duplicates', () {
    expect(
      () => calculateD80(
        points: [
          _point(1001, 70),
          _point(1.001, 90, apertureUnit: _mm),
        ],
      ),
      _formulaError(FormulaError.duplicateAperture),
    );
  });

  test('all sorted cumulative values must be nondecreasing', () {
    expect(
      () => calculateD80(
        points: [_point(300, 89), _point(100, 80), _point(200, 90)],
      ),
      _formulaError(FormulaError.nonMonotonicPassing),
    );
    expect(
      () => calculateD80(
        points: [
          _point(100, 80),
          _point(200, 0.7999999999999999, passingUnit: _fraction),
        ],
      ),
      _formulaError(FormulaError.nonMonotonicPassing),
    );
  });

  test('empty data, zero aperture and targets outside the data fail', () {
    expect(
      () => calculateD80(points: []),
      _formulaError(FormulaError.emptySieveData),
    );
    expect(
      () => calculateD80(points: [_point(0, 80)]),
      _formulaError(FormulaError.nonPositiveValue, 'aperture'),
    );
    for (final (low, high) in [(0.0, 79.0), (81.0, 100.0)]) {
      expect(
        () => calculateD80(points: [_point(10, low), _point(20, high)]),
        _formulaError(FormulaError.d80OutOfRange),
      );
    }
  });

  test('each column checks its quantity kind', () {
    for (final point in [
      _point(10, 80, apertureUnit: MiningUnit.kilogram),
      _point(10, 80, passingUnit: MiningUnit.percentMassVolume),
    ]) {
      expect(
        () => calculateD80(points: [point]),
        throwsA(
          isA<UnitException>().having(
            (error) => error.code,
            'code',
            UnitError.incompatibleUnits,
          ),
        ),
      );
    }
  });
}
