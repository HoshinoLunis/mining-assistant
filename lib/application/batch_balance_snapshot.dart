import 'dart:convert';

import 'package:mining_core/mining_core.dart';

import 'record_repository.dart';

const batchBalanceMetadataType = 'batch_test_balance_v2';

final _v1BatchRowPattern = RegExp(
  r'^batch(?:Name|Mass|MainGrade|SubGrade|Selected)(\d+)$',
);

String encodeBatchBalanceMetadata(BatchBalanceReport report) =>
    jsonEncode(report.toJson());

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
