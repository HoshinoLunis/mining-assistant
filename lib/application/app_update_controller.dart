import 'dart:io';

import 'package:flutter/foundation.dart';

import 'app_preferences.dart';
import 'app_update_platform.dart';
import 'app_update_service.dart';
import 'update_manifest.dart';

enum UpdateCheckStatus {
  idle,
  checking,
  current,
  available,
  failed,
  unsupported,
}

class AppUpdateController extends ChangeNotifier {
  AppUpdateController({
    required this.platform,
    required this._service,
    this._preferences,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AppUpdatePlatform platform;
  final AppUpdateService _service;
  final AppPreferencesRepository? _preferences;
  final DateTime Function() _now;
  UpdateEnvironment? _environment;
  Future<void>? _initialization;
  Future<UpdateManifest?>? _checking;
  Future<void> _pendingWrite = Future.value();
  bool _disposed = false;
  bool _ready = false;
  bool _autoCheckEnabled = true;
  int? _lastCheckMs;
  String? _ignoredVersion;
  UpdateCheckStatus _status = UpdateCheckStatus.idle;
  String? _error;
  UpdateManifest? _available;

  bool get autoCheckEnabled => _autoCheckEnabled;
  bool get isReady => _ready;
  bool get isSupported => _environment != null;
  UpdateCheckStatus get status => _status;
  String? get error => _error;
  UpdateManifest? get available => _available;

  bool get hasUnignoredUpdate {
    final update = _available;
    return update != null && update.version.toString() != _ignoredVersion;
  }

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    try {
      _environment = await platform.getEnvironment();
    } on Exception {
      _environment = null;
    }
    if (_environment case final environment?) {
      try {
        await _service.cleanCache(environment.cache);
      } on FileSystemException {
        // An unavailable cache does not prevent checking for updates.
      }
      final stored = await Future.wait([
        _read(autoCheckUpdatesPreferenceKey),
        _read(lastUpdateCheckPreferenceKey),
        _read(ignoredUpdateVersionPreferenceKey),
      ]);
      _autoCheckEnabled = stored[0] != 'false';
      _lastCheckMs = int.tryParse(stored[1] ?? '');
      _ignoredVersion = stored[2];
    } else {
      _status = UpdateCheckStatus.unsupported;
    }
    _ready = true;
    _notify();
  }

  Future<String?> _read(String key) async {
    try {
      return await _preferences?.readPreference(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(String key, String value) {
    final repository = _preferences;
    if (repository == null) return Future.value();
    final next = _pendingWrite.then(
      (_) => repository.writePreference(key, value),
    );
    _pendingWrite = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> setAutoCheck(bool enabled) async {
    await initialize();
    _autoCheckEnabled = enabled;
    _notify();
    await _write(autoCheckUpdatesPreferenceKey, enabled.toString());
  }

  Future<void> ignore(UpdateVersion version) async {
    await initialize();
    final ignoredVersion = version.toString();
    _ignoredVersion = ignoredVersion;
    _notify();
    await _write(ignoredUpdateVersionPreferenceKey, ignoredVersion);
  }

  Future<UpdateManifest?> checkAutomatically() async {
    await initialize();
    if (!_autoCheckEnabled || !isSupported || _disposed) return null;
    final last = _lastCheckMs;
    final elapsed = last == null ? null : _now().millisecondsSinceEpoch - last;
    if (elapsed != null &&
        elapsed >= 0 &&
        elapsed < const Duration(hours: 24).inMilliseconds) {
      return null;
    }
    final update = await checkNow();
    return _autoCheckEnabled && update?.version.toString() != _ignoredVersion
        ? update
        : null;
  }

  Future<UpdateManifest?> checkNow() async {
    await initialize();
    final environment = _environment;
    if (environment == null || _disposed) return null;
    if (_checking case final pending?) return pending;

    final pending = _check(environment);
    _checking = pending;
    try {
      return await pending;
    } finally {
      _checking = null;
    }
  }

  Future<UpdateManifest?> _check(UpdateEnvironment environment) async {
    _status = UpdateCheckStatus.checking;
    _error = null;
    _lastCheckMs = _now().millisecondsSinceEpoch;
    _notify();
    try {
      await _write(lastUpdateCheckPreferenceKey, _lastCheckMs.toString());
    } catch (_) {
      // Keep the cooldown in memory if the preference store is unavailable.
    }
    try {
      final manifest = await _service.fetchManifest();
      if (!manifest.platforms.containsKey('android')) {
        throw const UpdateException('更新清单没有 Android 安装包。');
      }
      _available = manifest.version.compareTo(environment.currentVersion) > 0
          ? manifest
          : null;
      _status = _available == null
          ? UpdateCheckStatus.current
          : UpdateCheckStatus.available;
      return _available;
    } catch (error) {
      _error = error is UpdateException ? error.message : '检查更新失败，请重试。';
      _status = UpdateCheckStatus.failed;
      return null;
    } finally {
      _notify();
    }
  }

  Future<File> download(
    UpdateManifest manifest,
    UpdateCancellation cancellation,
    UpdateProgress onProgress,
  ) {
    final environment = _environment;
    final android = manifest.platforms['android'];
    if (environment == null || android == null) {
      throw const UpdateException('当前环境没有可安装的更新包。');
    }
    return _service.download(
      platform: android,
      supportedAbis: environment.supportedAbis,
      cache: environment.cache,
      cancellation: cancellation,
      onProgress: onProgress,
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
