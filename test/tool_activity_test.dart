import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/application/tool_activity.dart';
import 'package:mining_assistant/data/local/app_database.dart';

void main() {
  test(
    'activity persists across reopen and ranks by count then recency',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'mining_activity_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/activity.sqlite');
      final database = AppDatabase(NativeDatabase(file));
      final container = _container(database);
      final store = container.read(toolActivityStoreProvider);
      const ranking = [
        (id: 'a', count: 3),
        (id: 'b', count: 2),
        (id: 'c', count: 2),
        (id: 'd', count: 1),
      ];

      try {
        // Enqueue all actions without yielding to the database.
        final writes = Future.wait([
          for (final id in ['a', 'a', 'a', 'b', 'c', 'c', 'b', 'd'])
            store.recordSuccess(id),
          store.toggleFavorite('b'),
          store.toggleFavorite('b'),
          store.toggleFavorite('unit_handbook'),
        ]);
        final optimistic = container.read(toolActivityProvider);
        expect(optimistic.lastUsedId, 'd');
        expect(optimistic.ranked, ranking);
        expect(optimistic.recommendations, ranking.take(3));
        expect(optimistic.favoriteIds, {'unit_handbook'});
        await writes;
        expect(await database.watchCount().first, 0);
        expect(await database.readDecimalPlaces(), isEmpty);
      } finally {
        await database.close();
      }

      final reopened = AppDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      final restarted = _container(reopened);
      final loaded = Completer<ToolActivity>();
      restarted.listen(toolActivityProvider, (_, next) {
        if (next.lastUsedId != null) loaded.complete(next);
      });
      final restored = await loaded.future;
      expect(restored.lastUsedId, 'd');
      expect(restored.ranked, ranking);
      expect(restored.recommendations, ranking.take(3));
      expect(restored.favoriteIds, {'unit_handbook'});
      expect(() => restored.ranked.clear(), throwsUnsupportedError);
      expect(() => restored.recommendations.clear(), throwsUnsupportedError);
      expect(() => restored.favoriteIds.clear(), throwsUnsupportedError);
    },
  );

  test('rapid SQLite writes retain every success and each toggle', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await Future.wait([
      for (var index = 0; index < 9; index++) ...[
        database.recordToolSuccess('a'),
        database.toggleToolFavorite('a'),
        database.recordToolSuccess('b'),
      ],
    ]);
    await database.recordToolSuccess('a');
    final rows = await database.readToolActivity();
    expect(rows['a'], (count: 10, lastSuccessOrder: 19, favorite: true));
    expect(rows['b']!.count, 9);
    expect(rows['b']!.favorite, isFalse);
    expect(ToolActivity.fromEntries(rows).lastUsedId, 'a');
  });

  test(
    'v2 upgrade preserves history and precision without deriving activity',
    () async {
      final database = AppDatabase(
        NativeDatabase.memory(
          setup: (db) => db.execute('''
          CREATE TABLE calculation_records (
            id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
            formula_id TEXT NOT NULL,
            formula_version TEXT NOT NULL,
            calculated_at_micros INTEGER NOT NULL,
            inputs_json TEXT NOT NULL,
            results_json TEXT NOT NULL,
            notes_json TEXT NULL
          );
          CREATE TABLE calculator_precisions (
            calculator_id TEXT NOT NULL PRIMARY KEY,
            decimal_places INTEGER NOT NULL CHECK (decimal_places BETWEEN 0 AND 6)
          );
          INSERT INTO calculation_records VALUES
            (7, 'dry_mass_yield', '1', 111,
             '{"mass":{"raw":" 1.2000 ","unit":"kg","basis":"干矿"}}',
             '{"yield":{"value":12.3456789,"unit":"%","basis":"干矿"}}',
             '["已保存说明"]');
          INSERT INTO calculator_precisions VALUES ('dry_mass_yield', 6);
          PRAGMA user_version = 2;
          '''),
        ),
      );
      addTearDown(database.close);
      expect(await database.readToolActivity(), isEmpty);
      expect(await database.readDecimalPlaces(), {'dry_mass_yield': 6});
      final saved = (await database.readAll()).single;
      expect(saved.id, 7);
      expect(saved.snapshot.formulaId, 'dry_mass_yield');
      expect(saved.snapshot.formulaVersion, '1');
      expect(saved.snapshot.calculatedAt.microsecondsSinceEpoch, 111);
      expect(saved.snapshot.inputs['mass']!.raw, ' 1.2000 ');
      expect(saved.snapshot.results['yield']!.value, 12.3456789);
      expect(saved.snapshot.notes, ['已保存说明']);
      await database.recordToolSuccess('dry_mass_yield');
      expect((await database.readToolActivity()).values.single.count, 1);
      expect(await database.watchCount().first, 1);
      expect(await database.readDecimalPlaces(), {'dry_mass_yield': 6});
      expect(
        (await database.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version'),
        6,
      );
    },
  );

  test('record-only overrides get isolated in-memory activity', () async {
    final records = _RecordsOnly();
    final first = _container(records);
    final second = _container(records);
    final store = first.read(toolActivityStoreProvider);
    await store.recordSuccess('a');
    await store.toggleFavorite('a');
    expect(first.read(toolActivityProvider).favoriteIds, {'a'});
    expect(first.read(toolActivityProvider).lastUsedId, 'a');
    expect(second.read(toolActivityProvider).favoriteIds, isEmpty);
    expect(second.read(toolActivityProvider).lastUsedId, isNull);
  });

  test('failed optimistic writes roll back and later writes persist', () async {
    final records = _FailingActivityRecords();
    final container = _container(records);
    final store = container.read(toolActivityStoreProvider);

    final failedSuccess = expectLater(
      store.recordSuccess('a'),
      throwsStateError,
    );
    final failedFavorite = expectLater(
      store.toggleFavorite('a'),
      throwsStateError,
    );
    expect(container.read(toolActivityProvider).lastUsedId, 'a');
    expect(container.read(toolActivityProvider).favoriteIds, {'a'});
    final laterSuccess = store.recordSuccess('b');
    final laterFavorite = store.toggleFavorite('a');
    expect(container.read(toolActivityProvider).favoriteIds, isEmpty);

    await Future.wait([
      failedSuccess,
      failedFavorite,
      laterSuccess,
      laterFavorite,
    ]);
    final settled = container.read(toolActivityProvider);
    expect(settled.lastUsedId, 'b');
    expect(settled.ranked, [(id: 'b', count: 1)]);
    expect(settled.favoriteIds, {'a'});
    expect(records.savedSuccesses, ['b']);
    expect(records.savedFavorites, {'a'});
  });

  test(
    'successful persistence does not emit duplicate toolActivity notifications',
    () async {
      final records = _FailingActivityRecords().._failFavorite = false;
      final container = _container(records);
      var notifications = 0;
      container.listen(toolActivityProvider, (_, _) => notifications++);
      // Flush initial microtask _load() on empty repository.
      await Future<void>.delayed(Duration.zero);
      await container.pump();
      expect(notifications, 0);

      final store = container.read(toolActivityStoreProvider);
      final gate1 = Completer<void>();
      records.gate = gate1;
      final pendingSuccess = store.recordSuccess('b');
      await container.pump();
      expect(notifications, 1);

      gate1.complete();
      await pendingSuccess;
      await container.pump();
      expect(notifications, 1);

      final gate2 = Completer<void>();
      records.gate = gate2;
      final pendingFavorite = store.toggleFavorite('b');
      await container.pump();
      expect(notifications, 2);

      gate2.complete();
      await pendingFavorite;
      await container.pump();
      expect(notifications, 2);

      // Failed write emits optimistic notification first, then rollback notification.
      final gate3 = Completer<void>();
      records.gate = gate3;
      final failed = expectLater(store.recordSuccess('a'), throwsStateError);
      await container.pump();
      expect(notifications, 3);

      gate3.complete();
      await failed;
      await container.pump();
      expect(notifications, 4);
    },
  );
}

