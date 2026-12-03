import 'package:flutter_test/flutter_test.dart';
import 'package:mining_assistant/application/formula_import_plan.dart';
import 'package:mining_core/mining_core.dart';

final _before = DateTime.utc(2026, 12, 1);
final _now = DateTime.utc(2026, 12, 2);

CustomFormulaSpec _formula(String id, String name, {String literal = '1'}) =>
    CustomFormulaSpec(
      id: id,
      name: name,
      ast: NumberLiteralNode(literal),
      resultLabel: '结果',
      createdAt: _before,
      updatedAt: _before,
    );

void main() {
  for (final conflict in FormulaConflictKind.values) {
    for (final strategy in FormulaConflictStrategy.values) {
      test('$conflict / $strategy', () {
        final local = _formula('cf_local', '给矿');
        final incoming = _formula(
          conflict == FormulaConflictKind.sameId ? local.id : 'cf_incoming',
          ' 给矿 ',
          literal: '2',
        );
        final planner = FormulaImportPlanner(
          incoming: [incoming],
          existing: [local, _formula('cf_old_copy', '给矿 (导入)')],
          newId: () => 'cf_new',
        );
        final plan = planner.plan({0: strategy}, importedAt: _now);
        expect(plan.entries.single.conflict, conflict);
        expect(plan.entries.single.target, same(local));
        switch (strategy) {
          case FormulaConflictStrategy.keepBoth:
            expect(plan.writes.single.id, 'cf_new');
            expect(plan.writes.single.name, '给矿 (导入 2)');
            expect(plan.report, (added: 1, overwritten: 0, skipped: 0));
          case FormulaConflictStrategy.overwrite:
            expect(plan.writes.single.id, local.id);
            expect(plan.writes.single.name, '给矿');
            expect(plan.writes.single.updatedAt, _now);
            expect(plan.writes.single.createdAt, _before);
            expect(
              evaluateExpression(plan.writes.single.ast).exactDecimal,
              '2',
            );
            expect(plan.report, (added: 0, overwritten: 1, skipped: 0));
          case FormulaConflictStrategy.skip:
            expect(plan.writes, isEmpty);
            expect(plan.report, (added: 0, overwritten: 0, skipped: 1));
        }
      });
    }
  }

  test('同批标识和名称冲突按文件顺序规划，并避开后续名称和保留 ID', () {
    final generated = ['cf_a', 'cf_b', 'cf_copy1', 'cf_copy2'].iterator;
    final planner = FormulaImportPlanner(
      incoming: [
        _formula('cf_a', '品位'),
        _formula('cf_a', '品位'),
        _formula('cf_b', '品位 (导入)'),
        _formula('cf_c', '品位'),
      ],
      existing: [],
      newId: () {
        expect(generated.moveNext(), isTrue);
        return generated.current;
      },
    );
    final plan = planner.plan({}, importedAt: _now);
    expect(plan.entries.map((e) => e.conflict), [
      null,
      FormulaConflictKind.sameId,
      null,
      FormulaConflictKind.sameName,
    ]);
    expect(plan.writes.map((f) => f.name), [
      '品位',
      '品位 (导入 2)',
      '品位 (导入)',
      '品位 (导入 3)',
    ]);
    expect(plan.writes.map((f) => f.id), [
      'cf_a',
      'cf_copy1',
      'cf_b',
      'cf_copy2',
    ]);
    expect(
      planner.plan({}, importedAt: _now).writes.map((f) => f.id),
      plan.writes.map((f) => f.id),
    );
  });
}
