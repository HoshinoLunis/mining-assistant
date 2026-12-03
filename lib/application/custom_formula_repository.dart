import 'dart:math';

import 'package:mining_core/mining_core.dart';

String newCustomFormulaId() {
  final random = Random.secure();
  final suffix = List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  return 'cf_$suffix';
}

abstract interface class CustomFormulaRepository {
  /// Emits newest updates first, using descending id to break ties.
  Stream<List<CustomFormulaSpec>> watchAll();
  Future<List<CustomFormulaSpec>> readAll();
  Future<CustomFormulaSpec?> readById(String id);
  Future<void> upsert(CustomFormulaSpec formula);
  Future<void> upsertAll(Iterable<CustomFormulaSpec> formulas);
  Future<void> deleteById(String id);
  Future<void> deleteByIds(Iterable<String> ids);
}
