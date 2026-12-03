import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mining_assistant/application/app_preferences.dart';
import 'package:mining_assistant/application/record_repository.dart';
import 'package:mining_assistant/data/local/app_database.dart';
import 'package:mining_core/mining_core.dart';

void main() {
  test(
    'deleting one SQLite record updates the live count and survives reopening',
    () async {
      final dir = await Directory.systemTemp.createTemp('mining_delete_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/history.sqlite');
      final writer = AppDatabase(NativeDatabase(file));
      final snapshot = CalculationSnapshot(
        formulaId: 'unit_conversion',
        formulaVersion: '1',
        calculatedAt: DateTime.utc(2026, 11, 25),
        inputs: {'source': (raw: '1', unit: 'kg', basis: '')},
        results: {'value': (value: 1000, unit: 'g', basis: '')},
      );
      late final int retainedId;
      final counts = StreamIterator(writer.watchCount());
      try {
        final removedId = await writer.append(snapshot);
        retainedId = await writer.append(snapshot);
        expect(await counts.moveNext(), isTrue);
        expect(counts.current, 2);
        await writer.deleteById(removedId);
        expect(await counts.moveNext(), isTrue);
        expect(counts.current, 1);
        await writer.deleteById(removedId);
        expect((await writer.readAll()).single.id, retainedId);
      } finally {
        await counts.cancel();
        await writer.close();
      }

      final reopened = AppDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      final remaining = (await reopened.readAll()).single;
      expect(remaining.id, retainedId);
      expect(remaining.snapshot.inputs, snapshot.inputs);
      expect(remaining.snapshot.results, snapshot.results);
      expect(await reopened.watchCount().first, 1);
      expect(
        (await reopened.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version'),
        6,
      );
    },
  );

  test('two saves retain independent input and result snapshots after reopening SQLite', () async {
    final dir = await Directory.systemTemp.createTemp('mining_records_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/history.sqlite');
    final writer = AppDatabase(NativeDatabase(file));
    final time = DateTime.utc(2026, 11, 25, 9, 12, 3, 4, 5);
    CalculationSnapshot sample(
      String raw,
      double result, {
      List<String> notes = const [],
    }) => CalculationSnapshot(
      formulaId: 'unit.mass',
      formulaVersion: '1',
      calculatedAt: time,
      inputs: {'mass': (raw: raw, unit: 'kg', basis: '干矿')},
      results: {'mass': (value: result, unit: 'g', basis: '干矿')},
      notes: notes,
    );
    final first = sample(' 1.00000 ', 1000.0);
    final second = sample('0.123456789', 123.456789, notes: ['记录说明']);
    final ids = <int>[];
    try {
      ids.addAll(
        await Future.wait([writer.append(first), writer.append(second)]),
      );
      expect(ids.toSet(), hasLength(2));
      await writer.writeDecimalPlaces('unit_conversion', 3);
      await writer.writeDecimalPlaces('unit_conversion', 6);
      await writer.writeDecimalPlaces('dry_mass_yield', 0);
    } finally {
      await writer.close();
    }

    final reader = AppDatabase(NativeDatabase(file));
    addTearDown(reader.close);
    expect(await reader.watchCount().first, 2);
    expect(await reader.readDecimalPlaces(), {
      'unit_conversion': 6,
      'dry_mass_yield': 0,
    });
    final saved = await reader.readAll();
    expect(saved, hasLength(2));
    for (final (index, expected) in [first, second].indexed) {
      final record = saved.singleWhere((r) => r.id == ids[index]).snapshot;
      expect(record.calculatedAt, time);
      expect(record.formulaId, expected.formulaId);
      expect(record.formulaVersion, '1');
      expect(record.inputs, expected.inputs);
      expect(record.results, expected.results);
      expect(record.notes, expected.notes);
    }
  });

  test('opening a v1 database preserves snapshots and adds precision and activity storage', () async {
    final dir = await Directory.systemTemp.createTemp('mining_v1_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/history.sqlite');
    final upgraded = AppDatabase(
      NativeDatabase(
        file,
        setup: (db) {
          db.execute('''
        CREATE TABLE calculation_records (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          formula_id TEXT NOT NULL,
          formula_version TEXT NOT NULL,
          calculated_at_micros INTEGER NOT NULL,
          inputs_json TEXT NOT NULL,
          results_json TEXT NOT NULL
        );
        PRAGMA user_version = 1;
      ''');
          db.execute(
            '''
        INSERT INTO calculation_records
          (id, formula_id, formula_version, calculated_at_micros, inputs_json, results_json)
        VALUES (7, 'unit.mass', '1', 123456789, ?, ?)
      ''',
            [
              '{"mass":{"raw":" 0.123456789 ","unit":"kg","basis":"干矿"}}',
              '{"mass":{"value":123.456789,"unit":"g","basis":"干矿"}}',
            ],
          );
        },
      ),
    );
    try {
      expect(await upgraded.readDecimalPlaces(), isEmpty);
      expect(await upgraded.readToolActivity(), isEmpty);
      final before = (await upgraded.readAll()).single;
      expect(before.id, 7);
      expect(before.snapshot.formulaId, 'unit.mass');
      expect(before.snapshot.formulaVersion, '1');
      expect(before.snapshot.calculatedAt.microsecondsSinceEpoch, 123456789);
      expect(before.snapshot.inputs['mass']!.raw, ' 0.123456789 ');
      expect(before.snapshot.results['mass']!.value, 123.456789);
      expect(before.snapshot.notes, isEmpty);
      await upgraded.writeDecimalPlaces('unit_conversion', 5);
      expect(await upgraded.append(before.snapshot), 8);
      expect(await upgraded.readToolActivity(), isEmpty);
      await upgraded.recordToolSuccess('unit_conversion');
      await expectLater(
        upgraded.writeDecimalPlaces('unit_conversion', 7),
        throwsA(isA<Exception>()),
      );
    } finally {
      await upgraded.close();
    }

    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    expect(await reopened.readDecimalPlaces(), {'unit_conversion': 5});
    expect((await reopened.readAll()).map((record) => record.id), [7, 8]);
    expect(await reopened.readToolActivity(), {
      'unit_conversion': (count: 1, lastSuccessOrder: 1, favorite: false),
    });
    expect(
      (await reopened.customSelect('PRAGMA user_version').getSingle())
          .read<int>('user_version'),
      6,
    );
  });

  test('opening a populated v2 database preserves history and precision and adds durable tool activity', () async {
    final dir = await Directory.systemTemp.createTemp('mining_v2_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/history.sqlite');
    final upgraded = AppDatabase(
      NativeDatabase(
        file,
        setup: (db) {
          db.execute('''
            CREATE TABLE calculation_records (
              id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
              formula_id TEXT NOT NULL,
              formula_version TEXT NOT NULL,
              calculated_at_micros INTEGER NOT NULL,
              inputs_json TEXT NOT NULL,
              results_json TEXT NOT NULL,
              notes_json TEXT
            );
            CREATE TABLE calculator_precisions (
              calculator_id TEXT NOT NULL PRIMARY KEY,
              decimal_places INTEGER NOT NULL CHECK (decimal_places BETWEEN 0 AND 6)
            );
            INSERT INTO calculator_precisions (calculator_id, decimal_places)
            VALUES ('unit_conversion', 6), ('dry_mass_yield', 0);
            PRAGMA user_version = 2;
          ''');
          db.execute(
            '''
            INSERT INTO calculation_records (
              id, formula_id, formula_version, calculated_at_micros,
              inputs_json, results_json, notes_json
            ) VALUES (19, 'unit.mass', '1', 123456789, ?, ?, ?)
            ''',
            [
              '{"mass":{"raw":" 000.1234567890 ","unit":"kg","basis":"干矿"}}',
              '{"mass":{"value":123.456789,"unit":"g","basis":"干矿"}}',
              '["记录说明","基准沿用原值"]',
            ],
          );
        },
      ),
    );

    Future<void> expectPreservedData(AppDatabase database) async {
      final record = (await database.readAll()).single;
      expect(record.id, 19);
      expect(record.snapshot.formulaId, 'unit.mass');
      expect(record.snapshot.formulaVersion, '1');
      expect(record.snapshot.calculatedAt.microsecondsSinceEpoch, 123456789);
      expect(record.snapshot.inputs, {
        'mass': (raw: ' 000.1234567890 ', unit: 'kg', basis: '干矿'),
      });
      expect(record.snapshot.results, {
        'mass': (value: 123.456789, unit: 'g', basis: '干矿'),
      });
      expect(record.snapshot.notes, ['记录说明', '基准沿用原值']);
      expect(await database.readDecimalPlaces(), {
        'unit_conversion': 6,
        'dry_mass_yield': 0,
      });
      expect(
        (await database.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version'),
        6,
      );
    }

    const activity = {
      'unit_conversion': (count: 2, lastSuccessOrder: 2, favorite: true),
    };
    try {
      await expectPreservedData(upgraded);
      expect(await upgraded.readToolActivity(), isEmpty);
      await upgraded.recordToolSuccess('unit_conversion');
      await upgraded.toggleToolFavorite('unit_conversion');
      await upgraded.recordToolSuccess('unit_conversion');
      expect(await upgraded.readToolActivity(), activity);
    } finally {
      await upgraded.close();
    }

    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    await expectPreservedData(reopened);
    expect(await reopened.readToolActivity(), activity);
  });

  test('opening a v3 database adds memo column and supports saving, editing and clearing memos', () async {
    final dir = await Directory.systemTemp.createTemp('mining_v3_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/history.sqlite');
    final upgraded = AppDatabase(
      NativeDatabase(
        file,
        setup: (db) {
          db.execute('''
            CREATE TABLE calculation_records (
              id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
              formula_id TEXT NOT NULL,
              formula_version TEXT NOT NULL,
              calculated_at_micros INTEGER NOT NULL,
              inputs_json TEXT NOT NULL,
              results_json TEXT NOT NULL,
              notes_json TEXT
            );
            CREATE TABLE calculator_precisions (
              calculator_id TEXT NOT NULL PRIMARY KEY,
              decimal_places INTEGER NOT NULL CHECK (decimal_places BETWEEN 0 AND 6)
            );
            CREATE TABLE tool_activities (
              tool_id TEXT NOT NULL PRIMARY KEY,
              success_count INTEGER NOT NULL DEFAULT 0,
              last_success_order INTEGER NOT NULL DEFAULT 0,
              favorite INTEGER NOT NULL DEFAULT 0
            );
            PRAGMA user_version = 3;
          ''');
          db.execute(
            '''
            INSERT INTO calculation_records (
              id, formula_id, formula_version, calculated_at_micros,
              inputs_json, results_json, notes_json
            ) VALUES (1, 'dry_mass_yield', '1', 123456789, ?, ?, NULL)
            ''',
            [
              '{"feed":{"raw":"100","unit":"kg","basis":"干基"},"product":{"raw":"25","unit":"kg","basis":"干基"}}',
              '{"value":{"value":25.0,"unit":"%","basis":""}}',
            ],
          );
        },
      ),
    );
    late final int withMemoId;
    try {
      expect(
        (await upgraded.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version'),
        6,
      );
      final legacy = (await upgraded.readAll()).single;
      expect(legacy.snapshot.memo, isNull);
      withMemoId = await upgraded.append(
        CalculationSnapshot(
          formulaId: 'three_grade',
          formulaVersion: '1',
          calculatedAt: DateTime.utc(2026, 11, 28),
          inputs: {'feedGrade': (raw: '4', unit: '%', basis: 'Cu')},
          results: {'value': (value: 25, unit: '%', basis: '干给矿质量')},
          memo: '  Na2SO3 条件(6)  ',
        ),
      );
      await upgraded.updateMemo(1, '  老记录补充备注  ');
      await upgraded.updateMemo(withMemoId, '   ');
    } finally {
      await upgraded.close();
    }

    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    final rows = await reopened.readAll();
    expect(rows.singleWhere((row) => row.id == 1).snapshot.memo, '老记录补充备注');
    expect(
      rows.singleWhere((row) => row.id == withMemoId).snapshot.memo,
      isNull,
    );
  });

  test(
    'opening a v4 database adds preferences and the recent-history index',
    () async {
      final dir = await Directory.systemTemp.createTemp('mining_v4_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/history.sqlite');
      final upgraded = AppDatabase(
        NativeDatabase(
          file,
          setup: (db) {
            db.execute('''
              CREATE TABLE calculation_records (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                formula_id TEXT NOT NULL,
                formula_version TEXT NOT NULL,
                calculated_at_micros INTEGER NOT NULL,
                inputs_json TEXT NOT NULL,
                results_json TEXT NOT NULL,
                notes_json TEXT,
                memo TEXT
              );
              CREATE TABLE calculator_precisions (
                calculator_id TEXT NOT NULL PRIMARY KEY,
                decimal_places INTEGER NOT NULL CHECK (decimal_places BETWEEN 0 AND 6)
              );
              CREATE TABLE tool_activities (
                tool_id TEXT NOT NULL PRIMARY KEY,
                success_count INTEGER NOT NULL DEFAULT 0,
                last_success_order INTEGER NOT NULL DEFAULT 0,
                favorite INTEGER NOT NULL DEFAULT 0
              );
              PRAGMA user_version = 4;
            ''');
          },
        ),
      );
      addTearDown(upgraded.close);
      expect(
        (await upgraded.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version'),
        6,
      );
      expect(await upgraded.readPreference(themeModePreferenceKey), isNull);
      await upgraded.writePreference(themeModePreferenceKey, 'dark');
      expect(await upgraded.readPreference(themeModePreferenceKey), 'dark');
      final indexes = await upgraded
          .customSelect("PRAGMA index_list('calculation_records')")
          .get();
      expect(
        indexes.map((row) => row.read<String>('name')),
        contains('idx_calculation_records_recent'),
      );
    },
  );

  test('v5 → v6 preserves all four tables and persists opaque metadata and formulas', () async {
    final dir = await Directory.systemTemp.createTemp('mining_v5_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/history.sqlite');
    final database = AppDatabase(
      NativeDatabase(
        file,
        setup: (db) {
          db.execute('''
        CREATE TABLE calculation_records (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          formula_id TEXT NOT NULL,
          formula_version TEXT NOT NULL,
          calculated_at_micros INTEGER NOT NULL,
          inputs_json TEXT NOT NULL,
          results_json TEXT NOT NULL,
          notes_json TEXT,
          memo TEXT
        );
        CREATE INDEX idx_calculation_records_recent
          ON calculation_records (calculated_at_micros DESC, id DESC);
        CREATE TABLE calculator_precisions (
          calculator_id TEXT NOT NULL PRIMARY KEY,
          decimal_places INTEGER NOT NULL CHECK (decimal_places BETWEEN 0 AND 6)
        );
        CREATE TABLE tool_activities (
          tool_id TEXT NOT NULL PRIMARY KEY,
          success_count INTEGER NOT NULL DEFAULT 0,
          last_success_order INTEGER NOT NULL DEFAULT 0,
          favorite INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE app_preferences (
          preference_key TEXT NOT NULL PRIMARY KEY,
          preference_value TEXT NOT NULL
        );
        INSERT INTO calculation_records VALUES (
          8, 'original', '1', 123,
          '{"in":{"raw":" 1.20 ","unit":"kg","basis":"干基"}}',
          '{"out":{"value":1.2,"unit":"kg","basis":"干基"}}',
          '["既有说明"]', '备注'
        );
        INSERT INTO calculator_precisions VALUES ('original', 6);
        INSERT INTO tool_activities VALUES ('original', 7, 4, 1);
        INSERT INTO app_preferences VALUES ('themeMode', 'dark');
        PRAGMA user_version = 5;
      ''');
        },
      ),
    );
    final time = DateTime.utc(2026, 12, 2, 1, 2, 3, 4, 5);
    final formula = _customFormula('custom', time);
    const metadata =
        '{"formulaId": "custom", "ast": {"type":"variable","varId":"x"}}';
    late final int savedId;
    try {
      expect(
        (await database.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version'),
        6,
      );
      final (id: id, snapshot: old) = (await database.readAll()).single;
      expect(id, 8);
      expect(old.formulaId, 'original');
      expect(old.formulaVersion, '1');
      expect(old.calculatedAt.microsecondsSinceEpoch, 123);
      expect(old.inputs, {'in': (raw: ' 1.20 ', unit: 'kg', basis: '干基')});
      expect(old.results, {'out': (value: 1.2, unit: 'kg', basis: '干基')});
      expect(old.notes, ['既有说明']);
      expect(old.memo, '备注');
      expect(old.metadataJson, isNull);
      expect(await database.readDecimalPlaces(), {'original': 6});
      expect(await database.readToolActivity(), {
        'original': (count: 7, lastSuccessOrder: 4, favorite: true),
      });
      expect(await database.readPreference(themeModePreferenceKey), 'dark');

      final repository = database.customFormulaRepository;
      expect(await repository.readAll(), isEmpty);
      await repository.upsert(formula);
      savedId = await database.append(
        CalculationSnapshot(
          formulaId: formula.id,
          formulaVersion: '1',
          calculatedAt: time,
          inputs: old.inputs,
          results: old.results,
          metadataJson: metadata,
        ),
      );
      expect(
        (await database.watchAll().first).first.snapshot.metadataJson,
        metadata,
      );
      await database.updateMemo(savedId, '  更新后的备注  ');
      final revised = (await database.watchAll().first).first.snapshot;
      expect(revised.memo, '更新后的备注');
      expect(revised.metadataJson, metadata);
    } finally {
      await database.close();
    }

    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    final saved = (await reopened.readAll()).singleWhere(
      (r) => r.id == savedId,
    );
    expect(saved.snapshot.metadataJson, metadata);
    expect(saved.snapshot.memo, '更新后的备注');
    expect(
      (await reopened.customFormulaRepository.readById(formula.id))!.toJson(),
      formula.toJson(),
    );
    await reopened.customFormulaRepository.deleteById(formula.id);
    expect(await reopened.customFormulaRepository.readById(formula.id), isNull);
    expect((await reopened.readAll()).last.snapshot.metadataJson, metadata);
  });

  test('formula repository atomically upserts, orders, streams and deletes batches', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = database.customFormulaRepository;
    final events = StreamIterator(repository.watchAll());
    addTearDown(events.cancel);
    final time = DateTime.utc(2026, 12, 2);
    final earlier = time.subtract(const Duration(seconds: 1));
    final a = _customFormula('a', time);
    final b = _customFormula('b', time);
    final c = _customFormula('c', earlier);
    expect(await events.moveNext(), isTrue);
    expect(events.current, isEmpty);
    await repository.upsertAll([a, c, b]);
    expect(await events.moveNext(), isTrue);
    expect(events.current.map((f) => f.id), ['b', 'a', 'c']);
    expect((await repository.readAll()).map((f) => f.id), ['b', 'a', 'c']);

    final update = _customFormula(
      'a',
      time.add(const Duration(seconds: 1)),
      name: '已更新',
    );
    await repository.upsert(update);
    expect(await events.moveNext(), isTrue);
    expect(events.current.map((f) => f.id), ['a', 'b', 'c']);
    expect((await repository.readById('a'))!.toJson(), update.toJson());
    await expectLater(
      repository.upsertAll([
        _customFormula('new', time),
        _customFormula('invalid', time, places: 7),
      ]),
      throwsFormatException,
    );
    expect(await repository.readById('new'), isNull);

    await repository.deleteByIds(['b', 'c', 'missing']);
    expect(await events.moveNext(), isTrue);
    expect(events.current.single.id, 'a');
    await repository.deleteByIds([]);
    await repository.deleteById('a');
    expect(await events.moveNext(), isTrue);
    expect(events.current, isEmpty);
  });

  test('custom_formulas SQL enforces precision bounds and supplies column defaults', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    for (final places in [-1, 7]) {
      await expectLater(
        database.customStatement(
          '''
        INSERT INTO custom_formulas
          (id, name, ast_json, variables_json, result_label, default_decimal_places,
           created_at_micros, updated_at_micros)
        VALUES ('invalid', '公式', '{}', '[]', '结果', ?, 100, 100)
      ''',
          [places],
        ),
        throwsA(isA<Exception>()),
      );
    }
    await database.customStatement('''
      INSERT INTO custom_formulas
        (id, name, ast_json, variables_json, result_label, created_at_micros, updated_at_micros)
      VALUES ('default', '默认公式', '{"type":"number","raw":"1"}', '[]', '结果', 100, 100)
    ''');
    final formula = (await database.customFormulaRepository.readAll()).single;
    expect(formula.defaultDecimalPlaces, 3);
    expect(formula.description, '');
    expect(formula.resultUnit, '');
  });

  test(
    'watchAll streams newest records first and refreshes after writes',
    () async {
      final dir = await Directory.systemTemp.createTemp('mining_watch_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/history.sqlite');
      final database = AppDatabase(NativeDatabase(file));
      addTearDown(database.close);
      CalculationSnapshot sample(DateTime time, String raw) =>
          CalculationSnapshot(
            formulaId: 'unit_conversion',
            formulaVersion: '1',
            calculatedAt: time,
            inputs: {'source': (raw: raw, unit: 'kg', basis: '')},
            results: {'value': (value: 1000, unit: 'g', basis: '')},
          );
      final earlier = await database.append(
        sample(DateTime.utc(2026, 1, 2), '1'),
      );
      final later = await database.append(
        sample(DateTime.utc(2026, 1, 3), '2'),
      );
      final sameTime = await database.append(
        sample(DateTime.utc(2026, 1, 2), '3'),
      );
      final initial = await database.watchAll().first;
      expect(initial.map((record) => record.id), [later, sameTime, earlier]);

      final stream = StreamIterator(database.watchAll());
      addTearDown(stream.cancel);
      expect(await stream.moveNext(), isTrue);
      expect(stream.current.map((record) => record.id), [
        later,
        sameTime,
        earlier,
      ]);
      final newest = await database.append(
        sample(DateTime.utc(2026, 1, 4), '4'),
      );
      expect(await stream.moveNext(), isTrue);
      expect(stream.current.first.id, newest);
    },
  );

  test('watchAll reuses decoded snapshots for unchanged rows across memo edit, insert and delete', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    CalculationSnapshot sample(String raw) => CalculationSnapshot(
      formulaId: 'unit_conversion',
      formulaVersion: '1',
      calculatedAt: DateTime.utc(2026, 1, 2),
      inputs: {'source': (raw: raw, unit: 'kg', basis: '')},
      results: {'value': (value: 1000, unit: 'g', basis: '')},
    );

    final firstId = await database.append(sample('1'));
    final secondId = await database.append(sample('2'));
    final stream = StreamIterator(database.watchAll());
    addTearDown(stream.cancel);

    expect(await stream.moveNext(), isTrue);
    final initialById = {for (final r in stream.current) r.id: r.snapshot};
    expect(
      () => (initialById[firstId]!.inputs as Map)['x'] = (
        raw: '0',
        unit: 'g',
        basis: '',
      ),
      throwsUnsupportedError,
    );

    await database.updateMemo(firstId, '已复核');
    expect(await stream.moveNext(), isTrue);
    final afterMemoById = {for (final r in stream.current) r.id: r.snapshot};
    expect(afterMemoById[firstId]!.memo, '已复核');
    expect(identical(afterMemoById[firstId], initialById[firstId]), isFalse);
    expect(identical(afterMemoById[secondId], initialById[secondId]), isTrue);

    final thirdId = await database.append(sample('3'));
    expect(await stream.moveNext(), isTrue);
    final afterInsertById = {for (final r in stream.current) r.id: r.snapshot};
    expect(identical(afterInsertById[firstId], afterMemoById[firstId]), isTrue);
    expect(identical(afterInsertById[secondId], initialById[secondId]), isTrue);
    expect(afterInsertById[thirdId]!.inputs['source']!.raw, '3');

    await database.deleteById(secondId);
    expect(await stream.moveNext(), isTrue);
    final afterDeleteById = {for (final r in stream.current) r.id: r.snapshot};
    expect(afterDeleteById.containsKey(secondId), isFalse);
    expect(identical(afterDeleteById[firstId], afterMemoById[firstId]), isTrue);
  });
}

CustomFormulaSpec _customFormula(
  String id,
  DateTime updatedAt, {
  String name = '自定义公式',
  int places = 6,
}) => CustomFormulaSpec(
  id: id,
  name: name,
  description: '保留原始结构',
  ast: const GroupNode(VariableRefNode('x')),
  variables: const [CustomFormulaVariable(varId: 'x', label: '输入', unit: '%')],
  resultLabel: '结果',
  resultUnit: '%',
  defaultDecimalPlaces: places,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: updatedAt,
);
