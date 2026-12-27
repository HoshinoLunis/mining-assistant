import 'package:mining_core/mining_core.dart';

typedef BatchComponentColumn = ({
  String key,
  String name,
  MiningUnit unit,
  bool isImpurity,
});

/// The table and the exported summary must agree on column identity, order,
/// reporting unit and whether to show impurity decrease or enrichment.
List<BatchComponentColumn> alignBatchComponents(
  Iterable<BatchBalanceReport> reports,
) {
  final columns = <String, BatchComponentColumn>{};
  for (final report in reports) {
    for (final component in report.components) {
      final key = component.displayName.toLowerCase();
      columns.putIfAbsent(
        key,
        () => (
          key: key,
          name: component.displayName,
          unit: report.totalRow.metrics[component.id]!.gradeUnit,
          isImpurity: component.isImpurity,
        ),
      );
    }
  }
  return List.unmodifiable(columns.values);
}
