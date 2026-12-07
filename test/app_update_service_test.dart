import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mining_assistant/application/app_preferences.dart';
import 'package:mining_assistant/application/app_update_controller.dart';
import 'package:mining_assistant/application/app_update_platform.dart';
import 'package:mining_assistant/application/app_update_service.dart';
import 'package:mining_assistant/application/update_manifest.dart';

void main() {
  test('versions compare numeric major, minor and patch, then build', () {
    expect(
      UpdateVersion('1.10.0', 1).compareTo(UpdateVersion('1.9.99', 99)),
      isPositive,
    );
    expect(
      UpdateVersion('1.9.2', 1).compareTo(UpdateVersion('1.9.1', 99)),
      isPositive,
    );
    expect(
      UpdateVersion('2.0.0', 1).compareTo(UpdateVersion('1.99.99', 99)),
      isPositive,
    );
    expect(
      UpdateVersion('0.7.1', 7).compareTo(UpdateVersion('0.7.1', 8)),
      isNegative,
    );
    expect(
      UpdateVersion('0.7.1', 7).compareTo(UpdateVersion('0.7.1', 7)),
      isZero,
    );
    expect(() => UpdateVersion('0.7', 7), throwsFormatException);
  });

  late Directory cache;
  late HttpServer server;
  late Uri root;
  final requests = <String>[];
  late AppUpdateService service;
  final payload = utf8.encode('checked APK payload');
  late Map<String, Object?> validPackage;
  late Map<String, Object?> manifest;
  var cutOff = false;
  Completer<void>? releaseSlowResponse;

  setUp(() async {
    requests.clear();
    cutOff = false;
    releaseSlowResponse = null;
    cache = await Directory.systemTemp.createTemp('mining-update-test-');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    root = Uri.parse('http://127.0.0.1:${server.port}');
    validPackage = {
      'url': root.resolve('/apk').toString(),
      'sha256': sha256.convert(payload).toString().toUpperCase(),
      'sizeBytes': payload.length,
    };
    manifest = {
      'version': '0.7.2',
      'build': 8,
      'publishedAt': '2026-12-07T10:00:00Z',
      'notes': '改进检查更新',
      'platforms': {'android': validPackage, 'windows': validPackage},
    };
    service = AppUpdateService(
      manifestSources: [
        root.resolve('/unavailable'),
        root.resolve('/manifest'),
      ],
    );
    server.listen((request) async {
      final path = request.uri.path;
      requests.add(path);
      final response = request.response;
      response.done.ignore();
      switch (path) {
        case '/manifest':
          response.write(jsonEncode(manifest));
        case '/apk':
          response.add(cutOff ? payload.sublist(1) : payload);
        case '/slow':
          response.bufferOutput = false;
          response.contentLength = payload.length;
          response.add(payload.take(4).toList());
          await response.flush();
          await releaseSlowResponse!.future;
          // This request is expected to be closed by the cancelling client.
          return;
        default:
          response.statusCode = HttpStatus.serviceUnavailable;
      }
      await response.close();
    });
  });

  tearDown(() async {
    releaseSlowResponse?.complete();
    await server.close(force: true);
    await cache.delete(recursive: true);
  });

  test(
    'manifest mirrors and ABI priority support Android and Windows',
    () async {
      final platforms = manifest['platforms'] as Map<String, Object?>;
      platforms['android'] = {
        ...validPackage,
        'abiUrls': {
          'arm64-v8a': {
            ...validPackage,
            'url': root.resolve('/arm').toString(),
          },
          'x86_64': {...validPackage, 'url': root.resolve('/x86').toString()},
        },
      };
      final result = await service.fetchManifest();
      expect(requests, ['/unavailable', '/manifest']);
      expect(result.publishedAt, DateTime.utc(2026, 12, 7, 10));
      expect(result.platforms.keys, ['android', 'windows']);
      final android = result.platforms['android']!;
      expect(
        android
            .packagesFor(['x86_64', 'arm64-v8a'])
            .map((asset) => asset.sources.first.path),
        ['/x86', '/arm', '/apk'],
      );
      expect(android.packagesFor(['armeabi-v7a']).single, android.universal);
      expect(
        () => UpdateManifest.parse(jsonEncode({...manifest, 'build': '8'})),
        throwsFormatException,
      );
    },
  );

  test(
    'downloads via mirrors in order and only promotes a checked APK',
    () async {
      validPackage['mirrors'] = [
        root.resolve('/mirror-error').toString(),
        root.resolve('/apk').toString(),
      ];
      validPackage['url'] = root.resolve('/primary-error').toString();
      final parsed = await service.fetchManifest();
      final progress = <int>[];
      final file = await service.download(
        platform: parsed.platforms['android']!,
        supportedAbis: [],
        cache: cache,
        cancellation: UpdateCancellation(),
        onProgress: (received, total) {
          expect(total, payload.length);
          progress.add(received);
        },
      );
      expect(requests.skip(2), ['/primary-error', '/mirror-error', '/apk']);
      expect(await file.readAsBytes(), payload);
      expect(file.path, endsWith('.apk'));
      expect((await cache.list().toList()).single.uri, file.uri);
      expect(progress.first, 0);
      expect(progress.last, payload.length);
    },
  );

  test(
    'an unavailable ABI package falls back to the universal package',
    () async {
      validPackage['abiUrls'] = {
        'arm64-v8a': {
          ...validPackage,
          'url': root.resolve('/unavailable-arm').toString(),
        }..remove('abiUrls'),
      };
      final parsed = await service.fetchManifest();
      final file = await service.download(
        platform: parsed.platforms['android']!,
        supportedAbis: ['arm64-v8a'],
        cache: cache,
        cancellation: UpdateCancellation(),
        onProgress: (_, _) {},
      );
      expect(requests.skip(2), ['/unavailable-arm', '/apk']);
      expect(await file.readAsBytes(), payload);
    },
  );

  for (final hashFailure in [true, false]) {
    test(
      '${hashFailure ? 'SHA-256' : 'size'} mismatch removes the partial file',
      () async {
        if (hashFailure) {
          validPackage['sha256'] = sha256.convert([0]).toString();
        } else {
          cutOff = true;
        }
        final parsed = await service.fetchManifest();
        await expectLater(
          service.download(
            platform: parsed.platforms['android']!,
            supportedAbis: [],
            cache: cache,
            cancellation: UpdateCancellation(),
            onProgress: (_, _) {},
          ),
          throwsA(
            isA<UpdateException>().having(
              (error) => error.message,
              'message',
              contains(hashFailure ? 'SHA-256' : '大小'),
            ),
          ),
        );
        expect(await cache.list().toList(), isEmpty);
      },
    );
  }

  test(
    'cancel closes an in-flight response and deletes partial content',
    () async {
      releaseSlowResponse = Completer<void>();
      validPackage['url'] = root.resolve('/slow').toString();
      final parsed = await service.fetchManifest();
      final cancellation = UpdateCancellation();
      final started = Completer<void>();
      final download = service.download(
        platform: parsed.platforms['android']!,
        supportedAbis: [],
        cache: cache,
        cancellation: cancellation,
        onProgress: (received, _) {
          if (received > 0 && !started.isCompleted) started.complete();
        },
      );
      final result = expectLater(download, throwsA(isA<UpdateCancelled>()));
      await started.future.timeout(const Duration(seconds: 5));
      cancellation.cancel();
      await result.timeout(const Duration(seconds: 5));
      expect(await cache.list().toList(), isEmpty);
    },
  );

  test('startup cleanup removes old APKs and partial files', () async {
    for (final name in [
      'mining-update-1.apk',
      'mining-update-2.part',
      'keep.txt',
    ]) {
      await File('${cache.path}/$name').create();
    }
    await service.cleanCache(cache);
    expect(
      (await cache.list().toList()).map((file) => file.uri.pathSegments.last),
      ['keep.txt'],
    );
  });

  test(
    '24-hour cooldown and ignored version survive controller replacement',
    () async {
      final preferences = _Preferences();
      var time = DateTime.utc(2026, 12, 7);
      AppUpdateController controller() {
        final result = AppUpdateController(
          platform: _Platform(cache),
          service: service,
          preferences: preferences,
          now: () => time,
        );
        addTearDown(result.dispose);
        return result;
      }

      final first = controller();
      final available = (await first.checkAutomatically())!;
      expect(
        preferences.values[lastUpdateCheckPreferenceKey],
        '${time.millisecondsSinceEpoch}',
      );
      await first.ignore(available.version);
      expect(preferences.values[ignoredUpdateVersionPreferenceKey], '0.7.2+8');

      final second = controller();
      time = time.add(const Duration(hours: 23, minutes: 59, seconds: 59));
      expect(await second.checkAutomatically(), isNull);
      expect(requests, hasLength(2));
      time = time.add(const Duration(seconds: 1));
      expect(await second.checkAutomatically(), isNull);
      expect(requests, hasLength(4));
      expect(second.available?.version.toString(), '0.7.2+8');

      await second.setAutoCheck(false);
      expect(preferences.values[autoCheckUpdatesPreferenceKey], 'false');
      time = time.add(const Duration(days: 2));
      final third = controller();
      expect(await third.checkAutomatically(), isNull);
      expect(requests, hasLength(4));
      expect((await third.checkNow())?.version.toString(), '0.7.2+8');
      expect(requests, hasLength(6));
    },
  );
}

class _Platform implements AppUpdatePlatform {
  _Platform(this.cache);

  final Directory cache;

  @override
  Future<UpdateEnvironment?> getEnvironment() async => UpdateEnvironment(
    currentVersion: UpdateVersion('0.7.1', 7),
    supportedAbis: const [],
    cache: cache,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Preferences implements AppPreferencesRepository {
  final values = <String, String>{};

  @override
  Future<String?> readPreference(String preferenceKey) async =>
      values[preferenceKey];

  @override
  Future<void> writePreference(
    String preferenceKey,
    String preferenceValue,
  ) async {
    values[preferenceKey] = preferenceValue;
  }
}
