const minDecimalPlaces = 0;
const maxDecimalPlaces = 6;
const defaultDecimalPlaces = 3;

abstract interface class CalculatorPrecisionRepository {
  Future<Map<String, int>> readDecimalPlaces();
  Future<void> writeDecimalPlaces(String calculatorId, int decimalPlaces);
}
