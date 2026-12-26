import 'dart:async';

import 'package:flutter/services.dart';

const formulaFileExtension = '.miningformula';

final class IncomingFormulaFile {
  const IncomingFormulaFile(this.fileName, this.bytes);

  final String fileName;
  final Uint8List bytes;
}

abstract interface class FormulaFileService {
  Future<void> shareFormulaFile(String fileName, Uint8List bytes);

  /// The provider's display name, or null if the picker was cancelled.
  Future<String?> saveFormulaFile(String suggestedFileName, Uint8List bytes);
  Future<void> shareExportFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String chooserTitle = '分享文件',
  });
  Future<String?> saveExportFile({
    required String suggestedFileName,
    required Uint8List bytes,
    required String mimeType,
    required String extension,
  });
  Future<IncomingFormulaFile?> pickFormulaFile();
  Future<IncomingFormulaFile?> consumeInitialImportFile();
  Stream<IncomingFormulaFile> get incomingImports;
}

final class FormulaFileException implements Exception {
  const FormulaFileException(this.message);
  final String message;
}

final class MethodChannelFormulaFileService implements FormulaFileService {
  MethodChannelFormulaFileService() {
    _channel.setMethodCallHandler(_handleEvent);
  }

  static const _channel = MethodChannel(
    'dev.mineraltools.mining_assistant/formula_io',
  );
  final _incoming = StreamController<IncomingFormulaFile>.broadcast();

  @override
  Stream<IncomingFormulaFile> get incomingImports => _incoming.stream;

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_incoming.close());
  }

  Future<void> _handleEvent(MethodCall call) async {
    if (call.method != 'onExternalImportFile' || _incoming.isClosed) return;
    try {
      final file = _decodeFile(call.arguments);
      if (file != null) _incoming.add(file);
    } on FormulaFileException catch (error, stackTrace) {
      _incoming.addError(error, stackTrace);
    }
  }

  @override
  Future<void> shareFormulaFile(String fileName, Uint8List bytes) =>
      _invoke<void>(
        'shareFormulaFile',
        arguments: {'fileName': fileName, 'bytes': bytes},
      );

  @override
  Future<String?> saveFormulaFile(
    String suggestedFileName,
    Uint8List bytes,
  ) async {
    final value = await _invoke<Object>(
      'saveFormulaFile',
      arguments: {'suggestedFileName': suggestedFileName, 'bytes': bytes},
    );
    return switch (value) {
      {'status': 'cancelled'} => null,
      {'status': 'saved', 'fileName': final String fileName} => fileName,
      _ => throw const FormulaFileException('系统未返回有效的保存结果。'),
    };
  }

  @override
  Future<void> shareExportFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String chooserTitle = '分享文件',
  }) => _invoke<void>(
    'shareExportFile',
    arguments: {
      'fileName': fileName,
      'bytes': bytes,
      'mimeType': mimeType,
      'chooserTitle': chooserTitle,
    },
  );

  @override
  Future<String?> saveExportFile({
    required String suggestedFileName,
    required Uint8List bytes,
    required String mimeType,
    required String extension,
  }) async {
    final value = await _invoke<Object>(
      'saveExportFile',
      arguments: {
        'suggestedFileName': suggestedFileName,
        'bytes': bytes,
        'mimeType': mimeType,
        'extension': extension,
      },
    );
    return switch (value) {
      {'status': 'cancelled'} => null,
      {'status': 'saved', 'fileName': final String fileName} => fileName,
      _ => throw const FormulaFileException('系统未返回有效的保存结果。'),
    };
  }

  @override
  Future<IncomingFormulaFile?> pickFormulaFile() async =>
      _decodeFile(await _invoke<Object>('pickFormulaFile'));

  @override
  Future<IncomingFormulaFile?> consumeInitialImportFile() async {
    final value = await _invoke<Object>(
      'consumeInitialImportFile',
      allowUnsupported: true,
    );
    return value == null ? null : _decodeFile(value);
  }

  Future<T?> _invoke<T>(
    String method, {
    Map<String, Object>? arguments,
    bool allowUnsupported = false,
  }) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw FormulaFileException(error.message ?? '文件操作失败，请重试。');
    } on MissingPluginException {
      if (allowUnsupported) return null;
      throw const FormulaFileException('当前平台无法打开 Android 文件工具。');
    }
  }

  IncomingFormulaFile? _decodeFile(Object? value) => switch (value) {
    {'status': 'cancelled'} => null,
    {'status': 'error', 'message': final String message} =>
      throw FormulaFileException(message),
    {
      'status': 'picked',
      'fileName': final String fileName,
      'bytes': final Uint8List bytes,
    } =>
      IncomingFormulaFile(fileName, bytes),
    _ => throw const FormulaFileException('系统未返回有效的公式文件。'),
  };
}

final _unsafeFileName = RegExp(
  r'[\x00-\x1f\x7f-\x9f\u200b-\u200f\u202a-\u202e\u2066-\u2069/\\:*?"<>|]',
);
final _filenameEdges = RegExp(r'^[ .]+|[ .]+$');

String formulaExportFileName(Iterable<String> names) {
  if (names.length != 1) return '选矿自定义公式_${names.length}条$formulaFileExtension';
  var base = names.single.trim();
  if (base.toLowerCase().endsWith(formulaFileExtension)) {
    base = base.substring(0, base.length - formulaFileExtension.length);
  }
  base = base.replaceAll(_unsafeFileName, '_').replaceAll(_filenameEdges, '');
  // At most 224 UTF-8 bytes before the extension, including supplementary runes.
  base = String.fromCharCodes(base.runes.take(56))
      .replaceAll(_filenameEdges, '');
  return '${base.isEmpty ? '选矿自定义公式' : base}$formulaFileExtension';
}
