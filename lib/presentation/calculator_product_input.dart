import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import 'calculator_catalog.dart';
import 'calculator_form_input.dart';
import 'mining_widgets.dart';

final class CalculatorProductRow {
  CalculatorProductRow(this.id)
    : mass = CalculatorEntry(
        CalculatorInput(
          'productMass$id',
          '干质量',
          MiningUnit.kilogram,
          basis: InputBasis.dry,
        ),
      ),
      grade = CalculatorEntry(
        CalculatorInput(
          'productGrade$id',
          '品位',
          MiningUnit.percent,
          basis: InputBasis.sharedComponent,
          allowGradeUnits: true,
        ),
      );

  final int id;
  final CalculatorEntry mass;
  final CalculatorEntry grade;
  bool selected = false;

  void dispose() {
    mass.dispose();
    grade.dispose();
  }
}

class CalculatorProductFields extends StatelessWidget {
  const CalculatorProductFields({
    required this.row,
    required this.index,
    required this.selectProducts,
    required this.enabled,
    required this.onChanged,
    required this.onRemove,
    this.onDone,
    super.key,
  });

  final CalculatorProductRow row;
  final int index;
  final bool selectProducts;
  final bool enabled;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => MiningSurface(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '产品 $index',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: '移除产品 $index',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: enabled ? onRemove : null,
                ),
            ],
          ),
          if (selectProducts)
            CheckboxListTile(
              key: ValueKey('select-product-${row.id}'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('计入分子'),
              value: row.selected,
              onChanged: enabled
                  ? (value) {
                      row.selected = value!;
                      onChanged();
                    }
                  : null,
            ),
          const SizedBox(height: 8),
          CalculatorInputField(
            entry: row.mass,
            enabled: enabled,
            onChanged: onChanged,
          ),
          const SizedBox(height: 10),
          CalculatorInputField(
            entry: row.grade,
            enabled: enabled,
            onChanged: onChanged,
            onDone: onDone,
          ),
        ],
      ),
    ),
  );
}
