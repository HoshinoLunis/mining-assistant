part of 'calculator_page.dart';

extension _CalculatorSpecialInputs on _CalculatorPageState {
  Widget _rapidSieveModeField() => ModeSegmentedSelector<RapidSieveMode>(
    key: const ValueKey('rapid-sieve-mode'),
    modes: [
      for (final mode in RapidSieveMode.values)
        (value: mode, label: mode.label),
    ],
    selected: _rapidSieveMode,
    onChanged: _saving ? null : (mode) => _edit(() => _rapidSieveMode = mode),
  );

  Widget _flaskModeField() => ModeSegmentedSelector<DensityFlaskMode>(
    key: const ValueKey('flask-mode'),
    modes: [
      for (final mode in DensityFlaskMode.values)
        (value: mode, label: mode.label),
    ],
    selected: _flaskMode,
    onChanged: _saving ? null : (mode) => _edit(() => _flaskMode = mode),
  );

  Widget _targetPassingPresets() {
    final entry = _entry('targetPassing');
    final raw = double.tryParse(entry.number.text.trim());
    return Semantics(
      container: true,
      label: '目标累计筛下率预设',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final percent in const [10, 50, 80, 90])
            ChoiceChip(
              key: ValueKey('target-passing-$percent'),
              label: Text('D$percent'),
              selected:
                  raw ==
                  (entry.unit == MiningUnit.percent ? percent : percent / 100),
              visualDensity: VisualDensity.compact,
              onSelected: _saving
                  ? null
                  : (_) {
                      if (entry.unit == MiningUnit.percent &&
                          entry.number.text == '$percent') {
                        return;
                      }
                      _edit(() {
                        entry.number.text = '$percent';
                        entry.unit = MiningUnit.percent;
                      });
                    },
            ),
        ],
      ),
    );
  }
}
