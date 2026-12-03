// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $CalculationRecordsTable extends CalculationRecords
    with TableInfo<$CalculationRecordsTable, CalculationRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CalculationRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _formulaIdMeta = const VerificationMeta(
    'formulaId',
  );
  @override
  late final GeneratedColumn<String> formulaId = GeneratedColumn<String>(
    'formula_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _formulaVersionMeta = const VerificationMeta(
    'formulaVersion',
  );
  @override
  late final GeneratedColumn<String> formulaVersion = GeneratedColumn<String>(
    'formula_version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _calculatedAtMicrosMeta =
      const VerificationMeta('calculatedAtMicros');
  @override
  late final GeneratedColumn<int> calculatedAtMicros = GeneratedColumn<int>(
    'calculated_at_micros',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _inputsJsonMeta = const VerificationMeta(
    'inputsJson',
  );
  @override
  late final GeneratedColumn<String> inputsJson = GeneratedColumn<String>(
    'inputs_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _resultsJsonMeta = const VerificationMeta(
    'resultsJson',
  );
  @override
  late final GeneratedColumn<String> resultsJson = GeneratedColumn<String>(
    'results_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _notesJsonMeta = const VerificationMeta(
    'notesJson',
  );
  @override
  late final GeneratedColumn<String> notesJson = GeneratedColumn<String>(
    'notes_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _memoMeta = const VerificationMeta('memo');
  @override
  late final GeneratedColumn<String> memo = GeneratedColumn<String>(
    'memo',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _metadataJsonMeta = const VerificationMeta(
    'metadataJson',
  );
  @override
  late final GeneratedColumn<String> metadataJson = GeneratedColumn<String>(
    'metadata_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    formulaId,
    formulaVersion,
    calculatedAtMicros,
    inputsJson,
    resultsJson,
    notesJson,
    memo,
    metadataJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'calculation_records';
  @override
  VerificationContext validateIntegrity(
    Insertable<CalculationRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('formula_id')) {
      context.handle(
        _formulaIdMeta,
        formulaId.isAcceptableOrUnknown(data['formula_id']!, _formulaIdMeta),
      );
    } else if (isInserting) {
      context.missing(_formulaIdMeta);
    }
    if (data.containsKey('formula_version')) {
      context.handle(
        _formulaVersionMeta,
        formulaVersion.isAcceptableOrUnknown(
          data['formula_version']!,
          _formulaVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_formulaVersionMeta);
    }
    if (data.containsKey('calculated_at_micros')) {
      context.handle(
        _calculatedAtMicrosMeta,
        calculatedAtMicros.isAcceptableOrUnknown(
          data['calculated_at_micros']!,
          _calculatedAtMicrosMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_calculatedAtMicrosMeta);
    }
    if (data.containsKey('inputs_json')) {
      context.handle(
        _inputsJsonMeta,
        inputsJson.isAcceptableOrUnknown(data['inputs_json']!, _inputsJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_inputsJsonMeta);
    }
    if (data.containsKey('results_json')) {
      context.handle(
        _resultsJsonMeta,
        resultsJson.isAcceptableOrUnknown(
          data['results_json']!,
          _resultsJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_resultsJsonMeta);
    }
    if (data.containsKey('notes_json')) {
      context.handle(
        _notesJsonMeta,
        notesJson.isAcceptableOrUnknown(data['notes_json']!, _notesJsonMeta),
      );
    }
    if (data.containsKey('memo')) {
      context.handle(
        _memoMeta,
        memo.isAcceptableOrUnknown(data['memo']!, _memoMeta),
      );
    }
    if (data.containsKey('metadata_json')) {
      context.handle(
        _metadataJsonMeta,
        metadataJson.isAcceptableOrUnknown(
          data['metadata_json']!,
          _metadataJsonMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CalculationRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CalculationRecord(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      formulaId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}formula_id'],
      )!,
      formulaVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}formula_version'],
      )!,
      calculatedAtMicros: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}calculated_at_micros'],
      )!,
      inputsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}inputs_json'],
      )!,
      resultsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}results_json'],
      )!,
      notesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes_json'],
      ),
      memo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}memo'],
      ),
      metadataJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}metadata_json'],
      ),
    );
  }

  @override
  $CalculationRecordsTable createAlias(String alias) {
    return $CalculationRecordsTable(attachedDatabase, alias);
  }
}

