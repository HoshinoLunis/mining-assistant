import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/custom_formula_snapshot.dart';
import 'package:mining_assistant/application/formula_file_service.dart';
import 'package:mining_assistant/application/formula_import_plan.dart';
import 'package:mining_assistant/presentation/formula_math_canvas.dart';
import 'package:mining_core/mining_core.dart';

import 'support/memory_calculation_records.dart';
import 'support/memory_custom_formula_repository.dart';

void main() {
  test('默认文件名清洗遍历路径、保留中文、限制 UTF-8 长度', () {
    expect(
      formulaExportFileName([' ../矿/样:试? .MININGFORMULA ']),
      '_矿_样_试_.miningformula',
    );
    expect(formulaExportFileName(['...']), '选矿自定义公式.miningformula');
    expect(formulaExportFileName(['样', '剂']), '选矿自定义公式_2条.miningformula');
    expect(
      utf8.encode(formulaExportFileName(['🧪' * 100])).length,
      lessThan(255),
    );
  });

  testWidgets('目录单条分享与批量 SAF 保存编码、成功、取消和失败', (tester) async {
    final first = _formula('cf_first', '矿/样:试?');
    final second = _formula('cf_second', '药剂计算');
    final (service, _, _) = await _app(tester, seeded: [first, second]);
    await _tap(tester, 'nav-categories');
    await _tap(tester, 'custom-formula-menu-${first.id}');
    await _label(tester, '导出公式');
    expect(find.text('直接通过软件分享'), findsOneWidget);
    expect(find.text('自定义位置保存'), findsOneWidget);
    await _tap(tester, 'formula-export-share');
    final single = service.shared.single;
    expect(single.fileName, '矿_样_试_.miningformula');
    final bundle = CustomFormulaCodec.decode(single.bytes);
    expect(bundle.appVersion, '0.7.0');
    expect(bundle.formulas.single.name, first.name);
    expect(find.text('已打开系统分享面板'), findsOneWidget);

    await _tap(tester, 'custom-formula-manage');
    await _tap(tester, 'custom-formula-select-${first.id}');
    await _tap(tester, 'custom-formula-select-${second.id}');

    Future<void> chooseSave() async {
      await _label(tester, '导出所选');
      await _tap(tester, 'formula-export-save');
    }

    service.savedName = '验收批量.miningformula';
    await chooseSave();
    final batch = service.saved.single;
    expect(batch.fileName, '选矿自定义公式_2条.miningformula');
    expect(
      CustomFormulaCodec.decode(batch.bytes).formulas.map((f) => f.name),
      unorderedEquals([first.name, second.name]),
    );
    expect(find.text('已保存 验收批量.miningformula'), findsOneWidget);

    service.savedName = null;
    await chooseSave();
    expect(find.text('已取消保存'), findsOneWidget);

    service.saveError = const FormulaFileException('无法写入选定位置，请重试。');
    await chooseSave();
    expect(find.text('无法写入选定位置，请重试。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('编辑器导出当前合法草稿且保持本地定义', (tester) async {
    final original = _formula('cf_first', '给矿');
    final (service, repository, _) = await _app(tester, seeded: [original]);
    await _tap(tester, 'nav-categories');
    await _tap(tester, 'custom-formula-menu-${original.id}');
    await _label(tester, '编辑');
    await _tap(tester, 'formula-editor-metadata');
    await tester.enterText(_key('formula-field-name'), '给矿草稿');
    await tester.pumpAndSettle();
    await _tap(tester, 'formula-editor-export');
    await _tap(tester, 'formula-export-share');
    expect(
      CustomFormulaCodec.decode(service.shared.single.bytes)
          .formulas
          .single
          .name,
      '给矿草稿',
    );
    expect(repository.items.single.name, original.name);
  });

  testWidgets('SAF 取消后可重选 .json，二维预览确认前不写入', (tester) async {
    final (service, repository, _) = await _app(tester);
    await _tap(tester, 'nav-categories');
    await _tap(tester, 'import-custom-formulas');
    expect(find.text('已取消导入'), findsOneWidget);
    service.picked = _incoming('试验.JSON', [
      _formula('cf_a', '浓度'),
      _formula('cf_b', '产率'),
    ]);
    await _tap(tester, 'import-custom-formulas');
    expect(find.text('试验.JSON'), findsOneWidget);
    expect(find.text('共 2 条公式'), findsOneWidget);
    expect(repository.items, isEmpty);
    final canvas = tester.widgetList<FormulaMathCanvas>(
      find.byType(FormulaMathCanvas),
    );
    expect(canvas, isNotEmpty);
    expect(canvas.every((math) => math.onSelect == null), isTrue);
    await _tap(tester, 'formula-import-confirm');
    expect(repository.batches.single.map((f) => f.id), ['cf_a', 'cf_b']);
    expect(find.text('已导入 2 条，覆盖 0 条，跳过 0 条'), findsOneWidget);
  });

  testWidgets('冷启动消费一次，热拉起队列逐个显示预览', (tester) async {
    final (service, repository, _) = await _app(
      tester,
      initial: _incoming('冷启动.miningformula', [_formula('cf_a', '药剂浓度')]),
    );
    expect(service.initialConsumes, 1);
    expect(find.text('冷启动.miningformula'), findsOneWidget);
    service.send(_incoming('热启动.miningformula', [_formula('cf_b', '精矿产率')]));
    await tester.pumpAndSettle();
    expect(_key('formula-import-dialog'), findsOneWidget);
    expect(find.text('热启动.miningformula'), findsNothing);
    expect(repository.items, isEmpty);
    await _tap(tester, 'formula-import-confirm');
    expect(find.text('热启动.miningformula'), findsOneWidget);
    expect(repository.items.single.id, 'cf_a');
    await _tap(tester, 'formula-import-confirm');
    expect(repository.batches.map((batch) => batch.single.id), [
      'cf_a',
      'cf_b',
    ]);
  });

  testWidgets('损坏、非法节点、占位及超限文件有错误且不写库', (tester) async {
    final (service, repository, _) = await _app(tester);
    await _tap(tester, 'nav-categories');
    final invalidCases = <(Uint8List, String)>[
      (Uint8List.fromList([255]), 'UTF-8 JSON'),
      (_badAst({'type': 'eval', 'raw': 'untrusted'}), '表达式节点'),
      (_badAst({'type': 'placeholder'}), '占位框'),
      (Uint8List(16 * 1024 * 1024 + 1), '16 MiB'),
    ];
    for (final (bytes, message) in invalidCases) {
      service.picked = IncomingFormulaFile('异常.miningformula', bytes);
      await _tap(tester, 'import-custom-formulas');
      expect(_key('formula-import-error'), findsOneWidget);
      expect(find.textContaining(message), findsOneWidget);
      expect(_key('formula-import-dialog'), findsNothing);
      expect(repository.batches, isEmpty);
      await _label(tester, '关闭');
    }
  });

  for (final kind in FormulaConflictKind.values) {
    for (final strategy in FormulaConflictStrategy.values) {
      testWidgets('预览 $kind / $strategy 保留冻结历史', (tester) async {
        final original = _formula('cf_local', '品位');
        final incoming = _formula(
          kind == FormulaConflictKind.sameId ? 'cf_local' : 'cf_new',
          '品位',
          literal: '8',
        );
        final (service, repository, records) = await _app(
          tester,
          seeded: [original],
        );
        final history = saveCustomFormulaSnapshot(
          formula: original,
          inputs: {},
          result: evaluateCustomFormula(original, variables: {}),
          calculatedAt: _stamp,
          memo: '冻结备注',
        );
        await records.append(history);
        service.send(_incoming('冲突.miningformula', [incoming]));
        await tester.pumpAndSettle();
        final kindLabel = kind == FormulaConflictKind.sameId ? '同标识冲突' : '同名冲突';
        expect(find.textContaining(kindLabel), findsOneWidget);
        final selector = _key('formula-import-strategy-0');
        expect(
          tester
              .widget<DropdownButton<FormulaConflictStrategy>>(selector)
              .value,
          FormulaConflictStrategy.keepBoth,
        );
        if (strategy != FormulaConflictStrategy.keepBoth) {
          await _tap(tester, 'formula-import-strategy-0');
          await _label(
            tester,
            strategy == FormulaConflictStrategy.overwrite ? '覆盖更新' : '跳过',
          );
        }
        await _tap(tester, 'formula-import-confirm');
        final live = await repository.readById(original.id);
        switch (strategy) {
          case FormulaConflictStrategy.keepBoth:
            expect(repository.items, hasLength(2));
            final copy = repository.items.firstWhere(
              (f) => f.id != original.id,
            );
            expect(copy.id, startsWith('cf_'));
            expect(copy.id, isNot(incoming.id));
            expect(copy.name, '品位 (导入)');
          case FormulaConflictStrategy.overwrite:
            expect(repository.items, hasLength(1));
            expect(evaluateExpression(live!.ast).exactDecimal, '8');
          case FormulaConflictStrategy.skip:
            expect(live, same(original));
            expect(repository.batches, hasLength(1)); // Seeding only.
        }
        expect(records.rows.single.snapshot, same(history));
        expect(
          evaluateExpression(readFrozenCustomFormula(history)!.formula.ast)
              .exactDecimal,
          '1',
        );
      });
    }
  }
}

final _stamp = DateTime.utc(2026, 12, 2);

CustomFormulaSpec _formula(String id, String name, {String literal = '1'}) =>
    CustomFormulaSpec(
      id: id,
      name: name,
      ast: NumberLiteralNode(literal),
      resultLabel: '结果',
      createdAt: _stamp,
      updatedAt: _stamp,
    );

IncomingFormulaFile _incoming(String name, List<CustomFormulaSpec> list) =>
    IncomingFormulaFile(
      name,
      Uint8List.fromList(
        CustomFormulaCodec.encode(
          list,
          appVersion: '0.7.0',
          exportedAt: _stamp,
        ),
      ),
    );

Uint8List _badAst(Map<String, Object> ast) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'schema': CustomFormulaCodec.schema,
      'schemaVersion': 1,
      'exportedAt': _stamp.toIso8601String(),
      'appVersion': '0.7.0',
      'formulas': [
        {..._formula('cf_bad', '异常').toJson(), 'ast': ast},
      ],
    }),
  ),
);

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _tapFinder(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) =>
    _tapFinder(tester, _key(key));
