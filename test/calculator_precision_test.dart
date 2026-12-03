import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/calculator_precision.dart';
import 'package:mining_assistant/application/record_repository.dart';

void main() {
  test(
    'per-calculator choices display immediately and save in selection order',
    () async {
      final records = _ControlledRecords();
      final container = ProviderContainer.test(
        overrides: [recordRepositoryProvider.overrideWithValue(records)],
      );
      final conversion = calculatorDecimalPlacesProvider('unit_conversion');
      final dryYield = calculatorDecimalPlacesProvider('dry_mass_yield');
      final store = container.read(calculatorPrecisionStoreProvider);
      expect(container.read(conversion), defaultDecimalPlaces);
      expect(container.read(dryYield), defaultDecimalPlaces);

      final first = store.setDecimalPlaces('unit_conversion', 2);
      final second = store.setDecimalPlaces('unit_conversion', 5);
      expect(container.read(conversion), 5);
      expect(records.writes, isEmpty);

      records.initial.complete({'unit_conversion': 6, 'dry_mass_yield': 0});
      await _settle();
      expect(container.read(conversion), 5);
      expect(container.read(dryYield), 0);
      expect(records.writes.map((write) => write.places), [2]);
      records.writes.single.completion.complete();
      await first;
      await _settle();
      expect(container.read(conversion), 5);
      expect(records.writes.map((write) => write.places), [2, 5]);
      records.writes.last.completion.complete();
      await second;
      expect(container.read(conversion), 5);
      expect(records.saved, {'unit_conversion': 5});
    },
  );

  test(
    'failed preferences report failure, restore saved value, and can retry',
    () async {
      final records = _ControlledRecords();
      final container = ProviderContainer.test(
        overrides: [recordRepositoryProvider.overrideWithValue(records)],
      );
      final provider = calculatorDecimalPlacesProvider('unit_conversion');
      final store = container.read(calculatorPrecisionStoreProvider);
      records.initial.complete({'unit_conversion': 4});
      await _settle();
      expect(container.read(provider), 4);

      final error = StateError('write failed');
      final failed = store.setDecimalPlaces('unit_conversion', 2);
      final check = expectLater(failed, throwsA(same(error)));
      expect(container.read(provider), 2);
      await _settle();
      records.writes.single.completion.completeError(error);
      await check;
      expect(container.read(provider), 4);

      final earlier = store.setDecimalPlaces('unit_conversion', 3);
      final earlierCheck = expectLater(earlier, throwsA(same(error)));
      final later = store.setDecimalPlaces('unit_conversion', 1);
      await _settle();
      records.writes.last.completion.completeError(error);
      await earlierCheck;
      await _settle();
      expect(container.read(provider), 1);
      records.writes.last.completion.complete();
      await later;
      expect(records.saved, {'unit_conversion': 1});

      await expectLater(
        store.setDecimalPlaces('unit_conversion', 7),
        throwsRangeError,
      );
      expect(container.read(provider), 1);
    },
  );
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

class _ControlledRecords
    implements RecordRepository, CalculatorPrecisionRepository {
  final initial = Completer<Map<String, int>>();
  final saved = <String, int>{};
  final writes = <({String id, int places, Completer<void> completion})>[];

  @override
  Future<Map<String, int>> readDecimalPlaces() => initial.future;

  @override
  Future<void> writeDecimalPlaces(
    String calculatorId,
    int decimalPlaces,
  ) async {
    final completion = Completer<void>();
    writes.add((
      id: calculatorId,
      places: decimalPlaces,
      completion: completion,
    ));
    await completion.future;
    saved[calculatorId] = decimalPlaces;
  }

  @override
  Future<int> append(CalculationSnapshot snapshot) =>
      throw UnimplementedError();

  @override
  Future<void> deleteById(int id) => throw UnimplementedError();

  @override
  Future<void> updateMemo(int id, String? memo) => throw UnimplementedError();

  @override
  Future<List<SavedCalculation>> readAll() async => const [];

  @override
  Stream<List<SavedCalculation>> watchAll() => const Stream.empty();

  @override
  Stream<int> watchCount() => const Stream.empty();
}
