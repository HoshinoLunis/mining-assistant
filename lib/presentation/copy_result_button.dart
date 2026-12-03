import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import '../application/custom_formula_snapshot.dart';
import '../application/record_repository.dart';
import 'calculator_catalog.dart';
import 'result_format.dart';

class CopyResultButton extends StatelessWidget {
  const CopyResultButton({
    super.key,
    required this.snapshot,
    required this.calculator,
    required this.places,
    this.compact = false,
    this.memoOverride,
  });

  final CalculationSnapshot snapshot;
  final Calculator? calculator;
  final int places;
  final bool compact;
  final String? memoOverride;

  @override
  Widget build(BuildContext context) {
    final onPressed = snapshot.results.isEmpty ? null : () => _copy(context);
    if (!compact) {
      return OutlinedButton.icon(
        key: const ValueKey('copy-result-button'),
        onPressed: onPressed,
        icon: const Icon(Icons.copy_outlined),
        label: const Text('复制结果'),
      );
    }
    return Tooltip(
      message: '复制结果',
      child: OutlinedButton.icon(
        key: const ValueKey('copy-result-button'),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.copy_outlined, size: 17),
        label: const Text('复制'),
      ),
    );
  }

  Future<void> _copy(BuildContext context) async {
    final effectiveMemo = memoOverride ?? snapshot.memo;
    final custom = readFrozenCustomFormula(snapshot)?.formula;
    final text = [
      if (!compact && custom != null && custom.name != custom.resultLabel)
        custom.name,
      for (final (index, entry) in snapshot.results.entries.indexed) ...[
        if (snapshot.formulaId == generalCalculatorId && index == 0)
          generalCalculatorTitle
        else if (custom != null && entry.key == 'value')
          custom.resultLabel
        else if ((index == 0
                ? primaryResultLabel(entry, snapshot, calculator)
                : recordedResultLabel(entry.key, snapshot.inputs, calculator))
            case final label when label.isNotEmpty)
          label,
        if (snapshot.formulaId == generalCalculatorId)
          formatGeneralCalculatorNumber(
            entry.value.value,
            exactDecimal: generalCalculatorExactDecimal(snapshot),
          )
        else
          formatQuantity(
            entry.value.value,
            custom?.resultUnit ?? entry.value.unit,
            places,
          ),
        if (entry.value.basis.isNotEmpty) '结果基准：${entry.value.basis}',
      ],
      if (snapshot.formulaId == 'component_grade') '分母为干样总质量',
      ...snapshot.notes,
      if (effectiveMemo != null && effectiveMemo.isNotEmpty)
        '备注：$effectiveMemo',
    ].join('\n');
    var message = '已复制结果';
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      message = '复制失败，请重试。';
    }
    if (context.mounted) _notify(context, message);
  }

  void _notify(BuildContext context, String message) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
}
