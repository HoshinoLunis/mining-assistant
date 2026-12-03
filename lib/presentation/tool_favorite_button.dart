import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';

class ToolFavoriteButton extends ConsumerWidget {
  const ToolFavoriteButton({
    super.key,
    required this.identifier,
    required this.title,
    this.highlighted = false,
  });

  final String identifier;
  final String title;
  final bool highlighted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final favorite = ref.watch(
      toolActivityProvider.select((activity) {
        return activity.favoriteIds.contains(identifier);
      }),
    );
    final label = favorite ? '移除收藏：$title' : '收藏：$title';
    return IconButton(
      tooltip: label,
      isSelected: favorite,
      icon: Icon(
        Icons.star_outline_rounded,
        color: highlighted
            ? colors.onPrimaryContainer.withValues(alpha: 0.7)
            : colors.onSurfaceVariant,
      ),
      selectedIcon: Icon(Icons.star_rounded, color: colors.tertiary),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        try {
          await ref.read(toolActivityStoreProvider).toggleFavorite(identifier);
        } catch (_) {
          if (messenger.mounted) {
            messenger.showSnackBar(
              const SnackBar(content: Text('收藏更新失败，请重试。')),
            );
          }
        }
      },
    );
  }
}
