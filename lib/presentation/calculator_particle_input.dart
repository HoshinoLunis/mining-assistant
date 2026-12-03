import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../application/record_repository.dart';
import 'calculator_catalog.dart';
import 'calculator_form_input.dart';
import 'mining_widgets.dart';
import 'result_format.dart';

typedef SieveOverride = ({int mesh, Measurement aperture});
typedef MeshReading = ({
  Measurement aperture,
  SieveOverride? override,
  String source,
});

enum SieveInputType {
  size('筛孔尺寸'),
  mesh('筛网目数');

  const SieveInputType(this.label);
  final String label;
}

enum ParticleConversionMode {
  dimensions('尺寸换算'),
  meshToSize('目数转尺寸'),
  sizeToMesh('尺寸查目数');

  const ParticleConversionMode(this.label);
  final String label;
}

final class SieveMeshEntry {
  SieveMeshEntry({this.rowId, this.referencesOnly = false})
    : mesh = referencesOnly ? 600 : 100,
      apertureOverride = CalculatorEntry(
        CalculatorInput(
          rowId == null ? 'sourceApertureOverride' : 'apertureOverride$rowId',
          '实测筛孔（可选）',
          MiningUnit.micrometre,
        ),
      ) {
    _fillReference();
  }

  final int? rowId;
  final bool referencesOnly;
  int mesh;
  final CalculatorEntry apertureOverride;

  int get _defaultMesh => referencesOnly ? 600 : 100;

  bool get hasInput =>
      mesh != _defaultMesh ||
      apertureOverride.unit != apertureOverride.spec.unit ||
      apertureOverride.number.text != _referenceText;

  List<int> get options => [
    for (final number in sieveMeshApertures.keys)
      if (!referencesOnly || isReferenceSieveMesh(number)) number,
  ];

  void select(int next) {
    if (next == mesh) return;
    mesh = next;
    apertureOverride.unit = MiningUnit.micrometre;
    _fillReference();
  }

  String get _referenceText => isReferenceSieveMesh(mesh)
      ? formatQuantity(sieveMeshApertures[mesh]!, '', defaultDecimalPlaces)
      : '';

  void _fillReference() => apertureOverride.number.text = _referenceText;

  void reset() {
    mesh = _defaultMesh;
    apertureOverride.reset();
    _fillReference();
  }

  MeshReading read(Map<String, RecordedInput> inputs, {int? index}) {
    inputs[index == null ? 'sourceMesh' : 'mesh$index'] = (
      raw: '$mesh',
      unit: '目',
      basis: '',
    );
    final usesReference = isReferenceSieveMesh(mesh);
    final entered =
        usesReference && apertureOverride.number.text.trim().isNotEmpty
        ? apertureOverride.read(
            inputs,
            id: index == null
                ? 'sourceApertureOverride'
                : 'apertureOverride$index',
            label: index == null ? null : '第 $index 行实测筛孔',
          )
        : null;
    final override = entered != null && sieveMeshForAperture(entered) != mesh
        ? entered
        : null;
    final aperture = sieveAperture(mesh, apertureOverride: override);
    final source = override != null
        ? '手动填写'
        : usesReference
        ? '参考值'
        : '对应表';
    inputs[index == null
        ? 'sourceEffectiveAperture'
        : 'effectiveAperture$index'] = (
      raw: aperture.value.toString(),
      unit: aperture.unit.symbol,
      basis: source,
    );
    return (
      aperture: aperture,
      override: override == null ? null : (mesh: mesh, aperture: override),
      source: source,
    );
  }

  void dispose() => apertureOverride.dispose();
}

class SieveMeshFields extends StatelessWidget {
  const SieveMeshFields({
    required this.entry,
    required this.enabled,
    required this.onChanged,
    this.onDone,
    super.key,
  });

  final SieveMeshEntry entry;
  final bool enabled;
  final VoidCallback onChanged;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final mesh = entry.mesh;
    final reference = isReferenceSieveMesh(mesh);
    final value = formatQuantity(
      sieveMeshApertures[mesh]!,
      'μm',
      defaultDecimalPlaces,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CalculatorDropdown<int>(
          label: '筛网目数',
          fieldId: 'mesh-${entry.rowId ?? 'source'}',
          value: mesh,
          values: entry.options,
          display: (number) => '$number 目',
          enabled: enabled,
          onChanged: (value) {
            entry.select(value);
            onChanged();
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
          child: Text(reference ? '参考筛孔 $value，留空时采用参考值。' : '对应筛孔 $value'),
        ),
        if (reference)
          CalculatorInputField(
            entry: entry.apertureOverride,
            enabled: enabled,
            onChanged: onChanged,
            onDone: onDone,
          ),
      ],
    );
  }
}

final class CalculatorSieveRow {
  CalculatorSieveRow(this.id)
    : aperture = CalculatorEntry(
        CalculatorInput('aperture$id', '筛孔尺寸', MiningUnit.micrometre),
      ),
      passing = CalculatorEntry(
        CalculatorInput('passing$id', '累计筛下率', MiningUnit.percent),
      ),
      mesh = SieveMeshEntry(rowId: id);

  final int id;
  final CalculatorEntry aperture;
  final CalculatorEntry passing;
  final SieveMeshEntry mesh;
  SieveInputType type = SieveInputType.size;

  bool get hasInput =>
      type != SieveInputType.size ||
      aperture.hasInput ||
      passing.hasInput ||
      mesh.hasInput;

  void dispose() {
    aperture.dispose();
    passing.dispose();
    mesh.dispose();
  }
}

class CalculatorSieveFields extends StatelessWidget {
  const CalculatorSieveFields({
    required this.row,
    required this.index,
    required this.enabled,
    required this.onChanged,
    required this.onRemove,
    this.onDone,
    super.key,
  });

  final CalculatorSieveRow row;
  final int index;
  final bool enabled;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => MiningSurface(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '筛分点 $index',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: '移除筛分点 $index',
                  icon: const Icon(Icons.close),
                  onPressed: enabled ? onRemove : null,
                ),
            ],
          ),
          const SizedBox(height: 8),
          ModeSegmentedSelector<SieveInputType>(
            key: ValueKey('sieve-type-${row.id}'),
            modes: [
              for (final type in SieveInputType.values)
                (value: type, label: type.label),
            ],
            selected: row.type,
            onChanged: enabled
                ? (type) {
                    row.type = type;
                    onChanged();
                  }
                : null,
          ),
          const SizedBox(height: 10),
          if (row.type == SieveInputType.size)
            CalculatorInputField(
              entry: row.aperture,
              label: '筛孔尺寸 $index',
              enabled: enabled,
              onChanged: onChanged,
            )
          else
            SieveMeshFields(
              entry: row.mesh,
              enabled: enabled,
              onChanged: onChanged,
            ),
          const SizedBox(height: 8),
          CalculatorInputField(
            entry: row.passing,
            label: '累计筛下率 $index',
            enabled: enabled,
            onChanged: onChanged,
            onDone: onDone,
          ),
        ],
      ),
    ),
  );
}
