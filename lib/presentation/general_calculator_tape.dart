import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import 'mining_widgets.dart';

class GeneralCalculatorTape extends StatelessWidget {
  const GeneralCalculatorTape({
    super.key,
    required this.entries,
    required this.onClear,
    required this.onReplay,
    required this.shortcutsExpanded,
    required this.onExpansionChanged,
  });
  final List<GeneralSessionEntry> entries;
  final VoidCallback onClear;
  final ValueChanged<GeneralSessionEntry> onReplay;
  final bool shortcutsExpanded;
  final ValueChanged<bool> onExpansionChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '本次计算纸带',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (entries.isNotEmpty)
                TextButton(
                  key: const ValueKey('general-clear-tape'),
                  onPressed: onClear,
                  child: const Text('清空'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: entries.isEmpty
                ? const MiningEmptyPanel('按下 Enter 或 = 后，算式与结果会记录在这里，点击可回填。')
                : ListView.separated(
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final item = entries[index];
                      return Material(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: ValueKey('general-tape-$index'),
                          onTap: () => onReplay(item),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  item.expression,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '= ${item.result}',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 10),
          MiningSurface(
            color: colors.surfaceContainerLow,
            child: ExpansionTile(
              initiallyExpanded: shortcutsExpanded,
              onExpansionChanged: onExpansionChanged,
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(
                '键盘快捷键速查',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              children: const [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '数字/运算：0–9、.、+ - * / % ^ ( )（含小键盘与中文全角）\n'
                    '计算/编辑：Enter 或 = 确认 · Backspace 退格 · Esc 清除 · Delete 重置 · F9 取反\n'
                    '科学速录：s→sin  c→cos  t→tan  r→√  l→ln  g→lg  x→exp  b→abs  p→π  e→e  a→Ans\n'
                    '效率操作：Ctrl+C 复制 · Ctrl+V 粘贴 · Ctrl+S 保存 · Ctrl+M 备注',
                    style: TextStyle(fontSize: 12, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
