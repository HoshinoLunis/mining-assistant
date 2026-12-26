import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../application/record_repository.dart';
import 'calculator_catalog.dart';

final class CalculatorEntry {
  CalculatorEntry(this.spec)
    : unit = spec.unit,
      basisText = switch (spec.basis) {
        InputBasis.component ||
        InputBasis.optionalComponent ||
        InputBasis.optional => TextEditingController(),
        _ => null,
      };

  final CalculatorInput spec;
  final number = TextEditingController();
  final TextEditingController? basisText;
  MiningUnit unit;

  bool get hasInput =>
      number.text.isNotEmpty ||
      (basisText?.text.isNotEmpty ?? false) ||
      unit != spec.unit;

  void reset() {
    number.clear();
    basisText?.clear();
    unit = spec.unit;
  }

  bool restore(
    RecordedInput? input, {
    QuantityKind? kind,
    String? basisOverride,
    bool? allowGradeUnits,
  }) {
    if (input == null) return false;
    final matchingUnits = calculatorUnits(
      kind ?? spec.unit.kind,
      includeGradeGramsPerTonne: allowGradeUnits ?? spec.allowGradeUnits,
    ).where((candidate) => candidate.symbol == input.unit);
    if (matchingUnits.length != 1) return false;
    final requiredBasis =
        basisOverride ?? (spec.basis == InputBasis.dry ? dryMassBasis : null);
    if (requiredBasis != null && input.basis != requiredBasis) {
      return false;
    }
    number.text = input.raw;
    unit = matchingUnits.single;
    basisText?.text = input.basis;
    return true;
  }

  Measurement read(
    Map<String, RecordedInput> inputs, {
    String? id,
    String? label,
    String sharedComponent = '',
    String? basisOverride,
  }) {
    final basis =
        basisOverride ??
        switch (spec.basis) {
          InputBasis.dry => dryMassBasis,
          InputBasis.wet => wetMassBasis,
          InputBasis.sharedComponent => sharedComponent,
          _ => basisText?.text ?? '',
        };
    final raw = number.text;
    inputs[id ?? spec.id] = (raw: raw, unit: unit.symbol, basis: basis);
    if (raw.trim().isEmpty) {
      throw CalculatorInputException(
        '${label ?? spec.label}：请输入数值。',
        incomplete: true,
      );
    }
    try {
      return Measurement.parse(raw, unit, basis: basis);
    } on UnitException catch (error) {
      throw CalculatorInputException(
        '${label ?? spec.label}：${calculatorUnitMessage(error.code)}',
      );
    }
  }

  Measurement? validateIfFilled({String? label}) {
    final raw = number.text;
    if (raw.trim().isEmpty) return null;
    try {
      return Measurement.parse(raw, unit);
    } on UnitException catch (error) {
      throw CalculatorInputException(
        '${label ?? spec.label}：${calculatorUnitMessage(error.code)}',
      );
    }
  }

  void dispose() {
    number.dispose();
    basisText?.dispose();
  }
}

final class CalculatorInputException implements Exception {
  const CalculatorInputException(this.message, {this.incomplete = false});

  final String message;
  final bool incomplete;
}

class CalculatorInputField extends StatelessWidget {
  const CalculatorInputField({
    required this.entry,
    required this.enabled,
    required this.onChanged,
    this.label,
    this.unitLabel = '单位',
    this.allowGradeUnits,
    this.onDone,
    super.key,
  });

