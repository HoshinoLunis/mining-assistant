import 'exact_amount.dart';
import 'formula_result.dart';
import 'units.dart';

/// The nominal apertures for the app's offline mesh table, in micrometres.
const Map<int, double> sieveMeshApertures = {
  20: 833,
  48: 295,
  65: 208,
  100: 147,
  150: 104,
  200: 74,
  400: 38,
  600: 23,
  800: 18,
};

/// Whether the listed aperture is an editable reference value for this mesh.
bool isReferenceSieveMesh(int mesh) => mesh == 600 || mesh == 800;

/// Looks up an aperture and permits an explicit positive reference override.
Measurement sieveAperture(int mesh, {Measurement? apertureOverride}) {
  final aperture = sieveMeshApertures[mesh];
  if (aperture == null) {
    throw const FormulaException(FormulaError.unknownSieveMesh, 'mesh');
  }
  const unit = MiningUnit.micrometre;
  final basis = '$mesh 目筛孔';
  if (apertureOverride == null) {
    return Measurement(aperture, unit, basis: basis);
  }
  final edited = _referenceOverride(mesh, apertureOverride);
  return Measurement(edited.toDouble(), unit, basis: basis);
}

/// Returns a mesh only if the aperture exactly identifies one mesh number.
/// Overrides replace the defaults for the provided editable mesh numbers.
int? sieveMeshForAperture(
  Measurement aperture, {
  Iterable<({int mesh, Measurement aperture})> overrides = const [],
}) {
  const unit = MiningUnit.micrometre;
  final target = ExactAmount(aperture, unit);
  final overridden = <int>{};
  final matching = <int>{};
  for (final override in overrides) {
    final edited = _referenceOverride(override.mesh, override.aperture);
    overridden.add(override.mesh);
    if (edited.compareValues(target) == 0) {
      matching.add(override.mesh);
    }
  }
  for (final entry in sieveMeshApertures.entries) {
    if (!overridden.contains(entry.key) &&
        ExactAmount(
              Measurement(entry.value, unit),
              unit,
            ).compareValues(target) ==
            0) {
      matching.add(entry.key);
    }
  }
  return matching.length == 1 ? matching.single : null;
}

ExactAmount _referenceOverride(int mesh, Measurement aperture) {
  if (!sieveMeshApertures.containsKey(mesh)) {
    throw const FormulaException(FormulaError.unknownSieveMesh, 'mesh');
  }
  if (!isReferenceSieveMesh(mesh)) {
    throw const FormulaException(FormulaError.fixedSieveAperture, 'aperture');
  }
  if (aperture.value == 0) {
    throw const FormulaException(FormulaError.nonPositiveValue, 'aperture');
  }
  return ExactAmount(aperture, MiningUnit.micrometre);
}
