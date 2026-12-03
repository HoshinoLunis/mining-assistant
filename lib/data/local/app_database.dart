import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:mining_core/mining_core.dart';

import '../../application/app_preferences.dart';
import '../../application/calculator_precision.dart';
import '../../application/custom_formula_repository.dart';
import '../../application/record_repository.dart';
import '../../application/tool_activity.dart';

part 'app_database.g.dart';
part 'drift_custom_formulas.dart';

class CalculationRecords extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get formulaId => text()();
  TextColumn get formulaVersion => text()();
  IntColumn get calculatedAtMicros => integer()();
  TextColumn get inputsJson => text()();
  TextColumn get resultsJson => text()();
  TextColumn get notesJson => text().nullable()();
  TextColumn get memo => text().nullable()();
  TextColumn get metadataJson => text().nullable()();
}

class CalculatorPrecisions extends Table {
  TextColumn get calculatorId => text()();
  IntColumn get decimalPlaces => integer().customConstraint(
    'NOT NULL CHECK (decimal_places BETWEEN 0 AND 6)',
  )();

  @override
  Set<Column<Object>> get primaryKey => {calculatorId};
}

class AppPreferences extends Table {
  TextColumn get preferenceKey => text()();
  TextColumn get preferenceValue => text()();

  @override
  Set<Column<Object>> get primaryKey => {preferenceKey};
}

@DataClassName('ToolActivityRow')
class ToolActivities extends Table {
  TextColumn get toolId => text()();
  IntColumn get successCount => integer().withDefault(const Constant(0))();
  IntColumn get lastSuccessOrder => integer().withDefault(const Constant(0))();
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {toolId};
}