ProviderContainer _container(RecordRepository records) =>
    ProviderContainer.test(
      overrides: [recordRepositoryProvider.overrideWithValue(records)],
    );

class _RecordsOnly implements RecordRepository {
  @override
  Future<int> append(CalculationSnapshot snapshot) =>
      throw UnimplementedError();

  @override
  Future<void> deleteById(int id) => throw UnimplementedError();

  @override
  Future<void> updateMemo(int id, String? memo) => throw UnimplementedError();

  @override
  Future<List<SavedCalculation>> readAll() => throw UnimplementedError();

  @override
  Stream<List<SavedCalculation>> watchAll() => throw UnimplementedError();

  @override
  Stream<int> watchCount() => throw UnimplementedError();
}

class _FailingActivityRecords extends _RecordsOnly
    implements ToolActivityRepository {
  final savedSuccesses = <String>[];
  final savedFavorites = <String>{};
  Completer<void>? gate;
  var _failFavorite = true;

  @override
  Future<Map<String, ToolActivityEntry>> readToolActivity() async => {};

  @override
  Future<void> recordToolSuccess(String id) async {
    await gate?.future;
    if (id == 'a') throw StateError('failed success');
    savedSuccesses.add(id);
  }

  @override
  Future<void> toggleToolFavorite(String id) async {
    await gate?.future;
    if (_failFavorite) {
      _failFavorite = false;
      throw StateError('failed favorite');
    }
    if (!savedFavorites.remove(id)) savedFavorites.add(id);
  }
}
