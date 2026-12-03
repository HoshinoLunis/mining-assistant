part of 'app_database.dart';

class CustomFormulas extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get astJson => text()();
  TextColumn get variablesJson => text()();
  TextColumn get resultLabel => text()();
  TextColumn get resultUnit => text().withDefault(const Constant(''))();
  IntColumn get defaultDecimalPlaces => integer()
      .withDefault(const Constant(3))
      .check(
        const CustomExpression<bool>('default_decimal_places BETWEEN 0 AND 6'),
      )();
  IntColumn get createdAtMicros => integer()();
  IntColumn get updatedAtMicros => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Shares the application's connection while keeping record and formula IDs
/// distinct in the repository interfaces.
final class _DriftCustomFormulaRepository implements CustomFormulaRepository {
  _DriftCustomFormulaRepository(this._database);

  final AppDatabase _database;

  SimpleSelectStatement<$CustomFormulasTable, CustomFormula> _ordered() =>
      _database.select(_database.customFormulas)..orderBy([
        (r) => OrderingTerm.desc(r.updatedAtMicros),
        (r) => OrderingTerm.desc(r.id),
      ]);

  @override
  Stream<List<CustomFormulaSpec>> watchAll() =>
      _ordered().watch().map(_decodeAll);

  @override
  Future<List<CustomFormulaSpec>> readAll() async =>
      _decodeAll(await _ordered().get());

  @override
  Future<CustomFormulaSpec?> readById(String id) async {
    final query = _database.select(_database.customFormulas)
      ..where((row) => row.id.equals(id));
    final row = await query.getSingleOrNull();
    return row == null ? null : _decode(row);
  }

  @override
  Future<void> upsert(CustomFormulaSpec formula) async {
    await _database
        .into(_database.customFormulas)
        .insertOnConflictUpdate(_encode(formula));
  }

  @override
  Future<void> upsertAll(Iterable<CustomFormulaSpec> formulas) async {
    final rows = formulas.map(_encode).toList();
    await _database.batch((batch) {
      batch.insertAllOnConflictUpdate(_database.customFormulas, rows);
    });
  }

  @override
  Future<void> deleteById(String id) => deleteByIds([id]);

  @override
  Future<void> deleteByIds(Iterable<String> ids) async {
    if (ids.isEmpty) return;
    await (_database.delete(
      _database.customFormulas,
    )..where((row) => row.id.isIn(ids))).go();
  }

  static List<CustomFormulaSpec> _decodeAll(List<CustomFormula> rows) =>
      List.unmodifiable(rows.map(_decode));

  static CustomFormulaSpec _decode(CustomFormula row) => CustomFormulaSpec(
    id: row.id,
    name: row.name,
    description: row.description,
    ast: ExprNode.fromJson(jsonDecode(row.astJson)),
    variables: (jsonDecode(row.variablesJson) as List<Object?>)
        .map(CustomFormulaVariable.fromJson)
        .toList(),
    resultLabel: row.resultLabel,
    resultUnit: row.resultUnit,
    defaultDecimalPlaces: row.defaultDecimalPlaces,
    createdAt: DateTime.fromMicrosecondsSinceEpoch(
      row.createdAtMicros,
      isUtc: true,
    ),
    updatedAt: DateTime.fromMicrosecondsSinceEpoch(
      row.updatedAtMicros,
      isUtc: true,
    ),
  );

  static CustomFormulasCompanion _encode(CustomFormulaSpec formula) {
    formula.validate();
    return CustomFormulasCompanion.insert(
      id: formula.id,
      name: formula.name,
      description: Value(formula.description),
      astJson: jsonEncode(formula.ast.toJson()),
      variablesJson: jsonEncode(
        formula.variables.map((variable) => variable.toJson()).toList(),
      ),
      resultLabel: formula.resultLabel,
      resultUnit: Value(formula.resultUnit),
      defaultDecimalPlaces: Value(formula.defaultDecimalPlaces),
      createdAtMicros: formula.createdAt.microsecondsSinceEpoch,
      updatedAtMicros: formula.updatedAt.microsecondsSinceEpoch,
    );
  }
}
