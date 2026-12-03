import 'dart:async';

import 'package:mining_assistant/application/custom_formula_repository.dart';
import 'package:mining_core/mining_core.dart';

class MemoryCustomFormulaRepository implements CustomFormulaRepository {
  final _rows = <String, CustomFormulaSpec>{};
  final _changes = StreamController<List<CustomFormulaSpec>>.broadcast();
  final batches = <List<CustomFormulaSpec>>[];

  List<CustomFormulaSpec> get items =>
      _rows.values.toList()
        ..sort((left, right) => right.updatedAt.compareTo(left.updatedAt));

  @override
  Stream<List<CustomFormulaSpec>> watchAll() async* {
    yield items;
    yield* _changes.stream;
  }

  @override
  Future<List<CustomFormulaSpec>> readAll() async => items;

  @override
  Future<CustomFormulaSpec?> readById(String id) async => _rows[id];

  @override
  Future<void> upsert(CustomFormulaSpec formula) => upsertAll([formula]);

  @override
  Future<void> upsertAll(Iterable<CustomFormulaSpec> formulas) async {
    final batch = List<CustomFormulaSpec>.unmodifiable(formulas);
    for (final formula in batch) {
      formula.validate();
    }
    for (final formula in batch) {
      _rows[formula.id] = formula;
    }
    batches.add(batch);
    _changes.add(items);
  }

  @override
  Future<void> deleteById(String id) => deleteByIds([id]);

  @override
  Future<void> deleteByIds(Iterable<String> ids) async {
    for (final id in ids) {
      _rows.remove(id);
    }
    _changes.add(items);
  }

  Future<void> close() => _changes.close();
}
