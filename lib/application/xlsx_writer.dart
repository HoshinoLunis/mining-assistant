part of 'batch_xlsx_exporter.dart';

// ---------------------------------------------------------------------------
// Worksheet XML writer
// ---------------------------------------------------------------------------

const _styleDefault = 0;
const _styleTitle = 1;
const _styleHeader = 2;
const _styleText = 3;
const _styleTextCenter = 4;
const _styleNum = 5;
const _styleSummaryText = 6;
const _styleSummaryNum = 7;
const _styleTotalText = 8;
const _styleTotalNum = 9;
const _styleMeta = 10;
const _styleMetaBold = 11;

final class _SheetCell {
  const _SheetCell.string(this.value, this.style)
    : formula = null,
      numeric = null;
  const _SheetCell.number(this.numeric, this.style)
    : formula = null,
      value = null;
  const _SheetCell.formula(this.formula, this.numeric, this.style)
    : value = null;

  final String? value;
  final String? formula;
  final double? numeric;
  final int style;
}

final class _SheetWriter {
  final _rows = <int, Map<int, _SheetCell>>{};
  final _colWidths = <int, double>{};
  int freezeRows = 0;
  int freezeCols = 0;

  void ensureColWidth(int col, double width) {
    final prev = _colWidths[col] ?? 0;
    if (width > prev) _colWidths[col] = width;
  }

  void setString(int row, int col, String value, {int style = _styleDefault}) {
    (_rows[row] ??= {})[col] = _SheetCell.string(value, style);
  }

  void setNumber(int row, int col, double value, {int style = _styleNum}) {
    final safe = value.isFinite ? value : 0.0;
    (_rows[row] ??= {})[col] = _SheetCell.number(safe, style);
  }

  void setFormula(
    int row,
    int col,
    String formula, {
    required double? cached,
    int style = _styleNum,
  }) {
    (_rows[row] ??= {})[col] = _SheetCell.formula(formula, cached, style);
  }

  String buildXml() {
    final buf = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
      );
    if (freezeRows > 0 || freezeCols > 0) {
      final topLeft = _cell(freezeRows + 1, freezeCols + 1);
      buf
        ..write('<sheetViews><sheetView workbookViewId="0">')
        ..write(
          '<pane ${freezeCols > 0 ? 'xSplit="$freezeCols" ' : ''}'
          '${freezeRows > 0 ? 'ySplit="$freezeRows" ' : ''}'
          'topLeftCell="$topLeft" activePane="bottomRight" state="frozen"/>',
        )
        ..write('</sheetView></sheetViews>');
    }
    if (_colWidths.isNotEmpty) {
      final sortedCols = _colWidths.keys.toList()..sort();
      buf.write('<cols>');
      for (final c in sortedCols) {
        buf.write(
          '<col min="$c" max="$c" width="${_colWidths[c]}" customWidth="1"/>',
        );
      }
      buf.write('</cols>');
    }
    buf.write('<sheetData>');
    final sortedRows = _rows.keys.toList()..sort();
    for (final r in sortedRows) {
      final rowMap = _rows[r]!;
      final sortedCols = rowMap.keys.toList()..sort();
      buf.write('<row r="$r">');
      for (final c in sortedCols) {
        final ref = _cell(r, c);
        final cell = rowMap[c]!;
        if (cell.formula != null) {
          final cached = cell.numeric;
          final type = cached == null ? ' t="str"' : '';
          buf.write(
            '<c r="$ref" s="${cell.style}"$type>'
            '<f>${_xmlEscape(cell.formula!)}</f>'
            '<v>${cached == null ? '无定义' : _formatXmlNumber(cached)}</v>'
            '</c>',
          );
        } else if (cell.numeric != null) {
          buf.write(
            '<c r="$ref" s="${cell.style}">'
            '<v>${_formatXmlNumber(cell.numeric!)}</v>'
            '</c>',
          );
        } else {
          buf.write(
            '<c r="$ref" t="inlineStr" s="${cell.style}">'
            '<is><t xml:space="preserve">${_xmlEscape(cell.value ?? '')}</t></is>'
            '</c>',
          );
        }
      }
      buf.write('</row>');
    }
    buf
      ..write('</sheetData>')
      ..write('</worksheet>');
    return buf.toString();
  }
}

