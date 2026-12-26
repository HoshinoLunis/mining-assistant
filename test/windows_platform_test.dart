import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mining_assistant/application/formula_file_service.dart';
import 'package:mining_assistant/application/portable_storage.dart';
import 'package:mining_assistant/presentation/batch_export_dialog.dart';
import 'package:mining_core/mining_core.dart';

void main() {
  group('resolvePortableDataDirectory', () {
    late Directory tempRoot;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('mining_portable_test_');
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test('returns null when not running on Windows', () {
      final exePath = '${tempRoot.path}${Platform.pathSeparator}app.exe';
      File('${tempRoot.path}${Platform.pathSeparator}portable.flag')
          .writeAsStringSync('');

      final result = resolvePortableDataDirectory(
        executablePath: exePath,
        isWindows: false,
      );
      expect(result, isNull);
    });

    test('returns null when portable.flag is absent on Windows', () {
      final exePath = '${tempRoot.path}${Platform.pathSeparator}app.exe';
      final result = resolvePortableDataDirectory(
        executablePath: exePath,
        isWindows: true,
      );
      expect(result, isNull);
      expect(
        Directory('${tempRoot.path}${Platform.pathSeparator}data').existsSync(),
        isFalse,
      );
    });

    test('creates writable data directory when portable.flag exists', () {
      final exePath = '${tempRoot.path}${Platform.pathSeparator}app.exe';
      File('${tempRoot.path}${Platform.pathSeparator}portable.flag')
          .writeAsStringSync('portable');

      final result = resolvePortableDataDirectory(
        executablePath: exePath,
        isWindows: true,
      );
      expect(result, isNotNull);
      expect(result!.existsSync(), isTrue);
      expect(
        result.path,
        equals('${tempRoot.path}${Platform.pathSeparator}data'),
      );
    });

    test('returns null when executablePath is empty', () {
      expect(
        resolvePortableDataDirectory(executablePath: '  ', isWindows: true),
        isNull,
      );
    });
  });

  group('export file naming', () {
    test('formulaExportFileName sanitizes illegal Windows characters', () {
      expect(
        formulaExportFileName(['  铜:品位/测试*?.miningformula  ']),
        '铜_品位_测试__.miningformula',
      );
      expect(formulaExportFileName(['   ...  ']), '选矿自定义公式.miningformula');
      expect(formulaExportFileName(['公式A', '公式B']), '选矿自定义公式_2条.miningformula');
    });

    test('batchExportFileName sanitizes single and multi batch labels', () {
      final dummyReport = calculateBatchTestBalanceV2(
        components: const [BatchComponentSpec(id: 'c1', name: 'Cu')],
        products: [
          (
            name: '精矿',
            role: BatchProductRole.concentrate,
            mass: Measurement(100, MiningUnit.gram, basis: dryMassBasis),
            grades: {'c1': Measurement(20, MiningUnit.percent, basis: 'Cu')},
          ),
        ],
      );
      final single = BatchExportItem(
        title: '批次:2026/12*试验?',
        calculatedAt: DateTime.utc(2026, 12, 26),
        report: dummyReport,
      );
      expect(batchExportFileName([single]), '批次_2026_12_试验_.xlsx');
      expect(batchExportFileName([single, single]), '多批次对比_2组.xlsx');
    });
  });
}
