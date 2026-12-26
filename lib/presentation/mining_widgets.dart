import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import '../app/theme.dart';
import 'about_page.dart';

/// Single-selection control for calculator modes with short or wrapped labels.
class ModeSegmentedSelector<T> extends StatelessWidget {
  const ModeSegmentedSelector({
    super.key,
    required this.modes,
    required this.selected,
    required this.onChanged,
    this.showSelectedIcon = false,
  });

  final List<({T value, String label})> modes;
  final T selected;
  final ValueChanged<T>? onChanged;
  final bool showSelectedIcon;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    segments: [
      for (final mode in modes)
        ButtonSegment(
          value: mode.value,
          label: Text(
            mode.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            softWrap: true,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    selected: {selected},
    showSelectedIcon: showSelectedIcon,
    onSelectionChanged: onChanged == null
        ? null
        : (set) => onChanged!(set.single),
  );
}

AppBar miningBrandBar({List<Widget>? actions}) => AppBar(
  automaticallyImplyLeading: false,
  title: const _MiningBrandLink(),
  actions: [
    ...?actions,
    const ThemeModeToggleButton(),
    const SizedBox(width: 6),
  ],
);

class _MiningBrandLink extends ConsumerWidget {
  const _MiningBrandLink();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appUpdateControllerProvider);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final updateAvailable = controller.hasUnignoredUpdate;
        void open() => openAboutPage(context);
        return Semantics(
          label: '关于与检查更新',
          value: updateAvailable ? '有新版本' : null,
          button: true,
          excludeSemantics: true,
          onTap: open,
          child: InkWell(
            key: const ValueKey('mining-brand-about'),
            borderRadius: BorderRadius.circular(12),
            onTap: open,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 11,
                children: [
                  Badge(
                    key: const ValueKey('mining-update-badge'),
                    isLabelVisible: updateAvailable,
                    backgroundColor: Theme.of(context).colorScheme.error,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: Image.asset(
                        miningLogoAsset,
                        width: 36,
                        height: 36,
                        cacheWidth: 108,
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                  const Flexible(
                    child: Text(
                      '选矿计算助手',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class ThemeModeToggleButton extends ConsumerWidget {
  const ThemeModeToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final brightness = Theme.of(context).brightness;
    final next = ref.read(themeModeProvider.notifier).nextMode(brightness);
    final tooltip = switch (next) {
      ThemeMode.system => '切换为跟随系统主题',
      ThemeMode.light =>
        mode == ThemeMode.system ? '切换为浅色主题（当前跟随系统）' : '切换为浅色主题',
      ThemeMode.dark =>
        mode == ThemeMode.system ? '切换为深色主题（当前跟随系统）' : '切换为深色主题',
    };
    final icon = switch (next) {
      ThemeMode.system => Icons.brightness_auto_rounded,
      ThemeMode.light => Icons.light_mode_outlined,
      ThemeMode.dark => Icons.dark_mode_outlined,
    };
    return IconButton.filledTonal(
      key: const ValueKey('theme-mode-toggle'),
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      onPressed: () => ref.read(themeModeProvider.notifier).cycle(brightness),
    );
  }
}

class SwitchGeneralCalculatorButton extends StatelessWidget {
  const SwitchGeneralCalculatorButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: '切回通用计算器',
    child: Semantics(
      label: '通用计算器',
      excludeSemantics: true,
      button: true,
      onTap: onPressed,
      child: FilledButton.tonalIcon(
        key: const ValueKey('switch-general-calculator'),
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 36),
        ),
        icon: const Icon(Icons.calculate_outlined, size: 17),
        label: const Text('通用'),
      ),
    ),
  );
}

class MiningHeading extends StatelessWidget {
  const MiningHeading(this.label, {super.key, this.section = false});

  final String label;
  final bool section;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      label,
      style: section
          ? Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            )
          : Theme.of(context).textTheme.headlineSmall,
    ),
  );
}

class MiningSurface extends StatelessWidget {
  const MiningSurface({
    super.key,
    required this.child,
    this.color,
    this.borderColor,
    this.radius = 18,
  });

  final Widget child;
  final Color? color;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final defaultColor = colors.brightness == Brightness.light
        ? colors.surfaceContainerLowest
        : colors.surfaceContainerLow;
    return Material(
      color: color ?? defaultColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: borderColor == null
            ? BorderSide.none
            : BorderSide(color: borderColor!),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class MiningTileIcon extends StatelessWidget {
  const MiningTileIcon(
    this.icon, {
    super.key,
    this.highlighted = false,
    this.categoryId,
  });

  final IconData icon;
  final bool highlighted;
  final String? categoryId;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tone = categoryId == null
        ? null
        : MiningTheme.categoryTone(context, categoryId!);
    final bg = highlighted
        ? colors.onPrimaryContainer.withValues(alpha: 0.12)
        : (tone?.background ?? colors.primaryContainer);
    final fg = highlighted
        ? colors.onPrimaryContainer
        : (tone?.foreground ?? colors.onPrimaryContainer);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 21, color: fg),
    );
  }
}

class MiningSearchPill extends StatelessWidget {
  const MiningSearchPill({
    super.key,
    required this.fieldKey,
    required this.controller,
    this.focusNode,
    required this.hintText,
    required this.onChanged,
    required this.onClear,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TextField(
      key: fieldKey,
      controller: controller,
      focusNode: focusNode,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: hintText,
        prefixIcon: Icon(Icons.search_rounded, color: colors.onSurfaceVariant),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: '清空搜索',
                icon: const Icon(Icons.close_rounded),
                onPressed: onClear,
              ),
        filled: true,
        fillColor: colors.surfaceContainer,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
    );
  }
}

class MiningEmptyPanel extends StatelessWidget {
  const MiningEmptyPanel(this.message, {this.action, super.key});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message, style: TextStyle(color: colors.onSurfaceVariant)),
            if (action != null) ...[const SizedBox(height: 6), action!],
          ],
        ),
      ),
    );
  }
}

class KeyboardVisibilityScope extends StatelessWidget {
  const KeyboardVisibilityScope({required this.child, super.key});

  final Widget child;

  static bool hasScope(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_InheritedKeyboardVisibility>() !=
      null;

  static bool isOpenOf(BuildContext context) {
    final inherited = context
        .dependOnInheritedWidgetOfExactType<_InheritedKeyboardVisibility>();
    if (inherited != null) return inherited.isOpen;
    return MediaQuery.viewInsetsOf(context).bottom > 0;
  }

  @override
  Widget build(BuildContext context) => _InheritedKeyboardVisibility(
    isOpen: MediaQuery.viewInsetsOf(context).bottom > 0,
    child: child,
  );
}

class _InheritedKeyboardVisibility extends InheritedWidget {
  const _InheritedKeyboardVisibility({
    required this.isOpen,
    required super.child,
  });

  final bool isOpen;

  @override
  bool updateShouldNotify(_InheritedKeyboardVisibility oldWidget) =>
      isOpen != oldWidget.isOpen;
}