class CalculationRecord extends DataClass
    implements Insertable<CalculationRecord> {
  final int id;
  final String formulaId;
  final String formulaVersion;
  final int calculatedAtMicros;
  final String inputsJson;
  final String resultsJson;
  final String? notesJson;
  final String? memo;
  final String? metadataJson;
  const CalculationRecord({
    required this.id,
    required this.formulaId,
    required this.formulaVersion,
    required this.calculatedAtMicros,
    required this.inputsJson,
    required this.resultsJson,
    this.notesJson,
    this.memo,
    this.metadataJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['formula_id'] = Variable<String>(formulaId);
    map['formula_version'] = Variable<String>(formulaVersion);
    map['calculated_at_micros'] = Variable<int>(calculatedAtMicros);
    map['inputs_json'] = Variable<String>(inputsJson);
    map['results_json'] = Variable<String>(resultsJson);
    if (!nullToAbsent || notesJson != null) {
      map['notes_json'] = Variable<String>(notesJson);
    }
    if (!nullToAbsent || memo != null) {
      map['memo'] = Variable<String>(memo);
    }
    if (!nullToAbsent || metadataJson != null) {
      map['metadata_json'] = Variable<String>(metadataJson);
    }
    return map;
  }

  CalculationRecordsCompanion toCompanion(bool nullToAbsent) {
    return CalculationRecordsCompanion(
      id: Value(id),
      formulaId: Value(formulaId),
      formulaVersion: Value(formulaVersion),
      calculatedAtMicros: Value(calculatedAtMicros),
      inputsJson: Value(inputsJson),
      resultsJson: Value(resultsJson),
      notesJson: notesJson == null && nullToAbsent
          ? const Value.absent()
          : Value(notesJson),
      memo: memo == null && nullToAbsent ? const Value.absent() : Value(memo),
      metadataJson: metadataJson == null && nullToAbsent
          ? const Value.absent()
          : Value(metadataJson),
    );
  }

  factory CalculationRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CalculationRecord(
      id: serializer.fromJson<int>(json['id']),
      formulaId: serializer.fromJson<String>(json['formulaId']),
      formulaVersion: serializer.fromJson<String>(json['formulaVersion']),
      calculatedAtMicros: serializer.fromJson<int>(json['calculatedAtMicros']),
      inputsJson: serializer.fromJson<String>(json['inputsJson']),
      resultsJson: serializer.fromJson<String>(json['resultsJson']),
      notesJson: serializer.fromJson<String?>(json['notesJson']),
      memo: serializer.fromJson<String?>(json['memo']),
      metadataJson: serializer.fromJson<String?>(json['metadataJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'formulaId': serializer.toJson<String>(formulaId),
      'formulaVersion': serializer.toJson<String>(formulaVersion),
      'calculatedAtMicros': serializer.toJson<int>(calculatedAtMicros),
      'inputsJson': serializer.toJson<String>(inputsJson),
      'resultsJson': serializer.toJson<String>(resultsJson),
      'notesJson': serializer.toJson<String?>(notesJson),
      'memo': serializer.toJson<String?>(memo),
      'metadataJson': serializer.toJson<String?>(metadataJson),
    };
  }

  CalculationRecord copyWith({
    int? id,
    String? formulaId,
    String? formulaVersion,
    int? calculatedAtMicros,
    String? inputsJson,
    String? resultsJson,
    Value<String?> notesJson = const Value.absent(),
    Value<String?> memo = const Value.absent(),
    Value<String?> metadataJson = const Value.absent(),
  }) => CalculationRecord(
    id: id ?? this.id,
    formulaId: formulaId ?? this.formulaId,
    formulaVersion: formulaVersion ?? this.formulaVersion,
    calculatedAtMicros: calculatedAtMicros ?? this.calculatedAtMicros,
    inputsJson: inputsJson ?? this.inputsJson,
    resultsJson: resultsJson ?? this.resultsJson,
    notesJson: notesJson.present ? notesJson.value : this.notesJson,
    memo: memo.present ? memo.value : this.memo,
    metadataJson: metadataJson.present ? metadataJson.value : this.metadataJson,
  );
  CalculationRecord copyWithCompanion(CalculationRecordsCompanion data) {
    return CalculationRecord(
      id: data.id.present ? data.id.value : this.id,
      formulaId: data.formulaId.present ? data.formulaId.value : this.formulaId,
      formulaVersion: data.formulaVersion.present
          ? data.formulaVersion.value
          : this.formulaVersion,
      calculatedAtMicros: data.calculatedAtMicros.present
          ? data.calculatedAtMicros.value
          : this.calculatedAtMicros,
      inputsJson: data.inputsJson.present
          ? data.inputsJson.value
          : this.inputsJson,
      resultsJson: data.resultsJson.present
          ? data.resultsJson.value
          : this.resultsJson,
      notesJson: data.notesJson.present ? data.notesJson.value : this.notesJson,
      memo: data.memo.present ? data.memo.value : this.memo,
      metadataJson: data.metadataJson.present
          ? data.metadataJson.value
          : this.metadataJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CalculationRecord(')
          ..write('id: $id, ')
          ..write('formulaId: $formulaId, ')
          ..write('formulaVersion: $formulaVersion, ')
          ..write('calculatedAtMicros: $calculatedAtMicros, ')
          ..write('inputsJson: $inputsJson, ')
          ..write('resultsJson: $resultsJson, ')
          ..write('notesJson: $notesJson, ')
          ..write('memo: $memo, ')
          ..write('metadataJson: $metadataJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    formulaId,
    formulaVersion,
    calculatedAtMicros,
    inputsJson,
    resultsJson,
    notesJson,
    memo,
    metadataJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CalculationRecord &&
          other.id == this.id &&
          other.formulaId == this.formulaId &&
          other.formulaVersion == this.formulaVersion &&
          other.calculatedAtMicros == this.calculatedAtMicros &&
          other.inputsJson == this.inputsJson &&
          other.resultsJson == this.resultsJson &&
          other.notesJson == this.notesJson &&
          other.memo == this.memo &&
          other.metadataJson == this.metadataJson);
}

class CalculationRecordsCompanion extends UpdateCompanion<CalculationRecord> {
  final Value<int> id;
  final Value<String> formulaId;
  final Value<String> formulaVersion;
  final Value<int> calculatedAtMicros;
  final Value<String> inputsJson;
  final Value<String> resultsJson;
  final Value<String?> notesJson;
  final Value<String?> memo;
  final Value<String?> metadataJson;
  const CalculationRecordsCompanion({
    this.id = const Value.absent(),
    this.formulaId = const Value.absent(),
    this.formulaVersion = const Value.absent(),
    this.calculatedAtMicros = const Value.absent(),
    this.inputsJson = const Value.absent(),
    this.resultsJson = const Value.absent(),
    this.notesJson = const Value.absent(),
    this.memo = const Value.absent(),
    this.metadataJson = const Value.absent(),
  });
  CalculationRecordsCompanion.insert({
    this.id = const Value.absent(),
    required String formulaId,
    required String formulaVersion,
    required int calculatedAtMicros,
    required String inputsJson,
    required String resultsJson,
    this.notesJson = const Value.absent(),
    this.memo = const Value.absent(),
    this.metadataJson = const Value.absent(),
  }) : formulaId = Value(formulaId),
       formulaVersion = Value(formulaVersion),
       calculatedAtMicros = Value(calculatedAtMicros),
       inputsJson = Value(inputsJson),
       resultsJson = Value(resultsJson);
  static Insertable<CalculationRecord> custom({
    Expression<int>? id,
    Expression<String>? formulaId,
    Expression<String>? formulaVersion,
    Expression<int>? calculatedAtMicros,
    Expression<String>? inputsJson,
    Expression<String>? resultsJson,
    Expression<String>? notesJson,
    Expression<String>? memo,
    Expression<String>? metadataJson,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (formulaId != null) 'formula_id': formulaId,
      if (formulaVersion != null) 'formula_version': formulaVersion,
      if (calculatedAtMicros != null)
        'calculated_at_micros': calculatedAtMicros,
      if (inputsJson != null) 'inputs_json': inputsJson,
      if (resultsJson != null) 'results_json': resultsJson,
      if (notesJson != null) 'notes_json': notesJson,
      if (memo != null) 'memo': memo,
      if (metadataJson != null) 'metadata_json': metadataJson,
    });
  }

  CalculationRecordsCompanion copyWith({
    Value<int>? id,
    Value<String>? formulaId,
    Value<String>? formulaVersion,
    Value<int>? calculatedAtMicros,
    Value<String>? inputsJson,
    Value<String>? resultsJson,
    Value<String?>? notesJson,
    Value<String?>? memo,
    Value<String?>? metadataJson,
  }) {
    return CalculationRecordsCompanion(
      id: id ?? this.id,
      formulaId: formulaId ?? this.formulaId,
      formulaVersion: formulaVersion ?? this.formulaVersion,
      calculatedAtMicros: calculatedAtMicros ?? this.calculatedAtMicros,
      inputsJson: inputsJson ?? this.inputsJson,
      resultsJson: resultsJson ?? this.resultsJson,
      notesJson: notesJson ?? this.notesJson,
      memo: memo ?? this.memo,
      metadataJson: metadataJson ?? this.metadataJson,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (formulaId.present) {
      map['formula_id'] = Variable<String>(formulaId.value);
    }
    if (formulaVersion.present) {
      map['formula_version'] = Variable<String>(formulaVersion.value);
    }
    if (calculatedAtMicros.present) {
      map['calculated_at_micros'] = Variable<int>(calculatedAtMicros.value);
    }
    if (inputsJson.present) {
      map['inputs_json'] = Variable<String>(inputsJson.value);
    }
    if (resultsJson.present) {
      map['results_json'] = Variable<String>(resultsJson.value);
    }
    if (notesJson.present) {
      map['notes_json'] = Variable<String>(notesJson.value);
    }
    if (memo.present) {
      map['memo'] = Variable<String>(memo.value);
    }
    if (metadataJson.present) {
      map['metadata_json'] = Variable<String>(metadataJson.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CalculationRecordsCompanion(')
          ..write('id: $id, ')
          ..write('formulaId: $formulaId, ')
          ..write('formulaVersion: $formulaVersion, ')
          ..write('calculatedAtMicros: $calculatedAtMicros, ')
          ..write('inputsJson: $inputsJson, ')
          ..write('resultsJson: $resultsJson, ')
          ..write('notesJson: $notesJson, ')
          ..write('memo: $memo, ')
          ..write('metadataJson: $metadataJson')
          ..write(')'))
        .toString();
  }
}

class $CalculatorPrecisionsTable extends CalculatorPrecisions
    with TableInfo<$CalculatorPrecisionsTable, CalculatorPrecision> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CalculatorPrecisionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _calculatorIdMeta = const VerificationMeta(
    'calculatorId',
  );
  @override
  late final GeneratedColumn<String> calculatorId = GeneratedColumn<String>(
    'calculator_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _decimalPlacesMeta = const VerificationMeta(
    'decimalPlaces',
  );
  @override
  late final GeneratedColumn<int> decimalPlaces = GeneratedColumn<int>(
    'decimal_places',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (decimal_places BETWEEN 0 AND 6)',
  );
  @override
  List<GeneratedColumn> get $columns => [calculatorId, decimalPlaces];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'calculator_precisions';
  @override
  VerificationContext validateIntegrity(
    Insertable<CalculatorPrecision> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('calculator_id')) {
      context.handle(
        _calculatorIdMeta,
        calculatorId.isAcceptableOrUnknown(
          data['calculator_id']!,
          _calculatorIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_calculatorIdMeta);
    }
    if (data.containsKey('decimal_places')) {
      context.handle(
        _decimalPlacesMeta,
        decimalPlaces.isAcceptableOrUnknown(
          data['decimal_places']!,
          _decimalPlacesMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_decimalPlacesMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {calculatorId};
  @override
  CalculatorPrecision map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CalculatorPrecision(
      calculatorId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}calculator_id'],
      )!,
      decimalPlaces: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}decimal_places'],
      )!,
    );
  }

  @override
  $CalculatorPrecisionsTable createAlias(String alias) {
    return $CalculatorPrecisionsTable(attachedDatabase, alias);
  }
}

class CalculatorPrecision extends DataClass
    implements Insertable<CalculatorPrecision> {
  final String calculatorId;
  final int decimalPlaces;
  const CalculatorPrecision({
    required this.calculatorId,
    required this.decimalPlaces,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['calculator_id'] = Variable<String>(calculatorId);
    map['decimal_places'] = Variable<int>(decimalPlaces);
    return map;
  }

  CalculatorPrecisionsCompanion toCompanion(bool nullToAbsent) {
    return CalculatorPrecisionsCompanion(
      calculatorId: Value(calculatorId),
      decimalPlaces: Value(decimalPlaces),
    );
  }

  factory CalculatorPrecision.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CalculatorPrecision(
      calculatorId: serializer.fromJson<String>(json['calculatorId']),
      decimalPlaces: serializer.fromJson<int>(json['decimalPlaces']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'calculatorId': serializer.toJson<String>(calculatorId),
      'decimalPlaces': serializer.toJson<int>(decimalPlaces),
    };
  }

  CalculatorPrecision copyWith({String? calculatorId, int? decimalPlaces}) =>
      CalculatorPrecision(
        calculatorId: calculatorId ?? this.calculatorId,
        decimalPlaces: decimalPlaces ?? this.decimalPlaces,
      );
  CalculatorPrecision copyWithCompanion(CalculatorPrecisionsCompanion data) {
    return CalculatorPrecision(
      calculatorId: data.calculatorId.present
          ? data.calculatorId.value
          : this.calculatorId,
      decimalPlaces: data.decimalPlaces.present
          ? data.decimalPlaces.value
          : this.decimalPlaces,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CalculatorPrecision(')
          ..write('calculatorId: $calculatorId, ')
          ..write('decimalPlaces: $decimalPlaces')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(calculatorId, decimalPlaces);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CalculatorPrecision &&
          other.calculatorId == this.calculatorId &&
          other.decimalPlaces == this.decimalPlaces);
}

class CalculatorPrecisionsCompanion
    extends UpdateCompanion<CalculatorPrecision> {
  final Value<String> calculatorId;
  final Value<int> decimalPlaces;
  final Value<int> rowid;
  const CalculatorPrecisionsCompanion({
    this.calculatorId = const Value.absent(),
    this.decimalPlaces = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CalculatorPrecisionsCompanion.insert({
    required String calculatorId,
    required int decimalPlaces,
    this.rowid = const Value.absent(),
  }) : calculatorId = Value(calculatorId),
       decimalPlaces = Value(decimalPlaces);
  static Insertable<CalculatorPrecision> custom({
    Expression<String>? calculatorId,
    Expression<int>? decimalPlaces,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (calculatorId != null) 'calculator_id': calculatorId,
      if (decimalPlaces != null) 'decimal_places': decimalPlaces,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CalculatorPrecisionsCompanion copyWith({
    Value<String>? calculatorId,
    Value<int>? decimalPlaces,
    Value<int>? rowid,
  }) {
    return CalculatorPrecisionsCompanion(
      calculatorId: calculatorId ?? this.calculatorId,
      decimalPlaces: decimalPlaces ?? this.decimalPlaces,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (calculatorId.present) {
      map['calculator_id'] = Variable<String>(calculatorId.value);
    }
    if (decimalPlaces.present) {
      map['decimal_places'] = Variable<int>(decimalPlaces.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CalculatorPrecisionsCompanion(')
          ..write('calculatorId: $calculatorId, ')
          ..write('decimalPlaces: $decimalPlaces, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ToolActivitiesTable extends ToolActivities
    with TableInfo<$ToolActivitiesTable, ToolActivityRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ToolActivitiesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _toolIdMeta = const VerificationMeta('toolId');
  @override
  late final GeneratedColumn<String> toolId = GeneratedColumn<String>(
    'tool_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _successCountMeta = const VerificationMeta(
    'successCount',
  );
  @override
  late final GeneratedColumn<int> successCount = GeneratedColumn<int>(
    'success_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastSuccessOrderMeta = const VerificationMeta(
    'lastSuccessOrder',
  );
  @override
  late final GeneratedColumn<int> lastSuccessOrder = GeneratedColumn<int>(
    'last_success_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _favoriteMeta = const VerificationMeta(
    'favorite',
  );
  @override
  late final GeneratedColumn<bool> favorite = GeneratedColumn<bool>(
    'favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("favorite" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    toolId,
    successCount,
    lastSuccessOrder,
    favorite,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tool_activities';
  @override
  VerificationContext validateIntegrity(
    Insertable<ToolActivityRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('tool_id')) {
      context.handle(
        _toolIdMeta,
        toolId.isAcceptableOrUnknown(data['tool_id']!, _toolIdMeta),
      );
    } else if (isInserting) {
      context.missing(_toolIdMeta);
    }
    if (data.containsKey('success_count')) {
      context.handle(
        _successCountMeta,
        successCount.isAcceptableOrUnknown(
          data['success_count']!,
          _successCountMeta,
        ),
      );
    }
    if (data.containsKey('last_success_order')) {
      context.handle(
        _lastSuccessOrderMeta,
        lastSuccessOrder.isAcceptableOrUnknown(
          data['last_success_order']!,
          _lastSuccessOrderMeta,
        ),
      );
    }
    if (data.containsKey('favorite')) {
      context.handle(
        _favoriteMeta,
        favorite.isAcceptableOrUnknown(data['favorite']!, _favoriteMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {toolId};
  @override
  ToolActivityRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ToolActivityRow(
      toolId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tool_id'],
      )!,
      successCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}success_count'],
      )!,
      lastSuccessOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_success_order'],
      )!,
      favorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}favorite'],
      )!,
    );
  }

  @override
  $ToolActivitiesTable createAlias(String alias) {
    return $ToolActivitiesTable(attachedDatabase, alias);
  }
}

class ToolActivityRow extends DataClass implements Insertable<ToolActivityRow> {
  final String toolId;
  final int successCount;
  final int lastSuccessOrder;
  final bool favorite;
  const ToolActivityRow({
    required this.toolId,
    required this.successCount,
    required this.lastSuccessOrder,
    required this.favorite,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['tool_id'] = Variable<String>(toolId);
    map['success_count'] = Variable<int>(successCount);
    map['last_success_order'] = Variable<int>(lastSuccessOrder);
    map['favorite'] = Variable<bool>(favorite);
    return map;
  }

  ToolActivitiesCompanion toCompanion(bool nullToAbsent) {
    return ToolActivitiesCompanion(
      toolId: Value(toolId),
      successCount: Value(successCount),
      lastSuccessOrder: Value(lastSuccessOrder),
      favorite: Value(favorite),
    );
  }

  factory ToolActivityRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ToolActivityRow(
      toolId: serializer.fromJson<String>(json['toolId']),
      successCount: serializer.fromJson<int>(json['successCount']),
      lastSuccessOrder: serializer.fromJson<int>(json['lastSuccessOrder']),
      favorite: serializer.fromJson<bool>(json['favorite']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'toolId': serializer.toJson<String>(toolId),
      'successCount': serializer.toJson<int>(successCount),
      'lastSuccessOrder': serializer.toJson<int>(lastSuccessOrder),
      'favorite': serializer.toJson<bool>(favorite),
    };
  }

  ToolActivityRow copyWith({
    String? toolId,
    int? successCount,
    int? lastSuccessOrder,
    bool? favorite,
  }) => ToolActivityRow(
    toolId: toolId ?? this.toolId,
    successCount: successCount ?? this.successCount,
    lastSuccessOrder: lastSuccessOrder ?? this.lastSuccessOrder,
    favorite: favorite ?? this.favorite,
  );
  ToolActivityRow copyWithCompanion(ToolActivitiesCompanion data) {
    return ToolActivityRow(
      toolId: data.toolId.present ? data.toolId.value : this.toolId,
      successCount: data.successCount.present
          ? data.successCount.value
          : this.successCount,
      lastSuccessOrder: data.lastSuccessOrder.present
          ? data.lastSuccessOrder.value
          : this.lastSuccessOrder,
      favorite: data.favorite.present ? data.favorite.value : this.favorite,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ToolActivityRow(')
          ..write('toolId: $toolId, ')
          ..write('successCount: $successCount, ')
          ..write('lastSuccessOrder: $lastSuccessOrder, ')
          ..write('favorite: $favorite')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(toolId, successCount, lastSuccessOrder, favorite);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ToolActivityRow &&
          other.toolId == this.toolId &&
          other.successCount == this.successCount &&
          other.lastSuccessOrder == this.lastSuccessOrder &&
          other.favorite == this.favorite);
}

class ToolActivitiesCompanion extends UpdateCompanion<ToolActivityRow> {
  final Value<String> toolId;
  final Value<int> successCount;
  final Value<int> lastSuccessOrder;
  final Value<bool> favorite;
  final Value<int> rowid;
  const ToolActivitiesCompanion({
    this.toolId = const Value.absent(),
    this.successCount = const Value.absent(),
    this.lastSuccessOrder = const Value.absent(),
    this.favorite = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ToolActivitiesCompanion.insert({
    required String toolId,
    this.successCount = const Value.absent(),
    this.lastSuccessOrder = const Value.absent(),
    this.favorite = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : toolId = Value(toolId);
  static Insertable<ToolActivityRow> custom({
    Expression<String>? toolId,
    Expression<int>? successCount,
    Expression<int>? lastSuccessOrder,
    Expression<bool>? favorite,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (toolId != null) 'tool_id': toolId,
      if (successCount != null) 'success_count': successCount,
      if (lastSuccessOrder != null) 'last_success_order': lastSuccessOrder,
      if (favorite != null) 'favorite': favorite,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ToolActivitiesCompanion copyWith({
    Value<String>? toolId,
    Value<int>? successCount,
    Value<int>? lastSuccessOrder,
    Value<bool>? favorite,
    Value<int>? rowid,
  }) {
    return ToolActivitiesCompanion(
      toolId: toolId ?? this.toolId,
      successCount: successCount ?? this.successCount,
      lastSuccessOrder: lastSuccessOrder ?? this.lastSuccessOrder,
      favorite: favorite ?? this.favorite,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (toolId.present) {
      map['tool_id'] = Variable<String>(toolId.value);
    }
    if (successCount.present) {
      map['success_count'] = Variable<int>(successCount.value);
    }
    if (lastSuccessOrder.present) {
      map['last_success_order'] = Variable<int>(lastSuccessOrder.value);
    }
    if (favorite.present) {
      map['favorite'] = Variable<bool>(favorite.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ToolActivitiesCompanion(')
          ..write('toolId: $toolId, ')
          ..write('successCount: $successCount, ')
          ..write('lastSuccessOrder: $lastSuccessOrder, ')
          ..write('favorite: $favorite, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppPreferencesTable extends AppPreferences
    with TableInfo<$AppPreferencesTable, AppPreference> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppPreferencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _preferenceKeyMeta = const VerificationMeta(
    'preferenceKey',
  );
  @override
  late final GeneratedColumn<String> preferenceKey = GeneratedColumn<String>(
    'preference_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _preferenceValueMeta = const VerificationMeta(
    'preferenceValue',
  );
  @override
  late final GeneratedColumn<String> preferenceValue = GeneratedColumn<String>(
    'preference_value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [preferenceKey, preferenceValue];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_preferences';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppPreference> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('preference_key')) {
      context.handle(
        _preferenceKeyMeta,
        preferenceKey.isAcceptableOrUnknown(
          data['preference_key']!,
          _preferenceKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_preferenceKeyMeta);
    }
    if (data.containsKey('preference_value')) {
      context.handle(
        _preferenceValueMeta,
        preferenceValue.isAcceptableOrUnknown(
          data['preference_value']!,
          _preferenceValueMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_preferenceValueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {preferenceKey};
  @override
  AppPreference map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppPreference(
      preferenceKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}preference_key'],
      )!,
      preferenceValue: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}preference_value'],
      )!,
    );
  }

  @override
  $AppPreferencesTable createAlias(String alias) {
    return $AppPreferencesTable(attachedDatabase, alias);
  }
}

class AppPreference extends DataClass implements Insertable<AppPreference> {
  final String preferenceKey;
  final String preferenceValue;
  const AppPreference({
    required this.preferenceKey,
    required this.preferenceValue,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['preference_key'] = Variable<String>(preferenceKey);
    map['preference_value'] = Variable<String>(preferenceValue);
    return map;
  }

  AppPreferencesCompanion toCompanion(bool nullToAbsent) {
    return AppPreferencesCompanion(
      preferenceKey: Value(preferenceKey),
      preferenceValue: Value(preferenceValue),
    );
  }

  factory AppPreference.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppPreference(
      preferenceKey: serializer.fromJson<String>(json['preferenceKey']),
      preferenceValue: serializer.fromJson<String>(json['preferenceValue']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'preferenceKey': serializer.toJson<String>(preferenceKey),
      'preferenceValue': serializer.toJson<String>(preferenceValue),
    };
  }

  AppPreference copyWith({String? preferenceKey, String? preferenceValue}) =>
      AppPreference(
        preferenceKey: preferenceKey ?? this.preferenceKey,
        preferenceValue: preferenceValue ?? this.preferenceValue,
      );
  AppPreference copyWithCompanion(AppPreferencesCompanion data) {
    return AppPreference(
      preferenceKey: data.preferenceKey.present
          ? data.preferenceKey.value
          : this.preferenceKey,
      preferenceValue: data.preferenceValue.present
          ? data.preferenceValue.value
          : this.preferenceValue,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppPreference(')
          ..write('preferenceKey: $preferenceKey, ')
          ..write('preferenceValue: $preferenceValue')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(preferenceKey, preferenceValue);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppPreference &&
          other.preferenceKey == this.preferenceKey &&
          other.preferenceValue == this.preferenceValue);
}

class AppPreferencesCompanion extends UpdateCompanion<AppPreference> {
  final Value<String> preferenceKey;
  final Value<String> preferenceValue;
  final Value<int> rowid;
  const AppPreferencesCompanion({
    this.preferenceKey = const Value.absent(),
    this.preferenceValue = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppPreferencesCompanion.insert({
    required String preferenceKey,
    required String preferenceValue,
    this.rowid = const Value.absent(),
  }) : preferenceKey = Value(preferenceKey),
       preferenceValue = Value(preferenceValue);
  static Insertable<AppPreference> custom({
    Expression<String>? preferenceKey,
    Expression<String>? preferenceValue,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (preferenceKey != null) 'preference_key': preferenceKey,
      if (preferenceValue != null) 'preference_value': preferenceValue,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppPreferencesCompanion copyWith({
    Value<String>? preferenceKey,
    Value<String>? preferenceValue,
    Value<int>? rowid,
  }) {
    return AppPreferencesCompanion(
      preferenceKey: preferenceKey ?? this.preferenceKey,
      preferenceValue: preferenceValue ?? this.preferenceValue,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (preferenceKey.present) {
      map['preference_key'] = Variable<String>(preferenceKey.value);
    }
    if (preferenceValue.present) {
      map['preference_value'] = Variable<String>(preferenceValue.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppPreferencesCompanion(')
          ..write('preferenceKey: $preferenceKey, ')
          ..write('preferenceValue: $preferenceValue, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CustomFormulasTable extends CustomFormulas
    with TableInfo<$CustomFormulasTable, CustomFormula> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CustomFormulasTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _astJsonMeta = const VerificationMeta(
    'astJson',
  );
  @override
  late final GeneratedColumn<String> astJson = GeneratedColumn<String>(
    'ast_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _variablesJsonMeta = const VerificationMeta(
    'variablesJson',
  );
  @override
  late final GeneratedColumn<String> variablesJson = GeneratedColumn<String>(
    'variables_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _resultLabelMeta = const VerificationMeta(
    'resultLabel',
  );
  @override
  late final GeneratedColumn<String> resultLabel = GeneratedColumn<String>(
    'result_label',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _resultUnitMeta = const VerificationMeta(
    'resultUnit',
  );
  @override
  late final GeneratedColumn<String> resultUnit = GeneratedColumn<String>(
    'result_unit',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _defaultDecimalPlacesMeta =
      const VerificationMeta('defaultDecimalPlaces');
  @override
  late final GeneratedColumn<int> defaultDecimalPlaces = GeneratedColumn<int>(
    'default_decimal_places',
    aliasedName,
    false,
    check: () =>
        const CustomExpression<bool>('default_decimal_places BETWEEN 0 AND 6'),
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(3),
  );
  static const VerificationMeta _createdAtMicrosMeta = const VerificationMeta(
    'createdAtMicros',
  );
  @override
  late final GeneratedColumn<int> createdAtMicros = GeneratedColumn<int>(
    'created_at_micros',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMicrosMeta = const VerificationMeta(
    'updatedAtMicros',
  );
  @override
  late final GeneratedColumn<int> updatedAtMicros = GeneratedColumn<int>(
    'updated_at_micros',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    description,
    astJson,
    variablesJson,
    resultLabel,
    resultUnit,
    defaultDecimalPlaces,
    createdAtMicros,
    updatedAtMicros,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'custom_formulas';
  @override
  VerificationContext validateIntegrity(
    Insertable<CustomFormula> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('ast_json')) {
      context.handle(
        _astJsonMeta,
        astJson.isAcceptableOrUnknown(data['ast_json']!, _astJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_astJsonMeta);
    }
    if (data.containsKey('variables_json')) {
      context.handle(
        _variablesJsonMeta,
        variablesJson.isAcceptableOrUnknown(
          data['variables_json']!,
          _variablesJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_variablesJsonMeta);
    }
    if (data.containsKey('result_label')) {
      context.handle(
        _resultLabelMeta,
        resultLabel.isAcceptableOrUnknown(
          data['result_label']!,
          _resultLabelMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_resultLabelMeta);
    }
    if (data.containsKey('result_unit')) {
      context.handle(
        _resultUnitMeta,
        resultUnit.isAcceptableOrUnknown(data['result_unit']!, _resultUnitMeta),
      );
    }
    if (data.containsKey('default_decimal_places')) {
      context.handle(
        _defaultDecimalPlacesMeta,
        defaultDecimalPlaces.isAcceptableOrUnknown(
          data['default_decimal_places']!,
          _defaultDecimalPlacesMeta,
        ),
      );
    }
    if (data.containsKey('created_at_micros')) {
      context.handle(
        _createdAtMicrosMeta,
        createdAtMicros.isAcceptableOrUnknown(
          data['created_at_micros']!,
          _createdAtMicrosMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMicrosMeta);
    }
    if (data.containsKey('updated_at_micros')) {
      context.handle(
        _updatedAtMicrosMeta,
        updatedAtMicros.isAcceptableOrUnknown(
          data['updated_at_micros']!,
          _updatedAtMicrosMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMicrosMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CustomFormula map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CustomFormula(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
      astJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ast_json'],
      )!,
      variablesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}variables_json'],
      )!,
      resultLabel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}result_label'],
      )!,
      resultUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}result_unit'],
      )!,
      defaultDecimalPlaces: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}default_decimal_places'],
      )!,
      createdAtMicros: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_micros'],
      )!,
      updatedAtMicros: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_micros'],
      )!,
    );
  }

  @override
  $CustomFormulasTable createAlias(String alias) {
    return $CustomFormulasTable(attachedDatabase, alias);
  }
}

class CustomFormula extends DataClass implements Insertable<CustomFormula> {
  final String id;
  final String name;
  final String description;
  final String astJson;
  final String variablesJson;
  final String resultLabel;
  final String resultUnit;
  final int defaultDecimalPlaces;
  final int createdAtMicros;
  final int updatedAtMicros;
  const CustomFormula({
    required this.id,
    required this.name,
    required this.description,
    required this.astJson,
    required this.variablesJson,
    required this.resultLabel,
    required this.resultUnit,
    required this.defaultDecimalPlaces,
    required this.createdAtMicros,
    required this.updatedAtMicros,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['description'] = Variable<String>(description);
    map['ast_json'] = Variable<String>(astJson);
    map['variables_json'] = Variable<String>(variablesJson);
    map['result_label'] = Variable<String>(resultLabel);
    map['result_unit'] = Variable<String>(resultUnit);
    map['default_decimal_places'] = Variable<int>(defaultDecimalPlaces);
    map['created_at_micros'] = Variable<int>(createdAtMicros);
    map['updated_at_micros'] = Variable<int>(updatedAtMicros);
    return map;
  }

  CustomFormulasCompanion toCompanion(bool nullToAbsent) {
    return CustomFormulasCompanion(
      id: Value(id),
      name: Value(name),
      description: Value(description),
      astJson: Value(astJson),
      variablesJson: Value(variablesJson),
      resultLabel: Value(resultLabel),
      resultUnit: Value(resultUnit),
      defaultDecimalPlaces: Value(defaultDecimalPlaces),
      createdAtMicros: Value(createdAtMicros),
      updatedAtMicros: Value(updatedAtMicros),
    );
  }

  factory CustomFormula.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CustomFormula(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      description: serializer.fromJson<String>(json['description']),
      astJson: serializer.fromJson<String>(json['astJson']),
      variablesJson: serializer.fromJson<String>(json['variablesJson']),
      resultLabel: serializer.fromJson<String>(json['resultLabel']),
      resultUnit: serializer.fromJson<String>(json['resultUnit']),
      defaultDecimalPlaces: serializer.fromJson<int>(
        json['defaultDecimalPlaces'],
      ),
      createdAtMicros: serializer.fromJson<int>(json['createdAtMicros']),
      updatedAtMicros: serializer.fromJson<int>(json['updatedAtMicros']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'description': serializer.toJson<String>(description),
      'astJson': serializer.toJson<String>(astJson),
      'variablesJson': serializer.toJson<String>(variablesJson),
      'resultLabel': serializer.toJson<String>(resultLabel),
      'resultUnit': serializer.toJson<String>(resultUnit),
      'defaultDecimalPlaces': serializer.toJson<int>(defaultDecimalPlaces),
      'createdAtMicros': serializer.toJson<int>(createdAtMicros),
      'updatedAtMicros': serializer.toJson<int>(updatedAtMicros),
    };
  }

  CustomFormula copyWith({
    String? id,
    String? name,
    String? description,
    String? astJson,
    String? variablesJson,
    String? resultLabel,
    String? resultUnit,
    int? defaultDecimalPlaces,
    int? createdAtMicros,
    int? updatedAtMicros,
  }) => CustomFormula(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    astJson: astJson ?? this.astJson,
    variablesJson: variablesJson ?? this.variablesJson,
    resultLabel: resultLabel ?? this.resultLabel,
    resultUnit: resultUnit ?? this.resultUnit,
    defaultDecimalPlaces: defaultDecimalPlaces ?? this.defaultDecimalPlaces,
    createdAtMicros: createdAtMicros ?? this.createdAtMicros,
    updatedAtMicros: updatedAtMicros ?? this.updatedAtMicros,
  );
  CustomFormula copyWithCompanion(CustomFormulasCompanion data) {
    return CustomFormula(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      description: data.description.present
          ? data.description.value
          : this.description,
      astJson: data.astJson.present ? data.astJson.value : this.astJson,
      variablesJson: data.variablesJson.present
          ? data.variablesJson.value
          : this.variablesJson,
      resultLabel: data.resultLabel.present
          ? data.resultLabel.value
          : this.resultLabel,
      resultUnit: data.resultUnit.present
          ? data.resultUnit.value
          : this.resultUnit,
      defaultDecimalPlaces: data.defaultDecimalPlaces.present
          ? data.defaultDecimalPlaces.value
          : this.defaultDecimalPlaces,
      createdAtMicros: data.createdAtMicros.present
          ? data.createdAtMicros.value
          : this.createdAtMicros,
      updatedAtMicros: data.updatedAtMicros.present
          ? data.updatedAtMicros.value
          : this.updatedAtMicros,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CustomFormula(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('astJson: $astJson, ')
          ..write('variablesJson: $variablesJson, ')
          ..write('resultLabel: $resultLabel, ')
          ..write('resultUnit: $resultUnit, ')
          ..write('defaultDecimalPlaces: $defaultDecimalPlaces, ')
          ..write('createdAtMicros: $createdAtMicros, ')
          ..write('updatedAtMicros: $updatedAtMicros')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    astJson,
    variablesJson,
    resultLabel,
    resultUnit,
    defaultDecimalPlaces,
    createdAtMicros,
    updatedAtMicros,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CustomFormula &&
          other.id == this.id &&
          other.name == this.name &&
          other.description == this.description &&
          other.astJson == this.astJson &&
          other.variablesJson == this.variablesJson &&
          other.resultLabel == this.resultLabel &&
          other.resultUnit == this.resultUnit &&
          other.defaultDecimalPlaces == this.defaultDecimalPlaces &&
          other.createdAtMicros == this.createdAtMicros &&
          other.updatedAtMicros == this.updatedAtMicros);
}

class CustomFormulasCompanion extends UpdateCompanion<CustomFormula> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> description;
  final Value<String> astJson;
  final Value<String> variablesJson;
  final Value<String> resultLabel;
  final Value<String> resultUnit;
  final Value<int> defaultDecimalPlaces;
  final Value<int> createdAtMicros;
  final Value<int> updatedAtMicros;
  final Value<int> rowid;
  const CustomFormulasCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.description = const Value.absent(),
    this.astJson = const Value.absent(),
    this.variablesJson = const Value.absent(),
    this.resultLabel = const Value.absent(),
    this.resultUnit = const Value.absent(),
    this.defaultDecimalPlaces = const Value.absent(),
    this.createdAtMicros = const Value.absent(),
    this.updatedAtMicros = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CustomFormulasCompanion.insert({
    required String id,
    required String name,
    this.description = const Value.absent(),
    required String astJson,
    required String variablesJson,
    required String resultLabel,
    this.resultUnit = const Value.absent(),
    this.defaultDecimalPlaces = const Value.absent(),
    required int createdAtMicros,
    required int updatedAtMicros,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       astJson = Value(astJson),
       variablesJson = Value(variablesJson),
       resultLabel = Value(resultLabel),
       createdAtMicros = Value(createdAtMicros),
       updatedAtMicros = Value(updatedAtMicros);
  static Insertable<CustomFormula> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? description,
    Expression<String>? astJson,
    Expression<String>? variablesJson,
    Expression<String>? resultLabel,
    Expression<String>? resultUnit,
    Expression<int>? defaultDecimalPlaces,
    Expression<int>? createdAtMicros,
    Expression<int>? updatedAtMicros,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (description != null) 'description': description,
      if (astJson != null) 'ast_json': astJson,
      if (variablesJson != null) 'variables_json': variablesJson,
      if (resultLabel != null) 'result_label': resultLabel,
      if (resultUnit != null) 'result_unit': resultUnit,
      if (defaultDecimalPlaces != null)
        'default_decimal_places': defaultDecimalPlaces,
      if (createdAtMicros != null) 'created_at_micros': createdAtMicros,
      if (updatedAtMicros != null) 'updated_at_micros': updatedAtMicros,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CustomFormulasCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? description,
    Value<String>? astJson,
    Value<String>? variablesJson,
    Value<String>? resultLabel,
    Value<String>? resultUnit,
    Value<int>? defaultDecimalPlaces,
    Value<int>? createdAtMicros,
    Value<int>? updatedAtMicros,
    Value<int>? rowid,
  }) {
    return CustomFormulasCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      astJson: astJson ?? this.astJson,
      variablesJson: variablesJson ?? this.variablesJson,
      resultLabel: resultLabel ?? this.resultLabel,
      resultUnit: resultUnit ?? this.resultUnit,
      defaultDecimalPlaces: defaultDecimalPlaces ?? this.defaultDecimalPlaces,
      createdAtMicros: createdAtMicros ?? this.createdAtMicros,
      updatedAtMicros: updatedAtMicros ?? this.updatedAtMicros,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (astJson.present) {
      map['ast_json'] = Variable<String>(astJson.value);
    }
    if (variablesJson.present) {
      map['variables_json'] = Variable<String>(variablesJson.value);
    }
    if (resultLabel.present) {
      map['result_label'] = Variable<String>(resultLabel.value);
    }
    if (resultUnit.present) {
      map['result_unit'] = Variable<String>(resultUnit.value);
    }
    if (defaultDecimalPlaces.present) {
      map['default_decimal_places'] = Variable<int>(defaultDecimalPlaces.value);
    }
    if (createdAtMicros.present) {
      map['created_at_micros'] = Variable<int>(createdAtMicros.value);
    }
    if (updatedAtMicros.present) {
      map['updated_at_micros'] = Variable<int>(updatedAtMicros.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CustomFormulasCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('astJson: $astJson, ')
          ..write('variablesJson: $variablesJson, ')
          ..write('resultLabel: $resultLabel, ')
          ..write('resultUnit: $resultUnit, ')
          ..write('defaultDecimalPlaces: $defaultDecimalPlaces, ')
          ..write('createdAtMicros: $createdAtMicros, ')
          ..write('updatedAtMicros: $updatedAtMicros, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $CalculationRecordsTable calculationRecords =
      $CalculationRecordsTable(this);
  late final $CalculatorPrecisionsTable calculatorPrecisions =
      $CalculatorPrecisionsTable(this);
  late final $ToolActivitiesTable toolActivities = $ToolActivitiesTable(this);
  late final $AppPreferencesTable appPreferences = $AppPreferencesTable(this);
  late final $CustomFormulasTable customFormulas = $CustomFormulasTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    calculationRecords,
    calculatorPrecisions,
    toolActivities,
    appPreferences,
    customFormulas,
  ];
}

typedef $$CalculationRecordsTableCreateCompanionBuilder =
    CalculationRecordsCompanion Function({
      Value<int> id,
      required String formulaId,
      required String formulaVersion,
      required int calculatedAtMicros,
      required String inputsJson,
      required String resultsJson,
      Value<String?> notesJson,
      Value<String?> memo,
      Value<String?> metadataJson,
    });
typedef $$CalculationRecordsTableUpdateCompanionBuilder =
    CalculationRecordsCompanion Function({
      Value<int> id,
      Value<String> formulaId,
      Value<String> formulaVersion,
      Value<int> calculatedAtMicros,
      Value<String> inputsJson,
      Value<String> resultsJson,
      Value<String?> notesJson,
      Value<String?> memo,
      Value<String?> metadataJson,
    });

class $$CalculationRecordsTableFilterComposer
    extends Composer<_$AppDatabase, $CalculationRecordsTable> {
  $$CalculationRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get formulaId => $composableBuilder(
    column: $table.formulaId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get formulaVersion => $composableBuilder(
    column: $table.formulaVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get calculatedAtMicros => $composableBuilder(
    column: $table.calculatedAtMicros,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get inputsJson => $composableBuilder(
    column: $table.inputsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get resultsJson => $composableBuilder(
    column: $table.resultsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notesJson => $composableBuilder(
    column: $table.notesJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get metadataJson => $composableBuilder(
    column: $table.metadataJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CalculationRecordsTableOrderingComposer
    extends Composer<_$AppDatabase, $CalculationRecordsTable> {
  $$CalculationRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get formulaId => $composableBuilder(
    column: $table.formulaId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get formulaVersion => $composableBuilder(
    column: $table.formulaVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get calculatedAtMicros => $composableBuilder(
    column: $table.calculatedAtMicros,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get inputsJson => $composableBuilder(
    column: $table.inputsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get resultsJson => $composableBuilder(
    column: $table.resultsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notesJson => $composableBuilder(
    column: $table.notesJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get metadataJson => $composableBuilder(
    column: $table.metadataJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CalculationRecordsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CalculationRecordsTable> {
  $$CalculationRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get formulaId =>
      $composableBuilder(column: $table.formulaId, builder: (column) => column);

  GeneratedColumn<String> get formulaVersion => $composableBuilder(
    column: $table.formulaVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get calculatedAtMicros => $composableBuilder(
    column: $table.calculatedAtMicros,
    builder: (column) => column,
  );

  GeneratedColumn<String> get inputsJson => $composableBuilder(
    column: $table.inputsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get resultsJson => $composableBuilder(
    column: $table.resultsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get notesJson =>
      $composableBuilder(column: $table.notesJson, builder: (column) => column);

  GeneratedColumn<String> get memo =>
      $composableBuilder(column: $table.memo, builder: (column) => column);

  GeneratedColumn<String> get metadataJson => $composableBuilder(
    column: $table.metadataJson,
    builder: (column) => column,
  );
}

class $$CalculationRecordsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CalculationRecordsTable,
          CalculationRecord,
          $$CalculationRecordsTableFilterComposer,
          $$CalculationRecordsTableOrderingComposer,
          $$CalculationRecordsTableAnnotationComposer,
          $$CalculationRecordsTableCreateCompanionBuilder,
          $$CalculationRecordsTableUpdateCompanionBuilder,
          (
            CalculationRecord,
            BaseReferences<
              _$AppDatabase,
              $CalculationRecordsTable,
              CalculationRecord
            >,
          ),
          CalculationRecord,
          PrefetchHooks Function()
        > {
  $$CalculationRecordsTableTableManager(
    _$AppDatabase db,
    $CalculationRecordsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CalculationRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CalculationRecordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CalculationRecordsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> formulaId = const Value.absent(),
                Value<String> formulaVersion = const Value.absent(),
                Value<int> calculatedAtMicros = const Value.absent(),
                Value<String> inputsJson = const Value.absent(),
                Value<String> resultsJson = const Value.absent(),
                Value<String?> notesJson = const Value.absent(),
                Value<String?> memo = const Value.absent(),
                Value<String?> metadataJson = const Value.absent(),
              }) => CalculationRecordsCompanion(
                id: id,
                formulaId: formulaId,
                formulaVersion: formulaVersion,
                calculatedAtMicros: calculatedAtMicros,
                inputsJson: inputsJson,
                resultsJson: resultsJson,
                notesJson: notesJson,
                memo: memo,
                metadataJson: metadataJson,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String formulaId,
                required String formulaVersion,
                required int calculatedAtMicros,
                required String inputsJson,
                required String resultsJson,
                Value<String?> notesJson = const Value.absent(),
                Value<String?> memo = const Value.absent(),
                Value<String?> metadataJson = const Value.absent(),
              }) => CalculationRecordsCompanion.insert(
                id: id,
                formulaId: formulaId,
                formulaVersion: formulaVersion,
                calculatedAtMicros: calculatedAtMicros,
                inputsJson: inputsJson,
                resultsJson: resultsJson,
                notesJson: notesJson,
                memo: memo,
                metadataJson: metadataJson,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CalculationRecordsTable, CalculationRecord>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $CalculationRecordsTable,
                    CalculationRecord
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CalculationRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CalculationRecordsTable,
      CalculationRecord,
      $$CalculationRecordsTableFilterComposer,
      $$CalculationRecordsTableOrderingComposer,
      $$CalculationRecordsTableAnnotationComposer,
      $$CalculationRecordsTableCreateCompanionBuilder,
      $$CalculationRecordsTableUpdateCompanionBuilder,
      (
        CalculationRecord,
        BaseReferences<
          _$AppDatabase,
          $CalculationRecordsTable,
          CalculationRecord
        >,
      ),
      CalculationRecord,
      PrefetchHooks Function()
    >;
typedef $$CalculatorPrecisionsTableCreateCompanionBuilder =
    CalculatorPrecisionsCompanion Function({
      required String calculatorId,
      required int decimalPlaces,
      Value<int> rowid,
    });
typedef $$CalculatorPrecisionsTableUpdateCompanionBuilder =
    CalculatorPrecisionsCompanion Function({
      Value<String> calculatorId,
      Value<int> decimalPlaces,
      Value<int> rowid,
    });

class $$CalculatorPrecisionsTableFilterComposer
    extends Composer<_$AppDatabase, $CalculatorPrecisionsTable> {
  $$CalculatorPrecisionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get calculatorId => $composableBuilder(
    column: $table.calculatorId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get decimalPlaces => $composableBuilder(
    column: $table.decimalPlaces,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CalculatorPrecisionsTableOrderingComposer
    extends Composer<_$AppDatabase, $CalculatorPrecisionsTable> {
  $$CalculatorPrecisionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get calculatorId => $composableBuilder(
    column: $table.calculatorId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get decimalPlaces => $composableBuilder(
    column: $table.decimalPlaces,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CalculatorPrecisionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CalculatorPrecisionsTable> {
  $$CalculatorPrecisionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get calculatorId => $composableBuilder(
    column: $table.calculatorId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get decimalPlaces => $composableBuilder(
    column: $table.decimalPlaces,
    builder: (column) => column,
  );
}

class $$CalculatorPrecisionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CalculatorPrecisionsTable,
          CalculatorPrecision,
          $$CalculatorPrecisionsTableFilterComposer,
          $$CalculatorPrecisionsTableOrderingComposer,
          $$CalculatorPrecisionsTableAnnotationComposer,
          $$CalculatorPrecisionsTableCreateCompanionBuilder,
          $$CalculatorPrecisionsTableUpdateCompanionBuilder,
          (
            CalculatorPrecision,
            BaseReferences<
              _$AppDatabase,
              $CalculatorPrecisionsTable,
              CalculatorPrecision
            >,
          ),
          CalculatorPrecision,
          PrefetchHooks Function()
        > {
  $$CalculatorPrecisionsTableTableManager(
    _$AppDatabase db,
    $CalculatorPrecisionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CalculatorPrecisionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CalculatorPrecisionsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$CalculatorPrecisionsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> calculatorId = const Value.absent(),
                Value<int> decimalPlaces = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CalculatorPrecisionsCompanion(
                calculatorId: calculatorId,
                decimalPlaces: decimalPlaces,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String calculatorId,
                required int decimalPlaces,
                Value<int> rowid = const Value.absent(),
              }) => CalculatorPrecisionsCompanion.insert(
                calculatorId: calculatorId,
                decimalPlaces: decimalPlaces,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CalculatorPrecisionsTable, CalculatorPrecision>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $CalculatorPrecisionsTable,
                    CalculatorPrecision
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CalculatorPrecisionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CalculatorPrecisionsTable,
      CalculatorPrecision,
      $$CalculatorPrecisionsTableFilterComposer,
      $$CalculatorPrecisionsTableOrderingComposer,
      $$CalculatorPrecisionsTableAnnotationComposer,
      $$CalculatorPrecisionsTableCreateCompanionBuilder,
      $$CalculatorPrecisionsTableUpdateCompanionBuilder,
      (
        CalculatorPrecision,
        BaseReferences<
          _$AppDatabase,
          $CalculatorPrecisionsTable,
          CalculatorPrecision
        >,
      ),
      CalculatorPrecision,
      PrefetchHooks Function()
    >;
typedef $$ToolActivitiesTableCreateCompanionBuilder =
    ToolActivitiesCompanion Function({
      required String toolId,
      Value<int> successCount,
      Value<int> lastSuccessOrder,
      Value<bool> favorite,
      Value<int> rowid,
    });
typedef $$ToolActivitiesTableUpdateCompanionBuilder =
    ToolActivitiesCompanion Function({
      Value<String> toolId,
      Value<int> successCount,
      Value<int> lastSuccessOrder,
      Value<bool> favorite,
      Value<int> rowid,
    });

class $$ToolActivitiesTableFilterComposer
    extends Composer<_$AppDatabase, $ToolActivitiesTable> {
  $$ToolActivitiesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get toolId => $composableBuilder(
    column: $table.toolId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get successCount => $composableBuilder(
    column: $table.successCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastSuccessOrder => $composableBuilder(
    column: $table.lastSuccessOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get favorite => $composableBuilder(
    column: $table.favorite,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ToolActivitiesTableOrderingComposer
    extends Composer<_$AppDatabase, $ToolActivitiesTable> {
  $$ToolActivitiesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get toolId => $composableBuilder(
    column: $table.toolId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get successCount => $composableBuilder(
    column: $table.successCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastSuccessOrder => $composableBuilder(
    column: $table.lastSuccessOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get favorite => $composableBuilder(
    column: $table.favorite,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ToolActivitiesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ToolActivitiesTable> {
  $$ToolActivitiesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get toolId =>
      $composableBuilder(column: $table.toolId, builder: (column) => column);

  GeneratedColumn<int> get successCount => $composableBuilder(
    column: $table.successCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastSuccessOrder => $composableBuilder(
    column: $table.lastSuccessOrder,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => column);
}

class $$ToolActivitiesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ToolActivitiesTable,
          ToolActivityRow,
          $$ToolActivitiesTableFilterComposer,
          $$ToolActivitiesTableOrderingComposer,
          $$ToolActivitiesTableAnnotationComposer,
          $$ToolActivitiesTableCreateCompanionBuilder,
          $$ToolActivitiesTableUpdateCompanionBuilder,
          (
            ToolActivityRow,
            BaseReferences<
              _$AppDatabase,
              $ToolActivitiesTable,
              ToolActivityRow
            >,
          ),
          ToolActivityRow,
          PrefetchHooks Function()
        > {
  $$ToolActivitiesTableTableManager(
    _$AppDatabase db,
    $ToolActivitiesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ToolActivitiesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ToolActivitiesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ToolActivitiesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> toolId = const Value.absent(),
                Value<int> successCount = const Value.absent(),
                Value<int> lastSuccessOrder = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ToolActivitiesCompanion(
                toolId: toolId,
                successCount: successCount,
                lastSuccessOrder: lastSuccessOrder,
                favorite: favorite,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String toolId,
                Value<int> successCount = const Value.absent(),
                Value<int> lastSuccessOrder = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ToolActivitiesCompanion.insert(
                toolId: toolId,
                successCount: successCount,
                lastSuccessOrder: lastSuccessOrder,
                favorite: favorite,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ToolActivitiesTable, ToolActivityRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ToolActivitiesTable,
                    ToolActivityRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ToolActivitiesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ToolActivitiesTable,
      ToolActivityRow,
      $$ToolActivitiesTableFilterComposer,
      $$ToolActivitiesTableOrderingComposer,
      $$ToolActivitiesTableAnnotationComposer,
      $$ToolActivitiesTableCreateCompanionBuilder,
      $$ToolActivitiesTableUpdateCompanionBuilder,
      (
        ToolActivityRow,
        BaseReferences<_$AppDatabase, $ToolActivitiesTable, ToolActivityRow>,
      ),
      ToolActivityRow,
      PrefetchHooks Function()
    >;
typedef $$AppPreferencesTableCreateCompanionBuilder =
    AppPreferencesCompanion Function({
      required String preferenceKey,
      required String preferenceValue,
      Value<int> rowid,
    });
typedef $$AppPreferencesTableUpdateCompanionBuilder =
    AppPreferencesCompanion Function({
      Value<String> preferenceKey,
      Value<String> preferenceValue,
      Value<int> rowid,
    });

class $$AppPreferencesTableFilterComposer
    extends Composer<_$AppDatabase, $AppPreferencesTable> {
  $$AppPreferencesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get preferenceKey => $composableBuilder(
    column: $table.preferenceKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get preferenceValue => $composableBuilder(
    column: $table.preferenceValue,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppPreferencesTableOrderingComposer
    extends Composer<_$AppDatabase, $AppPreferencesTable> {
  $$AppPreferencesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get preferenceKey => $composableBuilder(
    column: $table.preferenceKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get preferenceValue => $composableBuilder(
    column: $table.preferenceValue,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppPreferencesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppPreferencesTable> {
  $$AppPreferencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get preferenceKey => $composableBuilder(
    column: $table.preferenceKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get preferenceValue => $composableBuilder(
    column: $table.preferenceValue,
    builder: (column) => column,
  );
}

class $$AppPreferencesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppPreferencesTable,
          AppPreference,
          $$AppPreferencesTableFilterComposer,
          $$AppPreferencesTableOrderingComposer,
          $$AppPreferencesTableAnnotationComposer,
          $$AppPreferencesTableCreateCompanionBuilder,
          $$AppPreferencesTableUpdateCompanionBuilder,
          (
            AppPreference,
            BaseReferences<_$AppDatabase, $AppPreferencesTable, AppPreference>,
          ),
          AppPreference,
          PrefetchHooks Function()
        > {
  $$AppPreferencesTableTableManager(
    _$AppDatabase db,
    $AppPreferencesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppPreferencesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppPreferencesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppPreferencesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> preferenceKey = const Value.absent(),
                Value<String> preferenceValue = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AppPreferencesCompanion(
                preferenceKey: preferenceKey,
                preferenceValue: preferenceValue,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String preferenceKey,
                required String preferenceValue,
                Value<int> rowid = const Value.absent(),
              }) => AppPreferencesCompanion.insert(
                preferenceKey: preferenceKey,
                preferenceValue: preferenceValue,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppPreferencesTable, AppPreference>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AppPreferencesTable,
                    AppPreference
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppPreferencesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppPreferencesTable,
      AppPreference,
      $$AppPreferencesTableFilterComposer,
      $$AppPreferencesTableOrderingComposer,
      $$AppPreferencesTableAnnotationComposer,
      $$AppPreferencesTableCreateCompanionBuilder,
      $$AppPreferencesTableUpdateCompanionBuilder,
      (
        AppPreference,
        BaseReferences<_$AppDatabase, $AppPreferencesTable, AppPreference>,
      ),
      AppPreference,
      PrefetchHooks Function()
    >;
typedef $$CustomFormulasTableCreateCompanionBuilder =
    CustomFormulasCompanion Function({
      required String id,
      required String name,
      Value<String> description,
      required String astJson,
      required String variablesJson,
      required String resultLabel,
      Value<String> resultUnit,
      Value<int> defaultDecimalPlaces,
      required int createdAtMicros,
      required int updatedAtMicros,
      Value<int> rowid,
    });
typedef $$CustomFormulasTableUpdateCompanionBuilder =
    CustomFormulasCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String> description,
      Value<String> astJson,
      Value<String> variablesJson,
      Value<String> resultLabel,
      Value<String> resultUnit,
      Value<int> defaultDecimalPlaces,
      Value<int> createdAtMicros,
      Value<int> updatedAtMicros,
      Value<int> rowid,
    });

class $$CustomFormulasTableFilterComposer
    extends Composer<_$AppDatabase, $CustomFormulasTable> {
  $$CustomFormulasTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get astJson => $composableBuilder(
    column: $table.astJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get variablesJson => $composableBuilder(
    column: $table.variablesJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get resultLabel => $composableBuilder(
    column: $table.resultLabel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get resultUnit => $composableBuilder(
    column: $table.resultUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get defaultDecimalPlaces => $composableBuilder(
    column: $table.defaultDecimalPlaces,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMicros => $composableBuilder(
    column: $table.createdAtMicros,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMicros => $composableBuilder(
    column: $table.updatedAtMicros,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CustomFormulasTableOrderingComposer
    extends Composer<_$AppDatabase, $CustomFormulasTable> {
  $$CustomFormulasTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get astJson => $composableBuilder(
    column: $table.astJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get variablesJson => $composableBuilder(
    column: $table.variablesJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get resultLabel => $composableBuilder(
    column: $table.resultLabel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get resultUnit => $composableBuilder(
    column: $table.resultUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get defaultDecimalPlaces => $composableBuilder(
    column: $table.defaultDecimalPlaces,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMicros => $composableBuilder(
    column: $table.createdAtMicros,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMicros => $composableBuilder(
    column: $table.updatedAtMicros,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CustomFormulasTableAnnotationComposer
    extends Composer<_$AppDatabase, $CustomFormulasTable> {
  $$CustomFormulasTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get astJson =>
      $composableBuilder(column: $table.astJson, builder: (column) => column);

  GeneratedColumn<String> get variablesJson => $composableBuilder(
    column: $table.variablesJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get resultLabel => $composableBuilder(
    column: $table.resultLabel,
    builder: (column) => column,
  );

  GeneratedColumn<String> get resultUnit => $composableBuilder(
    column: $table.resultUnit,
    builder: (column) => column,
  );

  GeneratedColumn<int> get defaultDecimalPlaces => $composableBuilder(
    column: $table.defaultDecimalPlaces,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAtMicros => $composableBuilder(
    column: $table.createdAtMicros,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMicros => $composableBuilder(
    column: $table.updatedAtMicros,
    builder: (column) => column,
  );
}

class $$CustomFormulasTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CustomFormulasTable,
          CustomFormula,
          $$CustomFormulasTableFilterComposer,
          $$CustomFormulasTableOrderingComposer,
          $$CustomFormulasTableAnnotationComposer,
          $$CustomFormulasTableCreateCompanionBuilder,
          $$CustomFormulasTableUpdateCompanionBuilder,
          (
            CustomFormula,
            BaseReferences<_$AppDatabase, $CustomFormulasTable, CustomFormula>,
          ),
          CustomFormula,
          PrefetchHooks Function()
        > {
  $$CustomFormulasTableTableManager(
    _$AppDatabase db,
    $CustomFormulasTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CustomFormulasTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CustomFormulasTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CustomFormulasTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<String> astJson = const Value.absent(),
                Value<String> variablesJson = const Value.absent(),
                Value<String> resultLabel = const Value.absent(),
                Value<String> resultUnit = const Value.absent(),
                Value<int> defaultDecimalPlaces = const Value.absent(),
                Value<int> createdAtMicros = const Value.absent(),
                Value<int> updatedAtMicros = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CustomFormulasCompanion(
                id: id,
                name: name,
                description: description,
                astJson: astJson,
                variablesJson: variablesJson,
                resultLabel: resultLabel,
                resultUnit: resultUnit,
                defaultDecimalPlaces: defaultDecimalPlaces,
                createdAtMicros: createdAtMicros,
                updatedAtMicros: updatedAtMicros,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String> description = const Value.absent(),
                required String astJson,
                required String variablesJson,
                required String resultLabel,
                Value<String> resultUnit = const Value.absent(),
                Value<int> defaultDecimalPlaces = const Value.absent(),
                required int createdAtMicros,
                required int updatedAtMicros,
                Value<int> rowid = const Value.absent(),
              }) => CustomFormulasCompanion.insert(
                id: id,
                name: name,
                description: description,
                astJson: astJson,
                variablesJson: variablesJson,
                resultLabel: resultLabel,
                resultUnit: resultUnit,
                defaultDecimalPlaces: defaultDecimalPlaces,
                createdAtMicros: createdAtMicros,
                updatedAtMicros: updatedAtMicros,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CustomFormulasTable, CustomFormula>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $CustomFormulasTable,
                    CustomFormula
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CustomFormulasTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CustomFormulasTable,
      CustomFormula,
      $$CustomFormulasTableFilterComposer,
      $$CustomFormulasTableOrderingComposer,
      $$CustomFormulasTableAnnotationComposer,
      $$CustomFormulasTableCreateCompanionBuilder,
      $$CustomFormulasTableUpdateCompanionBuilder,
      (
        CustomFormula,
        BaseReferences<_$AppDatabase, $CustomFormulasTable, CustomFormula>,
      ),
      CustomFormula,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$CalculationRecordsTableTableManager get calculationRecords =>
      $$CalculationRecordsTableTableManager(_db, _db.calculationRecords);
  $$CalculatorPrecisionsTableTableManager get calculatorPrecisions =>
      $$CalculatorPrecisionsTableTableManager(_db, _db.calculatorPrecisions);
  $$ToolActivitiesTableTableManager get toolActivities =>
      $$ToolActivitiesTableTableManager(_db, _db.toolActivities);
  $$AppPreferencesTableTableManager get appPreferences =>
      $$AppPreferencesTableTableManager(_db, _db.appPreferences);
  $$CustomFormulasTableTableManager get customFormulas =>
      $$CustomFormulasTableTableManager(_db, _db.customFormulas);
}