// ---------------------------------------------------------------------------
// Helpers & static OOXML templates
// ---------------------------------------------------------------------------

String _colLetter(int colIndex) {
  var n = colIndex;
  final buf = StringBuffer();
  while (n > 0) {
    final rem = (n - 1) % 26;
    buf.writeCharCode(65 + rem);
    n = (n - 1) ~/ 26;
  }
  return buf.toString().split('').reversed.join();
}

String _cell(int row, int col) => '${_colLetter(col)}$row';
String _absCell(int row, int col) => '\$${_colLetter(col)}\$$row';

String _sumFormulaForRows(List<int> rows, int col) {
  if (rows.isEmpty) return '0';
  final colStr = _colLetter(col);
  // Compress contiguous runs into ranges like A5:A7.
  final parts = <String>[];
  var start = rows.first;
  var prev = rows.first;
  for (final r in rows.skip(1)) {
    if (r == prev + 1) {
      prev = r;
    } else {
      parts.add(start == prev ? '$colStr$start' : '$colStr$start:$colStr$prev');
      start = prev = r;
    }
  }
  parts.add(start == prev ? '$colStr$start' : '$colStr$start:$colStr$prev');
  return 'SUM(${parts.join(',')})';
}

String _formatXmlNumber(double value) {
  if (value == 0) return '0';
  if (value == value.roundToDouble() && value.abs() < 1e15) {
    return value.toInt().toString();
  }
  return value.toString();
}

String _xmlEscape(String input) => input
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

Uint8List _utf8(String value) => Uint8List.fromList(utf8.encode(value));

const _rootRelsXml =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
    '</Relationships>';

String _contentTypesXml({required int sheetCount}) {
  final sheets = [
    for (var i = 1; i <= sheetCount; i++)
      '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
  ].join();
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '$sheets'
      '</Types>';
}

String _workbookXml(List<String> sheetNames) {
  final sheets = [
    for (final (i, name) in sheetNames.indexed)
      '<sheet name="${_xmlEscape(name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>',
  ].join();
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets>$sheets</sheets>'
      '<calcPr calcId="191029" fullCalcOnLoad="1"/>'
      '</workbook>';
}

String _workbookRelsXml({required int sheetCount}) {
  final sheetRels = [
    for (var i = 1; i <= sheetCount; i++)
      '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>',
  ].join();
  final styleId = sheetCount + 1;
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '$sheetRels'
      '<Relationship Id="rId$styleId" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>';
}

const _stylesXml =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="1">'
    '<numFmt numFmtId="164" formatCode="0.000"/>'
    '</numFmts>'
    '<fonts count="4">'
    '<font><sz val="11"/><name val="Microsoft YaHei"/></font>'
    '<font><b/><sz val="13"/><color rgb="FF1B4D7E"/><name val="Microsoft YaHei"/></font>'
    '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Microsoft YaHei"/></font>'
    '<font><b/><sz val="11"/><color rgb="FF1A1C1E"/><name val="Microsoft YaHei"/></font>'
    '</fonts>'
    '<fills count="6">'
    '<fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FF1B4D7E"/></patternFill></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFD6E4F2"/></patternFill></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFFCE7C8"/></patternFill></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFF2F5F8"/></patternFill></fill>'
    '</fills>'
    '<borders count="2">'
    '<border><left/><right/><top/><bottom/><diagonal/></border>'
    '<border>'
    '<left style="thin"><color rgb="FFC7D0DA"/></left>'
    '<right style="thin"><color rgb="FFC7D0DA"/></right>'
    '<top style="thin"><color rgb="FFC7D0DA"/></top>'
    '<bottom style="thin"><color rgb="FFC7D0DA"/></bottom>'
    '<diagonal/>'
    '</border>'
    '</borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="12">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>' // 0 default
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>' // 1 title
    '<xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>' // 2 header
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 3 text
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>' // 4 text center
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>' // 5 num
    '<xf numFmtId="0" fontId="3" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 6 summary text
    '<xf numFmtId="164" fontId="3" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>' // 7 summary num
    '<xf numFmtId="0" fontId="3" fillId="4" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 8 total text
    '<xf numFmtId="164" fontId="3" fillId="4" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>' // 9 total num
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>' // 10 meta
    '<xf numFmtId="0" fontId="3" fillId="5" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>' // 11 meta bold
    '</cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '</styleSheet>';

