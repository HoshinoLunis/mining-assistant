typedef ToolActivityEntry = ({int count, int lastSuccessOrder, bool favorite});

abstract interface class ToolActivityRepository {
  Future<Map<String, ToolActivityEntry>> readToolActivity();
  Future<void> recordToolSuccess(String id);
  Future<void> toggleToolFavorite(String id);
}

final class ToolActivity {
  const ToolActivity.empty()
    : lastUsedId = null,
      ranked = const [],
      recommendations = const [],
      favoriteIds = const {};

  ToolActivity._(this.lastUsedId, this.ranked, this.favoriteIds)
    : recommendations = List.unmodifiable(ranked.take(3));

  factory ToolActivity.fromEntries(Map<String, ToolActivityEntry> entries) {
    final favorites = <String>{};
    final successful = <MapEntry<String, ToolActivityEntry>>[];
    MapEntry<String, ToolActivityEntry>? lastUsed;

    for (final entry in entries.entries) {
      if (entry.value.favorite) favorites.add(entry.key);
      if (entry.value.count == 0) continue;
      successful.add(entry);
      if (lastUsed == null || _compareRecency(entry, lastUsed) < 0) {
        lastUsed = entry;
      }
    }

    successful.sort((left, right) {
      final byCount = right.value.count.compareTo(left.value.count);
      return byCount != 0 ? byCount : _compareRecency(left, right);
    });

    return ToolActivity._(
      lastUsed?.key,
      List.unmodifiable(
        successful.map((entry) => (id: entry.key, count: entry.value.count)),
      ),
      Set.unmodifiable(favorites),
    );
  }

  final String? lastUsedId;
  final List<({String id, int count})> ranked;
  final List<({String id, int count})> recommendations;
  final Set<String> favoriteIds;

  static int _compareRecency(
    MapEntry<String, ToolActivityEntry> left,
    MapEntry<String, ToolActivityEntry> right,
  ) {
    final byOrder = right.value.lastSuccessOrder.compareTo(
      left.value.lastSuccessOrder,
    );
    return byOrder != 0 ? byOrder : left.key.compareTo(right.key);
  }
}
