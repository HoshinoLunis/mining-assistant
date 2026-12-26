import 'dart:io';

/// 当 Windows 可执行文件同级目录存在 `portable.flag` 时，返回同级 `data/` 目录。
///
/// 便携模式下自动创建并校验 `data/` 可写；若未启用便携模式、不在 Windows
/// 或目录不可写，则返回 `null`，由数据库层回退至系统默认应用数据目录。
Directory? resolvePortableDataDirectory({
  String? executablePath,
  bool? isWindows,
}) {
  final windows = isWindows ?? Platform.isWindows;
  if (!windows) return null;

  final exePath = executablePath ?? Platform.resolvedExecutable;
  if (exePath.trim().isEmpty) return null;

  final exeDir = File(exePath).parent;
  final flagFile = File('${exeDir.path}${Platform.pathSeparator}portable.flag');
  if (!flagFile.existsSync()) return null;

  final dataDir = Directory('${exeDir.path}${Platform.pathSeparator}data');
  try {
    if (!dataDir.existsSync()) {
      dataDir.createSync(recursive: true);
    }
    final probe = File(
      '${dataDir.path}${Platform.pathSeparator}.write_probe_$pid',
    );
    probe.writeAsStringSync('ok', flush: true);
    probe.deleteSync();
    return dataDir;
  } on FileSystemException {
    return null;
  }
}
