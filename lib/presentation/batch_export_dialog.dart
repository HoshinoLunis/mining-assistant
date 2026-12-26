import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../application/batch_xlsx_exporter.dart';
import '../application/formula_file_service.dart';

export '../application/batch_xlsx_exporter.dart'
    show BatchExportItem, MeasuredFeedGrade;

final _unsafeXlsxName = RegExp(
  r'[\x00-\x1f\x7f-\x9f\u200b-\u200f\u202a-\u202e\u2066-\u2069/\\:*?"<>|]',
);
final _xlsxEdges = RegExp(r'^[ .]+|[ .]+$');

String batchExportFileName(List<BatchExportItem> items) {
  if (items.length > 1) {
    return '多批次对比_${items.length}组$xlsxFileExtension';
  }
  var base = items.single.displayLabel;
  if (base.toLowerCase().endsWith(xlsxFileExtension)) {
    base = base.substring(0, base.length - xlsxFileExtension.length);
  }
  base = base.replaceAll(_unsafeXlsxName, '_').replaceAll(_xlsxEdges, '');
  base = String.fromCharCodes(base.runes.take(48)).replaceAll(_xlsxEdges, '');
  return '${base.isEmpty ? '批次试验汇总' : base}$xlsxFileExtension';
}

Future<void> exportBatchXlsxDialog(
  BuildContext context,
  FormulaFileService fileService,
  List<BatchExportItem> items, {
  Map<String, MeasuredFeedGrade> measuredFeedGrades = const {},
}) async {
  if (items.isEmpty) return;
  final messenger = ScaffoldMessenger.of(context);
  final fileName = batchExportFileName(items);
  final action = await showModalBottomSheet<_BatchExportAction>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(
              items.length == 1
                  ? '导出 Excel（单 Sheet 动态公式）'
                  : '导出对比 Excel（${items.length} 批次 · 双 Sheet）',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text(fileName),
          ),
          ListTile(
            key: const ValueKey('batch-export-share'),
            leading: Icon(
              defaultTargetPlatform == TargetPlatform.windows
                  ? Icons.folder_open_rounded
                  : Icons.share_rounded,
            ),
            title: Text(
              defaultTargetPlatform == TargetPlatform.windows
                  ? '导出并打开所在文件夹'
                  : '系统分享面板发送',
            ),
            onTap: () => Navigator.pop(context, _BatchExportAction.share),
          ),
          ListTile(
            key: const ValueKey('batch-export-save'),
            leading: const Icon(Icons.save_alt_rounded),
            title: Text(
              defaultTargetPlatform == TargetPlatform.windows
                  ? '另存为…'
                  : '保存到本地文件夹',
            ),
            onTap: () => Navigator.pop(context, _BatchExportAction.save),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (action == null) return;
  try {
    final bytes = buildBatchBalanceXlsx(
      items: items,
      measuredFeedGrades: measuredFeedGrades,
    );
    if (action == _BatchExportAction.share) {
      await fileService.shareExportFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: xlsxMimeType,
        chooserTitle: '分享批次 Excel',
      );
      return;
    }
    final savedName = await fileService.saveExportFile(
      suggestedFileName: fileName,
      bytes: bytes,
      mimeType: xlsxMimeType,
      extension: xlsxFileExtension,
    );
    if (savedName != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text('已导出：$savedName')));
    }
  } on FormulaFileException catch (error) {
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  } on Object {
    if (messenger.mounted) {
      messenger.showSnackBar(const SnackBar(content: Text('导出 Excel 失败，请重试。')));
    }
  }
}

enum _BatchExportAction { share, save }
