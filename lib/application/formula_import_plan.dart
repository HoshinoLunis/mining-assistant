import 'package:mining_core/mining_core.dart';

import 'custom_formula_repository.dart';

enum FormulaConflictKind { sameId, sameName }

enum FormulaConflictStrategy { keepBoth, overwrite, skip }

typedef FormulaImportEntry = ({
  CustomFormulaSpec incoming,
  CustomFormulaSpec? target,
  FormulaConflictKind? conflict,
  FormulaConflictStrategy? strategy,
  String? savedName,
});

typedef FormulaImportReport = ({int added, int overwritten, int skipped});

typedef FormulaImportPlan = ({
  List<FormulaImportEntry> entries,
  List<CustomFormulaSpec> writes,
  FormulaImportReport report,
});

/// Plans writes in file order against the library and earlier choices.
/// No repository writes occur until the complete plan is confirmed.
final class FormulaImportPlanner {
  FormulaImportPlanner({
    required List<CustomFormulaSpec> incoming,
    required List<CustomFormulaSpec> existing,
    this._newId = newCustomFormulaId,
  }) : _incoming = List.unmodifiable(incoming),
       _existing = List.unmodifiable(existing),
       _reservedIds = {
         ...incoming.map((f) => f.id),
         ...existing.map((f) => f.id),
       };

  final List<CustomFormulaSpec> _incoming;
  final List<CustomFormulaSpec> _existing;
  final String Function() _newId;
  final Set<String> _reservedIds;
  final _copyIds = <int, String>{};

  FormulaImportPlan plan(
    Map<int, FormulaConflictStrategy> choices, {
    required DateTime importedAt,
  }) {
    final library = {for (final formula in _existing) formula.id: formula};
    final writes = <String, CustomFormulaSpec>{};
    final entries = <FormulaImportEntry>[];
    var added = 0;
    var overwritten = 0;
    var skipped = 0;
    for (final (index, incoming) in _incoming.indexed) {
      final name = incoming.name.trim();
      final sameId = library[incoming.id];
      final sameName = library.values
          .where((formula) => formula.name.trim() == name)
          .firstOrNull;
      final target = sameId ?? sameName;
      final conflict = sameId != null
          ? FormulaConflictKind.sameId
          : sameName != null
          ? FormulaConflictKind.sameName
          : null;
      final strategy = conflict == null
          ? null
          : choices[index] ?? FormulaConflictStrategy.keepBoth;
      if (strategy == FormulaConflictStrategy.skip) {
        skipped++;
        entries.add((
          incoming: incoming,
          target: target,
          conflict: conflict,
          strategy: strategy,
          savedName: null,
        ));
        continue;
      }

      final isOverwrite = strategy == FormulaConflictStrategy.overwrite;
      final id = switch (strategy) {
        FormulaConflictStrategy.overwrite => target!.id,
        FormulaConflictStrategy.keepBoth => _copyIds.putIfAbsent(
          index,
          _uniqueId,
        ),
        _ => incoming.id,
      };
      final occupied = {
        for (final formula in library.values)
          if (formula.id != id) formula.name.trim(),
      };
      final reserved = _incoming
          .skip(index + 1)
          .map((formula) => formula.name.trim())
          .toSet();
      final safeName = _availableName(name, occupied, reserved);
      final updated = CustomFormulaSpec(
        id: id,
        name: safeName,
        description: incoming.description,
        ast: incoming.ast,
        variables: incoming.variables,
        resultLabel: incoming.resultLabel,
        resultUnit: incoming.resultUnit,
        defaultDecimalPlaces: incoming.defaultDecimalPlaces,
        createdAt: isOverwrite ? target!.createdAt : incoming.createdAt,
        updatedAt: importedAt,
      );
      library[id] = updated;
      writes[id] = updated;
      if (isOverwrite) {
        overwritten++;
      } else {
        added++;
      }
      entries.add((
        incoming: incoming,
        target: target,
        conflict: conflict,
        strategy: strategy,
        savedName: safeName,
      ));
    }
    return (
      entries: List.unmodifiable(entries),
      writes: List.unmodifiable(writes.values),
      report: (added: added, overwritten: overwritten, skipped: skipped),
    );
  }

  String _uniqueId() {
    var id = _newId();
    while (!_reservedIds.add(id)) {
      id = _newId();
    }
    return id;
  }

  String _availableName(
    String name,
    Set<String> occupied,
    Set<String> reserved,
  ) {
    if (!occupied.contains(name)) return name;
    var candidate = '$name (导入)';
    var sequence = 2;
    while (occupied.contains(candidate) || reserved.contains(candidate)) {
      candidate = '$name (导入 ${sequence++})';
    }
    return candidate;
  }
}
