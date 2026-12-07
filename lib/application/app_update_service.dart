import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'update_manifest.dart';

final class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

final class UpdateCancelled implements Exception {
  const UpdateCancelled();
}

final class UpdateCancellation {
  bool _cancelled = false;
  void Function()? _abort;

  void cancel() {
    _cancelled = true;
    _abort?.call();
  }

  void _check() {
    if (_cancelled) throw const UpdateCancelled();
  }
}

typedef UpdateProgress = void Function(int received, int? total);

class AppUpdateService {
  AppUpdateService({
    required List<Uri> manifestSources,
    HttpClient Function()? createClient,
  }) : _manifestSources = List.unmodifiable(manifestSources),
       _createClient = createClient ?? HttpClient.new;

  static const _timeout = Duration(seconds: 20);
  static const _manifestLimit = 256 * 1024;
  static const _downloadLimit = 256 * 1024 * 1024;
  static const _downloadTooLarge = _ValidationError('安装包超出 256 MiB 大小限制。');
  static final _cacheName = RegExp(r'\.(apk|part)$', caseSensitive: false);
  final List<Uri> _manifestSources;
  final HttpClient Function() _createClient;

  Future<UpdateManifest> fetchManifest() async {
    UpdateException? lastError;
    for (final source in _manifestSources) {
      final client = _client();
      try {
        final response = await _response(client, source);
        final bytes = <int>[];
        await for (final chunk in response.timeout(_timeout)) {
          if (bytes.length + chunk.length > _manifestLimit) {
            throw const UpdateException('更新清单超出大小限制。');
          }
          bytes.addAll(chunk);
        }
        return UpdateManifest.parse(utf8.decode(bytes));
      } on FormatException {
        lastError = const UpdateException('更新清单格式无效。');
      } on Exception catch (error) {
        lastError = error is UpdateException
            ? error
            : const UpdateException('无法连接更新源，请稍后重试。');
      } finally {
        client.close(force: true);
      }
    }
    throw lastError ?? const UpdateException('没有可用的更新源。');
  }

  Future<void> cleanCache(Directory cache) async {
    if (!await cache.exists()) return;
    await for (final entry in cache.list(followLinks: false)) {
      if (entry is File && _cacheName.hasMatch(entry.uri.pathSegments.last)) {
        await entry.delete();
      }
    }
  }

  Future<File> download({
    required UpdatePlatform platform,
    required List<String> supportedAbis,
    required Directory cache,
    required UpdateCancellation cancellation,
    required UpdateProgress onProgress,
  }) async {
    await cache.create(recursive: true);
    final id = Random.secure().nextInt(1 << 32);
    final destination = File.fromUri(
      cache.uri.resolve('mining-update-$id.apk'),
    );
    final part = File.fromUri(cache.uri.resolve('mining-update-$id.part'));
    UpdateException? lastError;
    UpdateException? validationError;

    await part.create(exclusive: true);
    try {
      for (final package in platform.packagesFor(supportedAbis)) {
        for (final source in package.sources) {
          cancellation._check();
          try {
            await _downloadSource(
              source,
              package,
              part,
              cancellation,
              onProgress,
            );
            cancellation._check();
            final apk = await part.rename(destination.path);
            if (cancellation._cancelled) {
              await apk.delete();
              throw const UpdateCancelled();
            }
            return apk;
          } on UpdateException catch (error) {
            lastError = error;
            // Remove rejected content before attempting another source.
            await part.delete();
            await part.create(exclusive: true);
            if (error is _ValidationError) validationError = error;
          }
        }
      }
      throw validationError ?? lastError ?? const UpdateException('没有可用的下载地址。');
    } finally {
      if (await part.exists()) await part.delete();
    }
  }

  HttpClient _client() => _createClient()..connectionTimeout = _timeout;

  Future<HttpClientResponse> _response(HttpClient client, Uri source) async {
    final request = await client.getUrl(source).timeout(_timeout);
    final response = await request.close().timeout(_timeout);
    if (response.statusCode != HttpStatus.ok) {
      throw UpdateException('更新源返回 HTTP ${response.statusCode}。');
    }
    return response;
  }

  Future<void> _downloadSource(
    Uri source,
    UpdatePackage package,
    File part,
    UpdateCancellation cancellation,
    UpdateProgress onProgress,
  ) async {
    final client = _client()..autoUncompress = false;
    cancellation._abort = () => client.close(force: true);
    try {
      final response = await _response(client, source);
      final length = response.contentLength;
      final expected = package.sizeBytes;
      if (length > _downloadLimit || (expected ?? 0) > _downloadLimit) {
        throw _downloadTooLarge;
      }
      final total = expected ?? (length < 0 ? null : length);
      var received = 0;
      onProgress(0, total);
      final output = await part.open(mode: FileMode.write);
      try {
        await for (final chunk in response.timeout(_timeout)) {
          cancellation._check();
          received += chunk.length;
          if (received > _downloadLimit) throw _downloadTooLarge;
          if (expected != null && received > expected) {
            throw const _ValidationError('安装包大小校验失败。');
          }
          await output.writeFrom(chunk);
          onProgress(received, total);
        }
      } finally {
        await output.close();
      }
      if (expected != null && received != expected) {
        throw const _ValidationError('安装包大小校验失败。');
      }

      final digest = await sha256
          .bind(
            part.openRead().map((chunk) {
              cancellation._check();
              return chunk;
            }),
          )
          .single;
      if (digest.toString() != package.sha256) {
        throw const _ValidationError('安装包 SHA-256 校验失败。');
      }
    } on Exception catch (error) {
      cancellation._check();
      if (error is UpdateException) rethrow;
      throw const UpdateException('下载中断或无法写入安装包，请重试。');
    } finally {
      cancellation._abort = null;
      client.close(force: true);
    }
  }
}

final class _ValidationError extends UpdateException {
  const _ValidationError(super.message);
}
