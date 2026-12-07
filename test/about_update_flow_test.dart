import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mining_assistant/app/app.dart';
import 'package:mining_assistant/app/app_version.dart';
import 'package:mining_assistant/app/providers.dart';
import 'package:mining_assistant/application/app_update_controller.dart';
import 'package:mining_assistant/application/app_update_platform.dart';
import 'package:mining_assistant/application/app_update_service.dart';
import 'package:mining_assistant/application/update_manifest.dart';
import 'package:mining_assistant/presentation/about_page.dart';

import 'support/memory_calculation_records.dart';

void main() {
  testWidgets(
    'Logo opens a dark About page with credits and enlarged QR at 360 dp',
    (tester) async {
      await _mount(tester, autoCheck: false);
      await tester.tap(find.byKey(const ValueKey('theme-mode-toggle')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mining-brand-about')));
      await tester.pumpAndSettle();
      expect(find.byType(AboutPage), findsOneWidget);
      expect(find.text(appDisplayVersion), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(AppBar))).brightness,
        Brightness.dark,
      );

      final scroll = find.descendant(
        of: find.byType(AboutPage),
        matching: find.byType(Scrollable),
      );
      for (final credit in productionCredits) {
        await tester.scrollUntilVisible(
          find.text(credit.name),
          200,
          scrollable: scroll,
        );
        expect(find.text(credit.role), findsOneWidget);
      }
      final qr = find.byKey(const ValueKey('donation-qr'));
      final warning = find.textContaining('量力而行');
      await tester.scrollUntilVisible(warning, 200, scrollable: scroll);
      await tester.pumpAndSettle();
      expect(warning, findsOneWidget);
      expect(
        tester
            .widgetList<Material>(
              find.ancestor(of: qr, matching: find.byType(Material)),
            )
            .any((material) => material.color == Colors.white),
        isTrue,
      );
      final position = tester.state<ScrollableState>(scroll).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      await tester.tap(qr);
      await tester.pumpAndSettle();
      expect(find.text('微信赞赏码'), findsOneWidget);
      expect(
        tester
            .widget<Image>(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.byType(Image),
              ),
            )
            .width,
        380,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'startup check prompts once and leaves a red dot after deferral',
    (tester) async {
      final harness = await _mount(tester);
      final badge = find.byKey(const ValueKey('mining-update-badge'));
      expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(harness.service.checks, 0);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('发现新版本 v0.7.2'), findsOneWidget);
      expect(find.text('改进更新流程'), findsOneWidget);
      expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);
      await tester.tap(find.text('稍后提醒'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      expect(harness.service.checks, 1);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'ignoring an update clears the badge and still allows a manual download',
    (tester) async {
      final harness = await _mount(tester);
      final badge = find.byKey(const ValueKey('mining-update-badge'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);

      await tester.tap(find.text('忽略此版本'));
      await tester.pumpAndSettle();
      expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);

      await tester.tap(find.byKey(const ValueKey('mining-brand-about')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('查看并更新'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('立即更新'));
      await tester.pump();
      expect(find.text('已下载 25 B / 100 B'), findsOneWidget);

      await tester.tap(find.text('取消下载'));
      harness.service.result.completeError(const UpdateCancelled());
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('failed automatic check leaves the workspace free of dialogs', (
    tester,
  ) async {
    final harness = await _mount(tester);
    harness.service.checkError = const UpdateException('连接更新源失败');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(harness.service.checks, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('连接更新源失败'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'manual check, progress, cancel, failure and browser fallback at 360 dp',
    (tester) async {
      final harness = await _mount(tester);
      await _openManualUpdate(tester);
      expect(harness.service.checks, 1);
      await tester.tap(find.text('立即更新'));
      await tester.pump();
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.25,
      );
      expect(find.text('已下载 25 B / 100 B'), findsOneWidget);
      await tester.tap(find.text('取消下载'));
      await tester.pump();
      expect(find.text('正在取消…'), findsOneWidget);
      harness.service.result.completeError(const UpdateCancelled());
      await tester.pumpAndSettle();
      expect(find.text('已取消下载。'), findsOneWidget);
      await tester.tap(find.text('立即更新'));
      await tester.pump();
      harness.service.result.completeError(
        const UpdateException('安装包 SHA-256 校验失败。'),
      );
      await tester.pumpAndSettle();
      expect(find.text('安装包 SHA-256 校验失败。'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      await tester.tap(find.text('在浏览器中打开下载页'));
      await tester.pumpAndSettle();
      expect(harness.platform.browserUrl.toString(), updateReleasePageUrl);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a verified download resumes installation after the settings visit',
    (tester) async {
      final harness = await _mount(tester);
      await _openManualUpdate(tester);
      await tester.tap(find.text('立即更新'));
      await tester.pump();
      harness.service.result.complete(_VerifiedFile());
      await tester.pumpAndSettle();
      expect(find.textContaining('允许此应用安装未知来源应用'), findsOneWidget);
      expect(harness.platform.installedPath, isNull);
      await tester.tap(find.text('前往系统设置'));
      await tester.pumpAndSettle();
      expect(harness.platform.settingsOpened, isTrue);
      harness.platform.canInstall = true;
      await tester.tap(find.text('继续安装'));
      await tester.pumpAndSettle();
      expect(harness.platform.installedPath, '/cache/app_updates/update.apk');
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

Future<void> _openManualUpdate(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('mining-brand-about')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('立即检查更新'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('查看并更新'));
  await tester.pumpAndSettle();
}

Future<({_Platform platform, _UpdateService service})> _mount(
  WidgetTester tester, {
  bool autoCheck = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 640);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final platform = _Platform();
  final service = _UpdateService();
  final controller = AppUpdateController(platform: platform, service: service);
  addTearDown(controller.dispose);
  if (!autoCheck) await controller.setAutoCheck(false);
  final records = MemoryCalculationRecords();
  addTearDown(records.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appUpdateControllerProvider.overrideWithValue(controller),
        recordRepositoryProvider.overrideWithValue(records),
        customFormulasProvider.overrideWith((ref) => Stream.value(const [])),
      ],
      child: const MiningAssistant(),
    ),
  );
  await tester.pumpAndSettle();
  return (platform: platform, service: service);
}

class _Platform implements AppUpdatePlatform {
  bool canInstall = false;
  bool settingsOpened = false;
  String? installedPath;
  Uri? browserUrl;

  @override
  Future<UpdateEnvironment?> getEnvironment() async => UpdateEnvironment(
    currentVersion: UpdateVersion('0.7.1', 7),
    supportedAbis: const ['x86_64'],
    cache: Directory('/cache/app_updates'),
  );

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<void> openInstallPermissionSettings() async => settingsOpened = true;

  @override
  Future<void> installApk(String path) async => installedPath = path;

  @override
  Future<void> openExternalUrl(Uri url) async => browserUrl = url;
}

class _VerifiedFile implements File {
  @override
  String get path => '/cache/app_updates/update.apk';

  @override
  Future<bool> exists() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UpdateService extends AppUpdateService {
  _UpdateService() : super(manifestSources: const []);

  int checks = 0;
  UpdateException? checkError;
  late Completer<File> result;

  @override
  Future<void> cleanCache(Directory cache) async {}

  @override
  Future<UpdateManifest> fetchManifest() async {
    checks++;
    if (checkError case final error?) throw error;
    return UpdateManifest.parse(
      jsonEncode({
        'version': '0.7.2',
        'build': 8,
        'notes': '改进更新流程',
        'platforms': {
          'android': {
            'url': 'https://example.com/update.apk',
            'sha256': '00' * 32,
          },
        },
      }),
    );
  }

  @override
  Future<File> download({
    required UpdatePlatform platform,
    required List<String> supportedAbis,
    required Directory cache,
    required UpdateCancellation cancellation,
    required UpdateProgress onProgress,
  }) {
    result = Completer<File>();
    onProgress(25, 100);
    return result.future;
  }
}
