import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mining_assistant/application/batch_xlsx_exporter.dart';
import 'package:mining_core/mining_core.dart';

Map<String, String> _unzipUtf8(Uint8List zip) {
  final data = ByteData.sublistView(zip);
  final decoder = ZLibDecoder(raw: true);
  final result = <String, String>{};
  var offset = 0;
  while (offset + 30 <= zip.length) {
    final sig = data.getUint32(offset, Endian.little);
    if (sig != 0x04034B50) break;
    final method = data.getUint16(offset + 8, Endian.little);
    final expectedCrc = data.getUint32(offset + 14, Endian.little);
    final compSize = data.getUint32(offset + 18, Endian.little);
    final uncompSize = data.getUint32(offset + 22, Endian.little);
    final nameLen = data.getUint16(offset + 26, Endian.little);
    final extraLen = data.getUint16(offset + 28, Endian.little);
    final name = utf8.decode(zip.sublist(offset + 30, offset + 30 + nameLen));
    final start = offset + 30 + nameLen + extraLen;
    final rawPayload = zip.sublist(start, start + compSize);
    final plain = method == 8 ? decoder.convert(rawPayload) : rawPayload;
    expect(
      plain.length,
      uncompSize,
      reason: 'Uncompressed size mismatch for $name',
    );
    expect(_crc32(plain), expectedCrc, reason: 'CRC mismatch for $name');
    result[name] = utf8.decode(plain);
    offset = start + compSize;
  }
  return result;
}

final List<int> _crcTable = List<int>.generate(256, (i) {
  var c = i;
  for (var j = 0; j < 8; j++) {
    c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
  }
  return c;
}, growable: false);

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >>> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

String _cell(String sheet, String id) =>
    RegExp('<c r="$id"[^>]*>.*?</c>').firstMatch(sheet)!.group(0)!;

BatchExportItem _item(
  double a,
  double b, {
  double mass = 50,
  bool impurity = false,
}) => BatchExportItem(
  title: 'Au',
  calculatedAt: DateTime(2026),
  report: calculateBatchTestBalanceV2(
    components: [
      BatchComponentSpec(id: 'c1', name: 'Au', isImpurity: impurity),
    ],
    products: [
      (
        name: 'C',
        role: BatchProductRole.concentrate,
        mass: Measurement(mass, MiningUnit.gram, basis: dryMassBasis),
        grades: {'c1': Measurement(a, MiningUnit.percent)},
      ),
      (
        name: 'T',
        role: BatchProductRole.tailings,
        mass: Measurement(50, MiningUnit.gram, basis: dryMassBasis),
        grades: {'c1': Measurement(b, MiningUnit.percent)},
      ),
    ],
  ),
);