Future<void> _label(WidgetTester tester, String text) =>
    _tapFinder(tester, find.text(text).last);

Future<
  (_FakeFormulaFiles, MemoryCustomFormulaRepository, MemoryCalculationRecords)
>
_app(
  WidgetTester tester, {
  IncomingFormulaFile? initial,
  List<CustomFormulaSpec> seeded = const [],
}) async {
  await tester.binding.setSurfaceSize(const Size(360, 640));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final service = _FakeFormulaFiles(initial: initial);
  final repository = MemoryCustomFormulaRepository();
  final records = MemoryCalculationRecords();
  if (seeded.isNotEmpty) await repository.upsertAll(seeded);
  final container = ProviderContainer(
    overrides: [
      formulaFileServiceProvider.overrideWithValue(service),
      customFormulaRepositoryProvider.overrideWithValue(repository),
      recordRepositoryProvider.overrideWithValue(records),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await Future.wait([service.close(), records.close(), repository.close()]);
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MiningAssistant(),
    ),
  );
  await tester.pumpAndSettle();
  return (service, repository, records);
}

class _FakeFormulaFiles implements FormulaFileService {
  _FakeFormulaFiles({this.initial});

  IncomingFormulaFile? initial;
  IncomingFormulaFile? picked;
  String? savedName;
  FormulaFileException? saveError;
  int initialConsumes = 0;
  final saved = <IncomingFormulaFile>[];
  final shared = <IncomingFormulaFile>[];
  final _events = StreamController<IncomingFormulaFile>.broadcast();

  @override
  Future<IncomingFormulaFile?> consumeInitialImportFile() async {
    initialConsumes++;
    final file = initial;
    initial = null;
    return file;
  }

  @override
  Stream<IncomingFormulaFile> get incomingImports => _events.stream;

  void send(IncomingFormulaFile file) => _events.add(file);

  @override
  Future<IncomingFormulaFile?> pickFormulaFile() async => picked;

  @override
  Future<String?> saveFormulaFile(
    String suggestedFileName,
    Uint8List bytes,
  ) async {
    saved.add(IncomingFormulaFile(suggestedFileName, bytes));
    if (saveError case final error?) throw error;
    return savedName;
  }

  @override
  Future<void> shareFormulaFile(String fileName, Uint8List bytes) async {
    shared.add(IncomingFormulaFile(fileName, bytes));
  }

  @override
  Future<String?> saveExportFile({
    required String suggestedFileName,
    required Uint8List bytes,
    required String mimeType,
    required String extension,
  }) => saveFormulaFile(suggestedFileName, bytes);

  @override
  Future<void> shareExportFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String chooserTitle = '分享文件',
  }) => shareFormulaFile(fileName, bytes);

  Future<void> close() => _events.close();
}
