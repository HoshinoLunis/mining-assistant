import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import '../application/formula_file_service.dart';

enum _ExportDestination { share, save }

Future<void> exportFormulaFiles(
  BuildContext context,
  FormulaFileService service,
  List<CustomFormulaSpec> formulas,
) async {
  final messenger = ScaffoldMessenger.of(context);
  void notify(String message) {
    if (messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  try {
    final bytes = Uint8List.fromList(
      CustomFormulaCodec.encode(
        formulas,
        appVersion: '0.7.0',
        exportedAt: DateTime.now(),
      ),
    );
    final filename = formulaExportFileName(
      formulas.map((formula) => formula.name),
    );
    final destination = await showDialog<_ExportDestination>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导出公式'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(filename, maxLines: 3, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('formula-export-share'),
              onPressed: () =>
                  Navigator.pop(dialogContext, _ExportDestination.share),
              icon: Icon(
                defaultTargetPlatform == TargetPlatform.windows
                    ? Icons.folder_open_rounded
                    : Icons.share_outlined,
              ),
              label: Text(
                defaultTargetPlatform == TargetPlatform.windows
                    ? '导出并打开所在文件夹'
                    : '直接通过软件分享',
              ),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              key: const ValueKey('formula-export-save'),
              onPressed: () =>
                  Navigator.pop(dialogContext, _ExportDestination.save),
              icon: const Icon(Icons.save_alt),
              label: Text(
                defaultTargetPlatform == TargetPlatform.windows
                    ? '自定义位置保存（另存为）'
                    : '自定义位置保存',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    switch (destination) {
      case _ExportDestination.share:
        await service.shareFormulaFile(filename, bytes);
        notify(
          defaultTargetPlatform == TargetPlatform.windows
              ? '已处理导出文件'
              : '已打开系统分享面板',
        );
      case _ExportDestination.save:
        final saved = await service.saveFormulaFile(filename, bytes);
        notify(saved == null ? '已取消保存' : '已保存 $saved');
      case null:
        notify('已取消导出');
    }
  } on FormulaFileException catch (error) {
    notify(error.message);
  } on FormatException catch (error) {
    notify(error.message);
  } on ExpressionException catch (error) {
    notify(error.message);
  } catch (_) {
    notify('导出公式失败，请重试。');
  }
}