@DriftDatabase(
  tables: [
    CalculationRecords,
    CalculatorPrecisions,
    ToolActivities,
    AppPreferences,
    CustomFormulas,
  ],
)
class AppDatabase extends _$AppDatabase
    implements
        RecordRepository,
        PagedRecordRepository,
        CalculatorPrecisionRepository,
        ToolActivityRepository,
        AppPreferencesRepository {
  AppDatabase(super.executor);

  late final CustomFormulaRepository customFormulaRepository =
      _DriftCustomFormulaRepository(this);

  final _decodedRecords = <int, ({String? memo, SavedCalculation record})>{};

  static const _recentRecordsIndexSql =
      'CREATE INDEX IF NOT EXISTS idx_calculation_records_recent '
      'ON calculation_records (calculated_at_micros DESC, id DESC)';

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      await customStatement(_recentRecordsIndexSql);
    },
    onUpgrade: (migrator, from, to) => transaction(() async {
      if (from < 2) {
        await migrator.addColumn(
          calculationRecords,
          calculationRecords.notesJson,
        );
        await migrator.createTable(calculatorPrecisions);
      }
      if (from < 3) {
        await migrator.createTable(toolActivities);
      }
      if (from < 4) {
        await migrator.addColumn(calculationRecords, calculationRecords.memo);
      }
      if (from < 5) {
        await migrator.createTable(appPreferences);
        await customStatement(_recentRecordsIndexSql);
      }
      if (from < 6) {
        await migrator.addColumn(
          calculationRecords,
          calculationRecords.metadataJson,
        );
        await migrator.createTable(customFormulas);
      }
    }),
  );

  @override
  Future<Map<String, ToolActivityEntry>> readToolActivity() async => {
    for (final row in await select(toolActivities).get())
      row.toolId: (
        count: row.successCount,
        lastSuccessOrder: row.lastSuccessOrder,
        favorite: row.favorite,
      ),
  };

  @override
  Future<void> recordToolSuccess(String id) async {
    await customUpdate(
      '''
      INSERT INTO tool_activities (tool_id, success_count, last_success_order)
      VALUES (?, 1, (
        SELECT COALESCE(MAX(last_success_order), 0) + 1 FROM tool_activities
      ))
      ON CONFLICT (tool_id) DO UPDATE SET
        success_count = tool_activities.success_count + 1,
        last_success_order = excluded.last_success_order
      ''',
      variables: [Variable<String>(id)],
      updates: {toolActivities},
    );
  }

  @override
  Future<void> toggleToolFavorite(String id) async {
    await customUpdate(
      '''
      INSERT INTO tool_activities (tool_id, favorite) VALUES (?, 1)
      ON CONFLICT (tool_id) DO UPDATE SET favorite = NOT tool_activities.favorite
      ''',
      variables: [Variable<String>(id)],
      updates: {toolActivities},
    );
  }

  @override
  Future<Map<String, int>> readDecimalPlaces() async => {
    for (final row in await select(calculatorPrecisions).get())
      row.calculatorId: row.decimalPlaces,
  };

  @override
  Future<void> writeDecimalPlaces(
    String calculatorId,
    int decimalPlaces,
  ) async {
    await into(calculatorPrecisions).insertOnConflictUpdate(
      CalculatorPrecisionsCompanion.insert(
        calculatorId: calculatorId,
        decimalPlaces: decimalPlaces,
      ),
    );
  }

  @override
  Future<int> append(CalculationSnapshot snapshot) {
    return into(calculationRecords).insert(
      CalculationRecordsCompanion.insert(
        formulaId: snapshot.formulaId,
        formulaVersion: snapshot.formulaVersion,
        calculatedAtMicros: snapshot.calculatedAt.microsecondsSinceEpoch,
        inputsJson: jsonEncode(
          snapshot.inputs.map(
            (name, p) => MapEntry(name, {
              'raw': p.raw,
              'unit': p.unit,
              'basis': p.basis,
            }),
          ),
        ),
        resultsJson: jsonEncode(
          snapshot.results.map(
            (name, r) => MapEntry(name, {
              'value': r.value,
              'unit': r.unit,
              'basis': r.basis,
            }),
          ),
        ),
        notesJson: Value(
          snapshot.notes.isEmpty ? null : jsonEncode(snapshot.notes),
        ),
        memo: Value(snapshot.memo),
        metadataJson: Value(snapshot.metadataJson),
      ),
    );
  }

  @override
  Future<void> deleteById(int id) async {
    await (delete(calculationRecords)..where((row) => row.id.equals(id))).go();
    _decodedRecords.remove(id);
  }

  @override
  Future<void> updateMemo(int id, String? memo) async {
    final normalized = normalizeRecordMemo(memo);
    await (update(calculationRecords)..where((row) => row.id.equals(id))).write(
      CalculationRecordsCompanion(memo: Value(normalized)),
    );
  }

  @override
  Future<List<SavedCalculation>> readAll() async {
    final query = select(calculationRecords)
      ..orderBy([(r) => OrderingTerm.asc(r.id)]);
    return _decodeRows(await query.get());
  }

  @override
  Stream<List<SavedCalculation>> watchAll() {
    final query = select(calculationRecords)
      ..orderBy([
        (r) => OrderingTerm.desc(r.calculatedAtMicros),
        (r) => OrderingTerm.desc(r.id),
      ]);
    return query.watch().map(_decodeRows);
  }

  @override
  Stream<List<HistoryKey>> watchHistoryKeys() =>
      customSelect(
        'SELECT id, formula_id, memo FROM calculation_records '
        'ORDER BY calculated_at_micros DESC, id DESC',
        readsFrom: {calculationRecords},
      ).watch().map(
        (rows) => [
          for (final row in rows)
            (
              id: row.read<int>('id'),
              formulaId: row.read<String>('formula_id'),
              memo: normalizeRecordMemo(row.readNullable<String>('memo')),
            ),
        ],
      );

  @override
  Future<List<SavedCalculation>> readHistoryRecords(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final query = select(calculationRecords)..where((r) => r.id.isIn(ids));
    // The page owns its visible records. Scanning for search must not retain
    // the decoded inputs and results for every record in the database cache.
    return (await query.get()).map(_decodeRecord).toList(growable: false);
  }

  List<SavedCalculation> _decodeRows(List<CalculationRecord> rows) {
    final records = rows.map(_savedCalculation).toList(growable: false);
    if (_decodedRecords.length > rows.length) {
      final activeIds = {for (final row in rows) row.id};
      _decodedRecords.removeWhere((id, _) => !activeIds.contains(id));
    }
    return records;
  }

  SavedCalculation _savedCalculation(CalculationRecord row) {
    final cached = _decodedRecords[row.id];
    if (cached != null &&
        cached.memo == row.memo &&
        cached.record.snapshot.metadataJson == row.metadataJson) {
      return cached.record;
    }

    final record = _decodeRecord(row);
    _decodedRecords[row.id] = (memo: row.memo, record: record);
    return record;
  }

  SavedCalculation _decodeRecord(CalculationRecord row) {
    final inputs = jsonDecode(row.inputsJson) as Map<String, dynamic>;
    final results = jsonDecode(row.resultsJson) as Map<String, dynamic>;
    final record = (
      id: row.id,
      snapshot: CalculationSnapshot(
        formulaId: row.formulaId,
        formulaVersion: row.formulaVersion,
        calculatedAt: DateTime.fromMicrosecondsSinceEpoch(
          row.calculatedAtMicros,
          isUtc: true,
        ),
        inputs: Map.unmodifiable(
          inputs.map(
            (key, p) => MapEntry(key, (
              raw: p['raw'] as String,
              unit: p['unit'] as String,
              basis: p['basis'] as String,
            )),
          ),
        ),
        results: Map.unmodifiable(
          results.map(
            (key, r) => MapEntry(key, (
              value: (r['value'] as num).toDouble(),
              unit: r['unit'] as String,
              basis: r['basis'] as String,
            )),
          ),
        ),
        notes: row.notesJson == null
            ? const []
            : List<String>.unmodifiable(
                List<String>.from(jsonDecode(row.notesJson!) as List),
              ),
        memo: row.memo,
        metadataJson: row.metadataJson,
      ),
    );
    return record;
  }

  @override
  Future<void> close() {
    _decodedRecords.clear();
    return super.close();
  }

  @override
  Future<String?> readPreference(String preferenceKey) async {
    final query = select(appPreferences)
      ..where((row) => row.preferenceKey.equals(preferenceKey));
    final row = await query.getSingleOrNull();
    return row?.preferenceValue;
  }

  @override
  Future<void> writePreference(
    String preferenceKey,
    String preferenceValue,
  ) async {
    await into(appPreferences).insertOnConflictUpdate(
      AppPreferencesCompanion.insert(
        preferenceKey: preferenceKey,
        preferenceValue: preferenceValue,
      ),
    );
  }

  @override
  Stream<int> watchCount() => calculationRecords.count().watchSingle();
}
