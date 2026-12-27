import 'dart:convert';

import 'package:mining_core/mining_core.dart';

import 'record_repository.dart';

const batchBalanceMetadataType = 'batch_test_balance_v2';

final _v1BatchRowPattern = RegExp(
  r'^batch(?:Name|Mass|MainGrade|SubGrade|Selected)(\d+)$',
);

String encodeBatchBalanceMetadata(BatchBalanceReport report) =>
    jsonEncode(report.toJson());

final _gradeKey = RegExp(r'^batchGrade_p(\d+)_(c\d+)$');

/// 0.8.0 stored component labels by position but assays by the old controller
/// ID. Re-map a copy, leaving the frozen database row untouched. Never guess
/// when labels or IDs disagree with the saved grade basis.
Map<String, RecordedInput> batchInputsForRead(
  CalculationSnapshot snapshot, {
  BatchBalanceReport? report,
}) {
  final inputs = snapshot.inputs;
  if (!inputs.containsKey('batchCompCount')) return inputs;
  final components = (report ?? decodeBatchBalanceReport(snapshot))?.components;
  if (components == null) return inputs;
  final ids = <String, String>{};
  for (final (index, component) in components.indexed) {
    final position = index + 1;
    if (ids.containsKey(component.id) ||
        inputs['batchCompName$position']?.raw.trim() != component.name.trim()) {
      return inputs;
    }
    ids[component.id] = 'c$position';
  }
  if (ids.entries.every((pair) => pair.key == pair.value)) return inputs;

  final mapped = <String, RecordedInput>{};
  for (final entry in inputs.entries) {
    var key = entry.key;
    final grade = _gradeKey.firstMatch(key);
    if (grade != null) {
      final id = ids[grade[2]];
      if (id == null) return inputs;
      key = 'batchGrade_p${grade[1]}_$id';
    }
    mapped[key] = entry.value;
  }
  return mapped;
}

/// Decodes a structured [BatchBalanceReport] from either a v2 snapshot
/// (`metadataJson`) or a legacy v1 snapshot (`inputs`).
BatchBalanceReport? decodeBatchBalanceReport(CalculationSnapshot snapshot) {
  if (snapshot.formulaId != 'batch_test_balance') return null;

  final rawMeta = snapshot.metadataJson;
  if (rawMeta != null && rawMeta.isNotEmpty) {
    try {
      final decoded = jsonDecode(rawMeta);
      if (decoded is Map<String, Object?> &&
          decoded['type'] == batchBalanceMetadataType) {
        _restoreZeroMassAssays(decoded, snapshot.inputs);
        return BatchBalanceReport.fromJson(decoded);
      }
    } on FormatException {
      // Fall through to legacy input reconstruction.
    } on Object {
      // Fall through to legacy input reconstruction.
    }
  }

  return _reconstructV1BatchReport(snapshot.inputs);
}

// Older snapshots computed every product's grade as contained mass / dry
// mass, losing the recorded assay when the net mass was zero. Only repair
// those product cells in the decoded copy, never recompute historical totals.
void _restoreZeroMassAssays(
  Map<String, Object?> data,
  Map<String, RecordedInput> inputs,
) {
  final rows = data['productRows'];
  if (rows is! List) return;
  for (final (index, row) in rows.indexed) {
    if (row is! Map || row['dryMass'] != 0) continue;
    final metrics = row['metrics'];
    if (metrics is! Map<String, Object?>) continue;
    for (final entry in metrics.entries) {
      final metric = entry.value;
      final raw = inputs['batchGrade_p${index + 1}_${entry.key}'];
      if (metric is! Map || raw == null || metric['grade'] != 0) continue;
      final name = raw.basis.trim();
      if ((name.isEmpty ? '目标组分' : name) != metric['componentName']) continue;
      final unit = _unitBySymbol(raw.unit, QuantityKind.massFraction);
      if (unit == null) continue;
      try {
        final target = MiningUnit.values.byName(metric['gradeUnit'] as String);
        metric['grade'] = Measurement.parse(raw.raw, unit).inUnit(target).value;
      } on UnitException {
        // An unusable input must not invalidate the entire saved report.
      }
    }
  }
}

BatchBalanceReport? _reconstructV1BatchReport(
  Map<String, RecordedInput> inputs,
) {
  try {
    final mainName = (inputs['mainComponent']?.raw ?? '').trim();
    final subName = (inputs['subComponent']?.raw ?? '').trim();
    final components = <BatchComponentSpec>[
      BatchComponentSpec(id: 'c1', name: mainName, isImpurity: false),
      if (subName.isNotEmpty)
        BatchComponentSpec(id: 'c2', name: subName, isImpurity: true),
    ];

    Measurement? tare;
    if (inputs['uniformTare'] case final rawTare?
        when rawTare.raw.trim().isNotEmpty) {
      final unit = _unitBySymbol(rawTare.unit, QuantityKind.mass);
      if (unit == null) return null;
      tare = Measurement.parse(rawTare.raw, unit);
    }

    final indices = {
      for (final key in inputs.keys)
        if (_v1BatchRowPattern.firstMatch(key) case final match?)
          int.parse(match.group(1)!),
    }.toList()..sort();
    if (indices.isEmpty) return null;

    final products = <BatchTestProductV2>[];
    for (final index in indices) {
      final rawMass = inputs['batchMass$index'];
      final rawMain = inputs['batchMainGrade$index'];
      if (rawMass == null || rawMain == null) return null;
      final massUnit = _unitBySymbol(rawMass.unit, QuantityKind.mass);
      final mainUnit = _unitBySymbol(rawMain.unit, QuantityKind.massFraction);
      if (massUnit == null || mainUnit == null) return null;
      final grades = <String, Measurement>{
        'c1': Measurement.parse(rawMain.raw, mainUnit, basis: mainName),
      };
      if (subName.isNotEmpty) {
        final rawSub = inputs['batchSubGrade$index'];
        if (rawSub == null) return null;
        final subUnit = _unitBySymbol(rawSub.unit, QuantityKind.massFraction);
        if (subUnit == null) return null;
        grades['c2'] = Measurement.parse(rawSub.raw, subUnit, basis: subName);
      }
      final role = inputs['batchSelected$index']?.raw == '是'
          ? BatchProductRole.concentrate
          : BatchProductRole.unmarked;
      products.add((
        name: inputs['batchName$index']?.raw ?? '',
        role: role,
        mass: Measurement.parse(
          rawMass.raw,
          massUnit,
          basis: tare == null ? dryMassBasis : '',
        ),
        grades: grades,
      ));
    }

    return calculateBatchTestBalanceV2(
      components: components,
      uniformTare: tare,
      products: products,
    );
  } on Object {
    return null;
  }
}

MiningUnit? _unitBySymbol(String symbol, QuantityKind kind) {
  for (final unit in MiningUnit.values) {
    if (unit.kind == kind && unit.symbol == symbol) return unit;
  }
  return null;
}
