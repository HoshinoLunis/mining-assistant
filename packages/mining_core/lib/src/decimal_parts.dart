/// Splits the decimal representation into integer digits and a base-10 exponent.
(String, int) decimalParts(double value) {
  final parts = value.toString().split('e');
  final significand = parts.first;
  final point = significand.indexOf('.');
  final places = point < 0 ? 0 : significand.length - point - 1;
  final exponent = parts.length == 1 ? 0 : int.parse(parts.last);
  return (significand.replaceAll('.', ''), exponent - places);
}
