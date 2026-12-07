import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_version.dart';
import '../app/providers.dart';
import '../application/app_update_controller.dart';
import 'app_update_dialog.dart';

const productionCredits = [
  (name: '梅零落', role: '负责点确认'),
  (name: 'Gemini', role: '负责写方案和挑刺'),
  (name: 'GPT', role: '负责写代码和跑测试'),
  (name: 'DeepSeek', role: '负责出主意和补位救火'),
];

const _donationQr = 'assets/branding/donate-wechat-qr.jpg';
const miningLogoAsset = 'assets/branding/mining-logo.png';

Future<void> openAboutPage(BuildContext context) => Navigator.of(
  context,
  rootNavigator: true,
).push<void>(MaterialPageRoute<void>(builder: (_) => const AboutPage()));

class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appUpdateControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('关于与更新')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const _AboutCard(
              title: '选矿计算助手',
              leading: Image(
                image: AssetImage(miningLogoAsset),
                width: 48,
                height: 48,
                excludeFromSemantics: true,
              ),
              children: [
                Text(appDisplayVersion),
                Text('核心计算与数据完全离线本地保存，仅在检查更新时访问更新源。'),
              ],
            ),
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) => _UpdateCard(controller: controller),
            ),
            _AboutCard(
              title: '联合制作名单',
              children: [
                for (final credit in productionCredits)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(credit.name),
                    subtitle: Text(credit.role),
                  ),
              ],
            ),
            _AboutCard(
              title: '赞赏支持',
              children: [
                Center(
                  child: Semantics(
                    button: true,
                    label: '放大微信赞赏码',
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const ValueKey('donation-qr'),
                        onTap: () => _previewQr(context),
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: _DonationImage(width: 192),
                        ),
                      ),
                    ),
                  ),
                ),
                const Text(
                  '本软件免费开源。打赏完全自愿，请量力而行，切勿勉强。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _previewQr(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('微信赞赏码'),
      scrollable: true,
      content: const DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
        child: Padding(
          padding: EdgeInsets.all(8),
          child: _DonationImage(width: 380),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}

class _DonationImage extends StatelessWidget {
  const _DonationImage({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: width),
    child: AspectRatio(
      aspectRatio: 1,
      child: Image.asset(
        _donationQr,
        width: width,
        fit: BoxFit.contain,
        semanticLabel: '微信赞赏码',
      ),
    ),
  );
}

class _UpdateCard extends StatefulWidget {
  const _UpdateCard({required this.controller});

  final AppUpdateController controller;

  @override
  State<_UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<_UpdateCard> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.initialize());
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final update = controller.available;
    final status = switch (controller.status) {
      UpdateCheckStatus.idle => controller.isReady ? '尚未检查更新。' : '正在载入更新设置…',
      UpdateCheckStatus.checking => '正在检查更新…',
      UpdateCheckStatus.current => '当前已是最新版本。',
      UpdateCheckStatus.available => '发现新版本',
      UpdateCheckStatus.failed => controller.error ?? '检查更新失败。',
      UpdateCheckStatus.unsupported => '当前环境不支持应用内更新。',
    };

    return _AboutCard(
      title: '检查更新',
      children: [
        Text(status),
        if (controller.status != UpdateCheckStatus.unsupported)
          FilledButton.tonal(
            onPressed:
                !controller.isSupported ||
                    controller.status == UpdateCheckStatus.checking
                ? null
                : () => controller.checkNow(),
            child: const Text('立即检查更新'),
          ),
        if (controller.status == UpdateCheckStatus.unsupported ||
            controller.status == UpdateCheckStatus.failed)
          TextButton(
            onPressed: () =>
                openUpdateReleasePage(context, controller.platform),
            child: const Text('在浏览器中打开下载页'),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('启动时自动检查更新'),
          value: controller.autoCheckEnabled,
          onChanged: controller.isReady && controller.isSupported
              ? (value) => _setAutoCheck(context, value)
              : null,
        ),
        if (update != null) ...[
          const Divider(),
          Text('v${update.version.name}（构建 ${update.version.build}）'),
          if (update.notes.trim().isNotEmpty)
            Text(update.notes, maxLines: 3, overflow: TextOverflow.ellipsis),
          TextButton(
            onPressed: () => showAppUpdateDialog(context, controller, update),
            child: const Text('查看并更新'),
          ),
        ],
      ],
    );
  }

  Future<void> _setAutoCheck(BuildContext context, bool enabled) async {
    try {
      await widget.controller.setAutoCheck(enabled);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('无法保存自动检查设置，请重试。')));
      }
    }
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.title, required this.children, this.leading});

  final String title;
  final Widget? leading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final heading = Text(title, style: Theme.of(context).textTheme.titleLarge);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Semantics(
              header: true,
              child: leading == null
                  ? heading
                  : Row(
                      spacing: 12,
                      children: [
                        leading!,
                        Expanded(child: heading),
                      ],
                    ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}
