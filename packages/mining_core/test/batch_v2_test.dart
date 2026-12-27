import 'dart:convert';

import 'package:mining_core/mining_core.dart';
import 'package:test/test.dart';

const _g = MiningUnit.gram;
const _kg = MiningUnit.kilogram;
const _percent = MiningUnit.percent;
const _gt = MiningUnit.gradeGramsPerTonne;
const _fraction = MiningUnit.fraction;

Measurement _dry(double value, [MiningUnit unit = _g]) =>
    Measurement(value, unit, basis: dryMassBasis);

void main() {
  group('batch_test_balance v2', () {
    test(
      'zero-marked products output full table and total feed without error',
      () {
        final report = calculateBatchTestBalanceV2(
          components: const [BatchComponentSpec(id: 'c1', name: '')],
          products: [
            (
              name: '产品A',
              role: BatchProductRole.unmarked,
              mass: _dry(100),
              grades: {'c1': Measurement(2, _percent)},
            ),
            (
              name: '产品B',
              role: BatchProductRole.unmarked,
              mass: _dry(300),
              grades: {'c1': Measurement(6, _percent)},
            ),
          ],
        );

        expect(report.formulaResult.formulaId, 'batch_test_balance');
        expect(report.formulaResult.formulaVersion, '2');
        expect(report.productRows, hasLength(2));
        expect(report.concentrateRow, isNull);
        expect(report.tailingsRow, isNull);
        // All unmarked -> no redundant unmarked subtotal row.
        expect(report.unmarkedSubtotalRow, isNull);
        expect(report.summaryRows, hasLength(1));
        expect(report.totalRow.dryMass, 400);
        expect(report.totalRow.metrics['c1']!.componentName, '目标组分');
        expect(report.totalRow.metrics['c1']!.grade, 5);
        expect(report.totalRow.metrics['c1']!.containedMass, 20);
        expect(report.formulaResult.resultLabel, '合计干重');
        expect(report.formulaResult.value.value, 400);
      },
    );

    test('3-state roles emit unmarked subtotal only when >= 2 unmarked alongside marked', () {
      final report = calculateBatchTestBalanceV2(
        components: const [
          BatchComponentSpec(id: 'c1', name: 'S'),
          BatchComponentSpec(id: 'c2', name: 'Zn', isImpurity: true),
          BatchComponentSpec(id: 'c3', name: 'Au'),
        ],
        uniformTare: Measurement(10, _g),
        products: [
          (
            name: '精矿',
            role: BatchProductRole.concentrate,
            mass: Measurement(110, _g),
            grades: {
              'c1': Measurement(40, _percent),
              'c2': Measurement(0.2, _percent),
              'c3': Measurement(50, _gt),
            },
          ),
          (
            name: '中矿1',
            role: BatchProductRole.unmarked,
            mass: Measurement(60, _g),
            grades: {
              'c1': Measurement(20, _percent),
              'c2': Measurement(0.4, _percent),
              'c3': Measurement(10, _gt),
            },
          ),
          (
            name: '中矿2',
            role: BatchProductRole.unmarked,
            mass: Measurement(60, _g),
            grades: {
              'c1': Measurement(10, _percent),
              'c2': Measurement(0.6, _percent),
              'c3': Measurement(0.00002, _fraction),
            },
          ),
          (
            name: '尾矿',
            role: BatchProductRole.tailings,
            mass: Measurement(210, _g),
            grades: {
              'c1': Measurement(5, _percent),
              'c2': Measurement(0.8, _percent),
              'c3': Measurement(5, _gt),
            },
          ),
        ],
      );

      expect(report.uniformTare, 10);
      expect(report.concentrateRow, isNotNull);
      expect(report.tailingsRow, isNotNull);
      expect(report.unmarkedSubtotalRow, isNotNull);
      expect(report.totalRow.dryMass, 400);
      expect(report.concentrateRow!.dryMass, 100);
      expect(report.unmarkedSubtotalRow!.dryMass, 100);
      expect(report.tailingsRow!.dryMass, 200);
      expect(report.concentrateRow!.yieldPercent, 25);

      // Au output grade unit follows first product (g/t); 0.00002 kg/kg == 20 g/t.
      final auTotal = report.totalRow.metrics['c3']!;
      expect(auTotal.gradeUnit, _gt);
      expect(
        auTotal.grade,
        closeTo((50 * 100 + 10 * 50 + 20 * 50 + 5 * 200) / 400, 1e-12),
      );

      // Impurity Zn decrease in concentrate vs feed.
      final znConc = report.concentrateRow!.metrics['c2']!;
      expect(znConc.impurityDecreasePercent, isNotNull);
      expect(znConc.impurityIncreased, isFalse);

      // JSON round-trip preserves full structure.
      final decoded = BatchBalanceReport.fromJson(
        jsonDecode(jsonEncode(report.toJson())) as Map<String, Object?>,
      );
      expect(decoded.components, hasLength(3));
      expect(decoded.productRows, hasLength(4));
      expect(decoded.summaryRows, hasLength(4));
      expect(decoded.totalRow.metrics['c3']!.gradeUnit, _gt);
      expect(decoded.totalRow.metrics['c3']!.grade, auTotal.grade);
    });

    test(
      'multi-component requires non-empty case-insensitive unique names',
      () {
        expect(
          () => calculateBatchTestBalanceV2(
            components: const [
              BatchComponentSpec(id: 'c1', name: 'Cu'),
              BatchComponentSpec(id: 'c2', name: '  '),
            ],
            products: [
              (
                name: 'A',
                role: BatchProductRole.unmarked,
                mass: _dry(10),
                grades: {
                  'c1': Measurement(1, _percent),
                  'c2': Measurement(2, _percent),
                },
              ),
            ],
          ),
          throwsA(
            isA<FormulaException>()
                .having((e) => e.code, 'code', FormulaError.invalidBasis)
                .having((e) => e.parameter, 'parameter', 'components.1.name'),
          ),
        );
        expect(
          () => calculateBatchTestBalanceV2(
            components: const [
              BatchComponentSpec(id: 'c1', name: 'Cu'),
              BatchComponentSpec(id: 'c2', name: 'cu'),
            ],
            products: [
              (
                name: 'A',
                role: BatchProductRole.unmarked,
                mass: _dry(10),
                grades: {
                  'c1': Measurement(1, _percent),
                  'c2': Measurement(2, _percent),
                },
              ),
            ],
          ),
          throwsA(
            isA<FormulaException>()
                .having((e) => e.code, 'code', FormulaError.invalidBasis)
                .having(
                  (e) => e.parameter,
                  'parameter',
                  'components.1.duplicate',
                ),
          ),
        );
      },
    );

    test('handles mixed mass units and impurity grade increase notice', () {
      final report = calculateBatchTestBalanceV2(
        components: const [
          BatchComponentSpec(id: 'c1', name: 'Zn', isImpurity: true),
        ],
        products: [
          (
            name: '精矿',
            role: BatchProductRole.concentrate,
            mass: _dry(0.1, _kg),
            grades: {'c1': Measurement(5, _percent)},
          ),
          (
            name: '尾矿',
            role: BatchProductRole.tailings,
            mass: _dry(100, _g),
            grades: {'c1': Measurement(1, _percent)},
          ),
        ],
      );

      expect(report.massUnit, _kg);
      expect(report.totalRow.dryMass, 0.2);
      final znConc = report.concentrateRow!.metrics['c1']!;
      expect(znConc.impurityIncreased, isTrue);
      expect(znConc.impurityDecreasePercent, isNull);
      expect(znConc.enrichmentRatio, closeTo(5 / 3, 1e-12));
      expect(report.notes.join('\n'), contains('未发生品位降幅'));
    });

    test('gross equal to tare preserves assay, but adds no metal or yield', () {
      final report = calculateBatchTestBalanceV2(
        components: const [BatchComponentSpec(id: 'c1', name: 'Au')],
        uniformTare: Measurement(10, _g),
        products: [
          (
            name: 'A',
            role: BatchProductRole.concentrate,
            mass: Measurement(110, _g),
            grades: {'c1': Measurement(200, _gt)},
          ),
          (
            name: 'B',
            role: BatchProductRole.tailings,
            mass: Measurement(0.01, _kg),
            grades: {'c1': Measurement(0.008, _percent)},
          ),
        ],
      );
      final row = report.productRows.last;
      expect(row.dryMass, 0);
      expect(row.yieldPercent, 0);
      expect(row.metrics['c1']!.gradeUnit, _gt);
      expect(row.metrics['c1']!.grade, 80);
      expect(row.metrics['c1']!.containedMass, 0);
      expect(report.totalRow.metrics['c1']!.grade, 200);
      expect(report.concentrateRow!.metrics['c1']!.distributionPercent, 100);
    });

    test('zero-dry subtotal avoids division by zero', () {
      final report = calculateBatchTestBalanceV2(
        components: const [BatchComponentSpec(id: 'c1', name: 'Cu')],
        products: [
          (
            name: '精矿',
            role: BatchProductRole.concentrate,
            mass: _dry(0, _g),
            grades: {'c1': Measurement(10, _percent)},
          ),
          (
            name: '尾矿',
            role: BatchProductRole.tailings,
            mass: _dry(100, _g),
            grades: {'c1': Measurement(2, _percent)},
          ),
        ],
      );

      expect(report.concentrateRow!.metrics['c1']!.grade, 0);
      expect(report.notes.join('\n'), contains('精矿合计干重为零'));
    });
  });
}