  final CalculatorEntry entry;
  final bool enabled;
  final VoidCallback onChanged;
  final String? label;
  final String unitLabel;
  final bool? allowGradeUnits;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final spec = entry.spec;
    final fieldLabel = label ?? spec.label;
    final basis = spec.basis == InputBasis.optionalComponent
        ? null
        : entry.basisText;
    return Column(
      spacing: 8,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: TextField(
                key: ValueKey('number-${spec.id}'),
                controller: entry.number,
                enabled: enabled,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
                textInputAction: onDone != null && basis == null
                    ? TextInputAction.done
                    : TextInputAction.next,
                onSubmitted: basis == null ? _submit : null,
                decoration: calculatorFieldDecoration(
                  context,
                  fieldLabel,
                  hint: spec.hint,
                ),
                onChanged: (_) => onChanged(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: CalculatorDropdown<MiningUnit>(
                label: unitLabel,
                value: entry.unit,
                values: calculatorUnits(
                  entry.unit.kind,
                  includeGradeGramsPerTonne:
                      allowGradeUnits ?? spec.allowGradeUnits,
                ),
                display: (unit) => unit.symbol,
                enabled: enabled,
                fieldId: 'unit-${spec.id}',
                onChanged: (unit) {
                  entry.unit = unit;
                  onChanged();
                },
              ),
            ),
          ],
        ),
        if (basis != null)
          TextField(
            key: ValueKey('basis-${spec.id}'),
            controller: basis,
            enabled: enabled,
            textInputAction: onDone == null
                ? TextInputAction.next
                : TextInputAction.done,
            onSubmitted: _submit,
            decoration: calculatorFieldDecoration(
              context,
              spec.basis == InputBasis.component ? '$fieldLabel组分' : '基准（可选）',
              hint: spec.basis == InputBasis.component ? '例如 Cu' : null,
            ),
            onChanged: (_) => onChanged(),
          ),
      ],
    );
  }

  ValueChanged<String>? get _submit => onDone == null ? null : (_) => onDone!();
}

class CalculatorDropdown<T> extends StatelessWidget {
  const CalculatorDropdown({
    required this.label,
    required this.value,
    required this.values,
    required this.display,
    required this.enabled,
    required this.onChanged,
    this.fieldId,
    this.hint,
    super.key,
  });

  final String label;
  final T? value;
  final List<T> values;
  final String Function(T) display;
  final bool enabled;
  final ValueChanged<T> onChanged;
  final String? fieldId;
  final String? hint;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    key: value == null
        ? ValueKey((fieldId ?? label, null))
        : ValueKey((fieldId ?? label, value!)),
    initialValue: value,
    isExpanded: true,
    decoration: calculatorFieldDecoration(context, label),
    hint: hint == null ? null : Text(hint!),
    items: [
      for (final item in values)
        DropdownMenuItem(value: item, child: Text(display(item))),
    ],
    onChanged: enabled
        ? (item) {
            if (item != null) onChanged(item);
          }
        : null,
  );
}

InputDecoration calculatorFieldDecoration(
  BuildContext context,
  String label, {
  String? hint,
}) {
  final colors = Theme.of(context).colorScheme;
  final fill = colors.brightness == Brightness.light
      ? colors.surfaceContainerLowest
      : colors.surfaceContainer;
  return InputDecoration(
    labelText: label,
    hintText: hint,
    isDense: true,
    filled: true,
    fillColor: fill,
    constraints: const BoxConstraints(minHeight: 48),
    contentPadding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: colors.outlineVariant),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: colors.primary, width: 1.8),
    ),
  );
}

final Map<QuantityKind, List<MiningUnit>> _calculatorUnits = {
  for (final kind in QuantityKind.values)
    kind: List<MiningUnit>.unmodifiable(
      MiningUnit.values.where(
        (unit) =>
            unit.kind == kind &&
            (kind != QuantityKind.massFraction ||
                unit != MiningUnit.gradeGramsPerTonne),
      ),
    ),
};

final List<MiningUnit> _gradeFractionUnits = List<MiningUnit>.unmodifiable(
  MiningUnit.values.where((unit) => unit.kind == QuantityKind.massFraction),
);

List<MiningUnit> calculatorUnits(
  QuantityKind kind, {
  bool includeGradeGramsPerTonne = false,
}) {
  if (kind == QuantityKind.massFraction && includeGradeGramsPerTonne) {
    return _gradeFractionUnits;
  }
  return _calculatorUnits[kind] ?? const <MiningUnit>[];
}

String calculatorUnitMessage(UnitError error) => switch (error) {
  UnitError.invalidNumber => '请输入有效的有限数值。',
  UnitError.negativeValue => '数值不能为负。',
  UnitError.fractionOutOfRange => '质量分数须在 0–100%（0–1 kg/kg，品位 0–1000000 g/t）内。',
  UnitError.incompatibleUnits => '所选单位与该物理量不匹配。',
  UnitError.outOfRange => '数值超出可表示范围。',
};
