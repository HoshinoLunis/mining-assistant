typedef RecordedInput = ({String raw, String unit, String basis});
typedef RecordedResult = ({double value, String unit, String basis});

final class CalculationSnapshot {
  CalculationSnapshot({
    required this.formulaId,
    required this.formulaVersion,
    required DateTime calculatedAt,
    required Map<String, RecordedInput> inputs,
    required Map<String, RecordedResult> results,
    List<String> notes = const [],
    String? memo,
    this.metadataJson,
  }) : calculatedAt = calculatedAt.toUtc(),
       inputs = Map.unmodifiable(inputs),
       results = Map.unmodifiable(results),
       notes = List.unmodifiable(notes),
       memo = normalizeRecordMemo(memo);

  final String formulaId;
  final String formulaVersion;
  final DateTime calculatedAt;
  final Map<String, RecordedInput> inputs;
  final Map<String, RecordedResult> results;
  final List<String> notes;
  final String? memo;

  /// Opaque formula-specific JSON captured when the calculation was saved.
  final String? metadataJson;
}

String? normalizeRecordMemo(String? memo) {
  final trimmed = memo?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

typedef SavedCalculation = ({int id, CalculationSnapshot snapshot});

/// Snapshots are immutable after insertion except for the memo.
typedef HistoryKey = ({int id, String formulaId, String? memo});

abstract interface class PagedRecordRepository {
  /// In descending calculation time and id order. No snapshot JSON is loaded.
  Stream<List<HistoryKey>> watchHistoryKeys();
  Future<List<SavedCalculation>> readHistoryRecords(List<int> ids);
}

abstract interface class RecordRepository {
  Future<int> append(CalculationSnapshot snapshot);
  Future<void> deleteById(int id);
  Future<void> updateMemo(int id, String? memo);
  Future<List<SavedCalculation>> readAll();

  /// Emits newest records first, ordered by calculation time then id.
  Stream<List<SavedCalculation>> watchAll();
  Stream<int> watchCount();
}