// ---------------------------------------------------------------------------
// Minimal PKZIP writer (Deflate via dart:io ZLibCodec + IEEE CRC-32)
// ---------------------------------------------------------------------------

final List<int> _crc32Table = List<int>.generate(256, (i) {
  var c = i;
  for (var j = 0; j < 8; j++) {
    c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
  }
  return c;
}, growable: false);

int _crc32(Uint8List bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc = _crc32Table[(crc ^ byte) & 0xFF] ^ (crc >>> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

Uint8List _buildZip(Map<String, Uint8List> entries) {
  final codec = ZLibCodec(raw: true);
  final out = BytesBuilder(copy: false);
  final central = BytesBuilder(copy: false);
  var offset = 0;

  for (final entry in entries.entries) {
    final nameBytes = utf8.encode(entry.key);
    final data = entry.value;
    final crc = _crc32(data);
    final compressed = Uint8List.fromList(codec.encode(data));

    final localHeader = ByteData(30)
      ..setUint32(0, 0x04034B50, Endian.little)
      ..setUint16(4, 20, Endian.little) // version needed
      ..setUint16(6, 0x0800, Endian.little) // UTF-8 filename flag
      ..setUint16(8, 8, Endian.little) // DEFLATE
      ..setUint16(10, 0, Endian.little)
      ..setUint16(12, 0x5421, Endian.little) // fixed DOS date 2022-01-01
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, compressed.length, Endian.little)
      ..setUint32(22, data.length, Endian.little)
      ..setUint16(26, nameBytes.length, Endian.little)
      ..setUint16(28, 0, Endian.little);
    out
      ..add(localHeader.buffer.asUint8List())
      ..add(nameBytes)
      ..add(compressed);

    final cdHeader = ByteData(46)
      ..setUint32(0, 0x02014B50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(8, 0x0800, Endian.little)
      ..setUint16(10, 8, Endian.little)
      ..setUint16(12, 0, Endian.little)
      ..setUint16(14, 0x5421, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, compressed.length, Endian.little)
      ..setUint32(24, data.length, Endian.little)
      ..setUint16(28, nameBytes.length, Endian.little)
      ..setUint16(30, 0, Endian.little)
      ..setUint16(32, 0, Endian.little)
      ..setUint16(34, 0, Endian.little)
      ..setUint16(36, 0, Endian.little)
      ..setUint32(38, 0, Endian.little)
      ..setUint32(42, offset, Endian.little);
    central
      ..add(cdHeader.buffer.asUint8List())
      ..add(nameBytes);

    offset += 30 + nameBytes.length + compressed.length;
  }

  final cdBytes = central.toBytes();
  final eocd = ByteData(22)
    ..setUint32(0, 0x06054B50, Endian.little)
    ..setUint16(4, 0, Endian.little)
    ..setUint16(6, 0, Endian.little)
    ..setUint16(8, entries.length, Endian.little)
    ..setUint16(10, entries.length, Endian.little)
    ..setUint32(12, cdBytes.length, Endian.little)
    ..setUint32(16, offset, Endian.little)
    ..setUint16(20, 0, Endian.little);
  out
    ..add(cdBytes)
    ..add(eocd.buffer.asUint8List());
  return out.toBytes();
}
