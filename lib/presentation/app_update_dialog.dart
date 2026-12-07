import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app/app_version.dart';
import '../application/app_update_controller.dart';
import '../application/app_update_platform.dart';
import '../application/app_update_service.dart';
import '../application/update_manifest.dart';

Future<void> showAppUpdateDialog(
  BuildContext context,
  AppUpdateController controller,
  UpdateManifest manifest,
) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _AppUpdateDialog(controller: controller, manifest: manifest),
);

Future<void> openUpdateReleasePage(
  BuildContext context,
  AppUpdatePlatform platform,
) async {
  try {
    await platform.openExternalUrl(Uri.parse(updateReleasePageUrl));
  } catch (_) {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('更新下载页'),
        content: const SelectableText(updateReleasePageUrl),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

class _AppUpdateDialog extends StatefulWidget {
  const _AppUpdateDialog({required this.controller, required this.manifest});

  final AppUpdateController controller;
  final UpdateManifest manifest;

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  UpdateCancellation? _download;
  File? _verifiedApk;
  bool _cancelling = false;
  bool _working = false;
  bool _needsPermission = false;
  bool _downloadFailed = false;
  String? _message;
  int _received = 0;
  int? _total;

  AppUpdatePlatform get _platform => widget.controller.platform;

  @override
  void dispose() {
    _download?.cancel();
    super.dispose();
  }

  Future<void> _startDownload() async {
    final cancellation = UpdateCancellation();
    setState(() {
      _download = cancellation;
      _cancelling = false;
      _downloadFailed = false;
      _message = null;
      _received = 0;
      _total = null;
    });

    try {
      final apk = await widget.controller.download(
        widget.manifest,
        cancellation,
        (received, total) {
          if (!mounted || _cancelling) return;
          setState(() {
            _received = received;
            _total = total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _verifiedApk = apk;
        _download = null;
      });
      await _continueInstall();
    } on UpdateCancelled {
      if (!mounted) return;
      setState(() {
        _download = null;
        _message = '已取消下载。';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _download = null;
        _downloadFailed = true;
        _message = _errorText(error, '下载失败，请重试。');
      });
    }
  }

  Future<void> _continueInstall() async {
    final apk = _verifiedApk;
    if (apk == null) return;
    setState(() {
      _working = true;
      _message = null;
    });
    try {
      if (!await apk.exists()) {
        if (!mounted) return;
        setState(() {
          _verifiedApk = null;
          _downloadFailed = true;
          _message = '安装包缓存已清除，请重新下载。';
        });
        return;
      }
      if (!await _platform.canRequestPackageInstalls()) {
        if (!mounted) return;
        setState(() => _needsPermission = true);
        return;
      }
      if (!mounted) return;
      setState(() => _needsPermission = false);
      await _platform.installApk(apk.path);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() => _message = _errorText(error, '无法打开安装器，请重试。'));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _openSettings() async {
    setState(() => _working = true);
    try {
      await _platform.openInstallPermissionSettings();
    } catch (error) {
      if (mounted) {
        setState(() => _message = _errorText(error, '无法打开安装权限设置。'));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _ignore() async {
    setState(() => _working = true);
    try {
      await widget.controller.ignore(widget.manifest.version);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _working = false;
          _message = '无法保存忽略设置，可以选择稍后提醒。';
        });
      }
    }
  }

  String _errorText(Object error, String fallback) =>
      error is UpdateException ? error.message : fallback;

  String _size(int count) {
    if (count < 1024) return '$count B';
    if (count < 1024 * 1024) return '${(count / 1024).toStringAsFixed(1)} KiB';
    return '${(count / (1024 * 1024)).toStringAsFixed(1)} MiB';
  }

  @override
  Widget build(BuildContext context) {
    final downloading = _download != null;
    final total = _total;
    final version = widget.manifest.version;
    return PopScope(
      canPop: !downloading && !_working,
      child: AlertDialog(
        scrollable: true,
        title: Text('发现新版本 v${version.name}'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Text('构建 ${version.build}'),
            Text(
              widget.manifest.notes.trim().isEmpty
                  ? '暂无更新说明。'
                  : widget.manifest.notes,
            ),
            if (downloading) ...[
              LinearProgressIndicator(
                value: total == null || total <= 0
                    ? null
                    : (_received / total).clamp(0.0, 1.0).toDouble(),
              ),
              Text(
                total == null
                    ? '已下载 ${_size(_received)}'
                    : '已下载 ${_size(_received)} / ${_size(total)}',
              ),
            ],
            if (_verifiedApk != null && _needsPermission)
              const Text('请在系统设置中允许此应用安装未知来源应用，返回后点击「继续安装」。'),
            if (_message case final message?) Text(message),
          ],
        ),
        actions: [
          if (downloading)
            TextButton(
              onPressed: _cancelling
                  ? null
                  : () {
                      setState(() => _cancelling = true);
                      _download!.cancel();
                    },
              child: Text(_cancelling ? '正在取消…' : '取消下载'),
            )
          else ...[
            TextButton(
              onPressed: _working ? null : () => Navigator.pop(context),
              child: const Text('稍后提醒'),
            ),
            if (_verifiedApk != null) ...[
              if (_needsPermission)
                TextButton(
                  onPressed: _working ? null : _openSettings,
                  child: const Text('前往系统设置'),
                ),
              FilledButton(
                onPressed: _working ? null : _continueInstall,
                child: const Text('继续安装'),
              ),
            ] else ...[
              TextButton(
                onPressed: _working ? null : _ignore,
                child: const Text('忽略此版本'),
              ),
              if (_downloadFailed)
                TextButton(
                  onPressed: _working
                      ? null
                      : () => openUpdateReleasePage(context, _platform),
                  child: const Text('在浏览器中打开下载页'),
                ),
              FilledButton(
                onPressed: _working ? null : _startDownload,
                child: Text(_downloadFailed ? '重试' : '立即更新'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
