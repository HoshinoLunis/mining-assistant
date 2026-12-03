import 'dart:async';

import 'package:mining_assistant/application/record_repository.dart';

class MemoryCalculationRecords implements RecordRepository {
  final rows = <SavedCalculation>[];
  final _changes = StreamController<List<SavedCalculation>>.broadcast();
  var _nextId = 1;

  @override
  Future<int> append(CalculationSnapshot snapshot) async {
    final id = _nextId++;
    rows.insert(0, (id: id, snapshot: snapshot));
    _changes.add(List.of(rows));
    return id;
  }

  @override
  Future<void> updateMemo(int id, String? memo) async {
    final index = rows.indexWhere((row) => row.id == id);
    final previous = rows[index].snapshot;
    rows[index] = (
      id: id,
      snapshot: CalculationSnapshot(
        formulaId: previous.formulaId,
        formulaVersion: previous.formulaVersion,
        calculatedAt: previous.calculatedAt,
        inputs: previous.inputs,
        results: previous.results,
        notes: previous.notes,
        metadataJson: previous.metadataJson,
        memo: memo,
      ),
    );
    _changes.add(List.of(rows));
  }

  @override
  Future<void> deleteById(int id) async {
    rows.removeWhere((row) => row.id == id);
    _changes.add(List.of(rows));
  }

  @override
  Future<List<SavedCalculation>> readAll() async => List.of(rows);

  @override
  Stream<List<SavedCalculation>> watchAll() async* {
    yield List.of(rows);
    yield* _changes.stream;
  }

  @override
  Stream<int> watchCount() => watchAll().map((rows) => rows.length);

  Future<void> close() => _changes.close();
}
