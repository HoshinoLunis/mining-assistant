part of 'history_page.dart';

const _pageSize = 50;
const _searchBatchSize = 128;

String _toolIdFor(String formulaId) =>
    calculatorForId(formulaId)?.id ?? formulaId;

HistoryKey _recordKey(SavedCalculation record) => (
  id: record.id,
  formulaId: record.snapshot.formulaId,
  memo: record.snapshot.memo,
);

/// The ordered keys are a stable page boundary even for equal timestamps.
/// Only visible records and the newest frozen title per custom tool need
/// their full snapshots when browsing.
class _HistoryIndex {
  _HistoryIndex(this.keys, this.repository, this.records) {
    for (final key in keys) {
      final tool = _toolIdFor(key.formulaId);
      if (tool == _batchFormulaId) {
        batchKeys.add(key);
      } else {
        regularKeys.add(key);
      }
      if (tools.containsKey(tool)) continue;
      final snapshot = records[key.id]?.snapshot;
      final label = snapshot != null
          ? _recordToolTitle(snapshot)
          : tool == generalCalculatorId
          ? generalCalculatorTitle
          : calculatorForId(tool)?.title ?? tool;
      tools[tool] = label;
      if (tool != _batchFormulaId) {
        regularTools[tool] = label;
      }
    }
  }

  final List<HistoryKey> keys;
  final List<HistoryKey> regularKeys = [];
  final List<HistoryKey> batchKeys = [];
  final PagedRecordRepository? repository;
  final Map<int, SavedCalculation> records;
  final tools = <String, String>{};
  final regularTools = <String, String>{};
}

final _pagedHistoryProvider = StreamProvider.autoDispose<_HistoryIndex>((ref) {
  final repository =
      ref.watch(recordRepositoryProvider) as PagedRecordRepository;
  var previous = <int, SavedCalculation>{};
  return repository.watchHistoryKeys().asyncMap((keys) async {
    final custom = <String>{};
    final missing = <int>[];
    final initial = <int, SavedCalculation>{};
    for (final (i, key) in keys.indexed) {
      final needsTitle =
          key.formulaId.startsWith(customFormulaToolPrefix) &&
          custom.add(key.formulaId);
      if (i >= _pageSize && !needsTitle) continue;
      final cached = previous[key.id];
      if (cached != null && _recordKey(cached) == key) {
        initial[key.id] = cached;
      } else {
        missing.add(key.id);
      }
    }
    for (var i = 0; i < missing.length; i += _pageSize) {
      final ids = missing.skip(i).take(_pageSize).toList();
      for (final record in await repository.readHistoryRecords(ids)) {
        initial[record.id] = record;
      }
    }
    previous = initial;
    return _HistoryIndex(keys, repository, initial);
  });
});

final _historyIndexProvider = Provider.autoDispose<AsyncValue<_HistoryIndex>>((
  ref,
) {
  if (ref.watch(recordRepositoryProvider) is PagedRecordRepository) {
    return ref.watch(_pagedHistoryProvider);
  }
  return ref
      .watch(historyRecordsProvider)
      .whenData(
        (records) => _HistoryIndex(records.map(_recordKey).toList(), null, {
          for (final record in records) record.id: record,
        }),
      );
});

class _HistoryText {
  _HistoryText(SavedCalculation record)
    : key = _recordKey(record),
      fields = _recordSearchText(record);

  final HistoryKey key;
  final String fields;
  int? decimalPlacesOverride;
  String? results;

  // Null means a snapshot is needed to format results at this precision.
  bool? matches(List<String> terms, int? places, SavedCalculation? record) {
    for (final term in terms) {
      if (fields.contains(term)) continue;
      if (results == null || decimalPlacesOverride != places) {
        if (record == null) return null;
        results = _recordResultSearchText(
          record,
          places ?? _defaultHistoryPlaces(record.snapshot),
        );
        decimalPlacesOverride = places;
      }
      if (!results!.contains(term)) return false;
    }
    return true;
  }
}

class _HistoryScan {
  _HistoryScan(
    this.index,
    this.query,
    this.tool,
    this.places,
    this.textCache, {
    required this.batchOnly,
    List<SavedCalculation>? candidates,
  }) : keys =
           candidates?.map(_recordKey).toList() ??
           (batchOnly ? index.batchKeys : index.regularKeys);

  final _HistoryIndex index;
  final bool batchOnly;
  final List<HistoryKey> keys;
  final String query;
  final String? tool;
  final Map<String, int?> places;
  final Map<int, _HistoryText> textCache;
  late final terms = query.split(_searchTerms);
  int offset = 0;
  bool cancelled = false;
  bool get hasMore => offset < keys.length;

  bool? _matches(HistoryKey key, SavedCalculation? record) {
    final id = _toolIdFor(key.formulaId);
    if (batchOnly ? id != _batchFormulaId : id == _batchFormulaId) return false;
    if (tool != null && id != tool) return false;
    if (query.isEmpty) return true;
    var text = textCache[key.id];
    if (text == null || text.key != key) {
      if (record == null) return null;
      text = textCache[key.id] = _HistoryText(record);
    }
    return text.matches(terms, places[id], record);
  }

  Future<List<SavedCalculation>> next(int count) async {
    final found = <SavedCalculation>[];
    final budget = Stopwatch()..start();
    // Commit the cursor only on success so retry includes the entire page.
    var position = offset;
    while (position < keys.length && found.length < count && !cancelled) {
      final size = query.isEmpty ? _pageSize : _searchBatchSize;
      final batch = keys.skip(position).take(size);
      final missing = [
        for (final key in batch)
          if (!index.records.containsKey(key.id) &&
              _matches(key, null) != false)
            key.id,
      ];
      final fetched = <int, SavedCalculation>{};
      if (missing.isNotEmpty && index.repository != null) {
        final rows = await index.repository!.readHistoryRecords(missing);
        if (cancelled) return const [];
        for (final row in rows) {
          fetched[row.id] = row;
        }
      }
      for (final key in batch) {
        position++;
        final row = index.records[key.id] ?? fetched[key.id];
        if (row != null &&
            _recordKey(row) == key &&
            _matches(key, row) == true) {
          found.add(row);
          if (found.length == count) break;
        }
      }
      // Let keyboard and animation events through during a sparse search.
      if (budget.elapsedMilliseconds >= 4) {
        await Future<void>.delayed(Duration.zero);
        budget.reset();
      }
    }
    offset = position;
    return found;
  }
}