void main() {
  test(
    'zero references keep recalculable formulas and undefined string caches',
    () {
      final files = _unzipUtf8(
        buildBatchBalanceXlsx(
          items: [_item(10, 2), _item(0, 0), _item(30, 5, mass: 0)],
          measuredFeedGrades: const {
            'au': MeasuredFeedGrade(value: 0, unit: MiningUnit.percent),
          },
        ),
      );
      final summary = files['xl/worksheets/sheet1.xml']!;
      final detail = files['xl/worksheets/sheet2.xml']!;
      for (final cell in [
        _cell(summary, 'I5'),
        _cell(summary, 'E6'),
        _cell(summary, 'F6'),
        _cell(summary, 'F7'),
        _cell(detail, 'G12'),
        _cell(detail, 'G14'),
        _cell(detail, 'G16'),
        _cell(detail, 'H14'),
        _cell(detail, 'H23'),
      ]) {
        expect(cell, contains('t="str"'));
        expect(cell, contains('<f>'));
        expect(cell, contains('<v>无定义</v>'));
      }
      expect(
        _cell(summary, 'I5'),
        contains(r'IF($B$2=0,&quot;无定义&quot;,(G5-$B$2)/$B$2*100)'),
      );
      expect(_cell(detail, 'E21'), contains('<v>30</v>'));
      expect(_cell(detail, 'F21'), contains('<v>0</v>'));
      expect(_cell(summary, 'H5'), contains('<v>6</v>'));
    },
  );

  test('real zero recovery, decrease and error remain numeric', () {
    final files = _unzipUtf8(
      buildBatchBalanceXlsx(
        items: [_item(6, 6, impurity: true), _item(0, 12)],
        measuredFeedGrades: const {
          'au': MeasuredFeedGrade(
            value: 60000,
            unit: MiningUnit.gradeGramsPerTonne,
          ),
        },
      ),
    );
    final summary = files['xl/worksheets/sheet1.xml']!;
    for (final id in ['F5', 'H5', 'I5', 'E6', 'H6', 'I6']) {
      expect(_cell(summary, id), contains('<v>0</v>'), reason: id);
      expect(_cell(summary, id), isNot(contains('t="str"')));
    }
    expect(_cell(summary, 'F6'), contains('<v>100</v>'));
  });

  test('single batch exports valid single-sheet dynamic-formula xlsx', () {
    final report = calculateBatchTestBalanceV2(
      components: const [
        BatchComponentSpec(id: 'c1', name: 'S'),
        BatchComponentSpec(id: 'c2', name: 'Zn', isImpurity: true),
      ],
      uniformTare: Measurement(10, MiningUnit.gram),
      products: [
        (
          name: '精矿1',
          role: BatchProductRole.concentrate,
          mass: Measurement(160, MiningUnit.gram),
          grades: {
            'c1': Measurement(44, MiningUnit.percent),
            'c2': Measurement(0.12, MiningUnit.percent),
          },
        ),
        (
          name: '尾矿',
          role: BatchProductRole.tailings,
          mass: Measurement(210, MiningUnit.gram),
          grades: {
            'c1': Measurement(7, MiningUnit.percent),
            'c2': Measurement(0.34, MiningUnit.percent),
          },
        ),
      ],
    );

    final bytes = buildBatchBalanceXlsx(
      items: [
        BatchExportItem(
          title: '试验1',
          calculatedAt: DateTime(2026, 12, 26, 10, 0),
          report: report,
        ),
      ],
    );

    final files = _unzipUtf8(bytes);
    expect(
      files.keys,
      containsAll([
        '[Content_Types].xml',
        '_rels/.rels',
        'xl/workbook.xml',
        'xl/_rels/workbook.xml.rels',
        'xl/styles.xml',
        'xl/worksheets/sheet1.xml',
      ]),
    );
    expect(files.containsKey('xl/worksheets/sheet2.xml'), isFalse);

    final workbook = files['xl/workbook.xml']!;
    expect(workbook, contains('name="批次汇总"'));
    expect(workbook, contains('fullCalcOnLoad="1"'));

    final sheet1 = files['xl/worksheets/sheet1.xml']!;
    // Headers declare units.
    expect(sheet1, contains('净干重 (g)'));
    expect(sheet1, contains('S 品位 (%)'));
    expect(sheet1, contains('Zn 降幅 (%)'));
    // Dynamic formulas exist: tare subtraction, yield IF, SUM.
    expect(sheet1, contains('<f>C4-\$B\$2</f>'));
    expect(sheet1, contains('SUM('));
    expect(sheet1, contains('<f>IF('));
    // Numeric cells store pure numbers without unit symbols.
    expect(sheet1, isNot(contains('<v>150 g</v>')));
    expect(sheet1, isNot(contains('<v>44 %</v>')));
  });

  test('multi-batch exports dual-sheet xlsx with cross-sheet refs and unit scaling', () {
    final batchA = calculateBatchTestBalanceV2(
      components: const [BatchComponentSpec(id: 'c1', name: 'Au')],
      products: [
        (
          name: '精矿',
          role: BatchProductRole.concentrate,
          mass: Measurement(50, MiningUnit.gram, basis: dryMassBasis),
          grades: {'c1': Measurement(200, MiningUnit.gradeGramsPerTonne)},
        ),
        (
          name: '尾矿',
          role: BatchProductRole.tailings,
          mass: Measurement(150, MiningUnit.gram, basis: dryMassBasis),
          grades: {'c1': Measurement(20, MiningUnit.gradeGramsPerTonne)},
        ),
      ],
    );
    final batchB = calculateBatchTestBalanceV2(
      components: const [BatchComponentSpec(id: 'c1', name: 'au')],
      products: [
        (
          name: '精矿',
          role: BatchProductRole.concentrate,
          mass: Measurement(0.1, MiningUnit.kilogram, basis: dryMassBasis),
          grades: {'c1': Measurement(0.01, MiningUnit.percent)},
        ),
        (
          name: '尾矿',
          role: BatchProductRole.tailings,
          mass: Measurement(0.1, MiningUnit.kilogram, basis: dryMassBasis),
          grades: {'c1': Measurement(0.002, MiningUnit.percent)},
        ),
      ],
    );

    final bytes = buildBatchBalanceXlsx(
      items: [
        BatchExportItem(
          title: '批次A',
          calculatedAt: DateTime(2026, 12, 26, 9, 0),
          report: batchA,
        ),
        BatchExportItem(
          title: '批次B',
          calculatedAt: DateTime(2026, 12, 26, 10, 0),
          report: batchB,
        ),
      ],
      measuredFeedGrades: {
        'au': const MeasuredFeedGrade(
          value: 60,
          unit: MiningUnit.gradeGramsPerTonne,
        ),
      },
    );

    final files = _unzipUtf8(bytes);
    expect(files.containsKey('xl/worksheets/sheet1.xml'), isTrue);
    expect(files.containsKey('xl/worksheets/sheet2.xml'), isTrue);
    final workbook = files['xl/workbook.xml']!;
    expect(workbook, contains('name="批次对比总表"'));
    expect(workbook, contains('name="批次明细"'));

    final summary = files['xl/worksheets/sheet1.xml']!;
    // Sheet1 references Sheet2 cross-sheet.
    expect(summary, contains('&apos;批次明细&apos;!'));
    // Exact integer scaling factor from % to g/t (*10000) and kg to g (*1000).
    expect(summary, contains('*10000'));
    expect(summary, contains('*1000'));
    // Measured feed grade check error formulas present.
    expect(summary, contains('Au 绝对误差 (g/t)'));
    expect(summary, contains('Au 相对误差 (%)'));
    expect(summary, contains('-\$B\$2'));
  });
}
