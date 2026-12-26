import 'dart:io';

import 'package:flutter/services.dart';

import 'app_update_service.dart';
import 'update_manifest.dart';

final class UpdateEnvironment {
  const UpdateEnvironment({
    required this.currentVersion,
    required this.supportedAbis,
    required this.cache,
  });

  final UpdateVersion currentVersion;
  final List<String> supportedAbis;
  final Directory cache;
}

abstract interface class AppUpdatePlatform {
  Future<UpdateEnvironment?> getEnvironment();
  Future<bool> canRequestPackageInstalls();
  Future<void> openInstallPermissionSettings();
  Future<void> installApk(String path);
  Future<void> openExternalUrl(Uri url);
}

final class MethodChannelAppUpdatePlatform implements AppUpdatePlatform {
  const MethodChannelAppUpdatePlatform();

  static const _channel = MethodChannel(
    'dev.mineraltools.mining_assistant/app_update',
  );

  @override
  Future<UpdateEnvironment?> getEnvironment() async {
    if (!Platform.isAndroid) return null;
    try {
      final values = await _channel.invokeMapMethod<String, Object?>(
        'getEnvironment',
      );
      if (values == null) return null;
      return UpdateEnvironment(
        currentVersion: UpdateVersion(
          values['versionName'] as String,
          values['versionCode'] as int,
        ),
        supportedAbis: (values['supportedAbis'] as List<Object?>)
            .cast<String>(),
        cache: Directory(values['updateCacheDir'] as String),
      );
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> canRequestPackageInstalls() async =>
      await _invoke<bool>('canRequestPackageInstalls') ?? false;

  @override
  Future<void> openInstallPermissionSettings() =>
      _invoke<void>('openInstallPermissionSettings');

  @override
  Future<void> installApk(String path) =>
      _invoke<void>('installApk', {'filePath': path});

  @override
  Future<void> openExternalUrl(Uri url) => _invokePlatform<void>(
    'openExternalUrl',
    {'url': url.toString()},
    allowWindows: true,
  );

  Future<T?> _invoke<T>(String method, [Map<String, String>? args]) =>
      _invokePlatform<T>(method, args);

  Future<T?> _invokePlatform<T>(
    String method,
    Map<String, String>? args, {
    bool allowWindows = false,
  }) async {
    if (Platform.isAndroid || (allowWindows && Platform.isWindows)) {
      try {
        return await _channel.invokeMethod<T>(method, args);
      } on MissingPluginException {
        // Hosts without the native bridge can still show the release URL.
      } on PlatformException catch (error) {
        throw UpdateException(error.message ?? '无法执行系统更新操作。');
      }
    }
    throw const UpdateException('当前环境无法执行此系统操作。');
  }
}
